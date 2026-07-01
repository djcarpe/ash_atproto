defmodule AshAtproto.Plug do
  @moduledoc """
  A Plug that serves an AT Protocol XRPC server backed by an `AshAtproto.Domain`.

  Add `{:plug, "~> 1.14"}` (and an adapter like `{:bandit, "~> 1.5"}`) to
  your application's dependencies, then mount this Plug in your router.

  ## Endpoints

  | Method | Path | AT Protocol operation |
  |--------|------|-----------------------|
  | GET  | `/xrpc/com.atproto.repo.getRecord`    | Fetch one record by rkey |
  | GET  | `/xrpc/com.atproto.repo.listRecords`  | Paginated record list    |
  | POST | `/xrpc/com.atproto.repo.createRecord` | Create a new record      |
  | POST | `/xrpc/com.atproto.repo.putRecord`    | Upsert by rkey           |
  | POST | `/xrpc/com.atproto.repo.deleteRecord` | Delete by rkey           |
  | GET  | `/lexicons`                           | List all served lexicons |
  | GET  | `/lexicons/:nsid`                     | One lexicon as JSON      |

  Custom XRPC NSIDs (queries and procedures declared in the domain DSL) can
  be routed to handler modules via the `handlers:` option.

  ## Standalone server (Bandit)

      defmodule MyXrpcServer do
        use Plug.Builder
        plug Plug.Parsers, parsers: [:json], pass: ["*/*"], json_decoder: Jason
        plug AshAtproto.Plug, domain: MyApp.Social
      end

      # in application.ex children:
      {Bandit, plug: MyXrpcServer, port: 4000}

  ## Phoenix integration

      # router.ex
      forward "/", AshAtproto.Plug, domain: MyApp.Social

  ## Custom XRPC handlers

  Map XRPC NSIDs to handler modules that implement `c:handle/3`:

      plug AshAtproto.Plug,
        domain: MyApp.Social,
        handlers: %{
          "io.example.blog.getTimeline" => MyApp.Handlers.Timeline
        }

  A handler module must export `handle/3`:

      defmodule MyApp.Handlers.Timeline do
        @behaviour AshAtproto.Plug.Handler

        @impl true
        def handle(conn, params, _domain) do
          # params: query_params for GET, body_params for POST
          {:ok, %{"feed" => []}}
        end
      end
  """

  @behaviour Plug

  import Plug.Conn

  alias AshAtproto.Plug.RepoOperations
  alias AshAtproto.Resource.Info, as: ResourceInfo
  alias AshAtproto.Domain.Info, as: DomainInfo

  @repo_queries ~w(
    com.atproto.repo.getRecord
    com.atproto.repo.listRecords
  )

  @repo_procedures ~w(
    com.atproto.repo.createRecord
    com.atproto.repo.putRecord
    com.atproto.repo.deleteRecord
  )

  @impl true
  def init(opts) do
    %{
      domain: Keyword.fetch!(opts, :domain),
      handlers: Keyword.get(opts, :handlers, %{}),
      blob_store: Keyword.get(opts, :blob_store),
      session_store: Keyword.get(opts, :session_store),
      keypair: Keyword.get(opts, :keypair)
    }
  end

  @impl true
  def call(conn, %{domain: domain, handlers: handlers} = config) do
    conn
    |> fetch_query_params()
    |> maybe_parse_body()
    |> route(domain, handlers, config)
  end

  # ------------------------------------------------------------------
  # Routing

  defp route(conn, domain, handlers, config) do
    case {conn.method, conn.path_info} do
      # Well-known endpoints
      {"GET", [".well-known", "did.json"]} ->
        handle_did_doc(conn, domain)

      {"GET", [".well-known", "atproto-did"]} ->
        handle_atproto_did(conn, domain)

      # Built-in server endpoints
      {"GET", ["xrpc", "com.atproto.server.describeServer"]} ->
        handle_describe_server(conn, domain)

      {"POST", ["xrpc", "com.atproto.server.createSession"]} ->
        handle_create_session(conn, domain, config)

      {"POST", ["xrpc", "com.atproto.server.deleteSession"]} ->
        handle_delete_session(conn, config)

      {"POST", ["xrpc", "com.atproto.server.refreshSession"]} ->
        handle_refresh_session(conn, domain, config)

      # Identity
      {"GET", ["xrpc", "com.atproto.identity.resolveHandle"]} ->
        handle_resolve_handle(conn, domain)

      # Blob upload
      {"POST", ["xrpc", "com.atproto.repo.uploadBlob"]} when not is_nil(config.blob_store) ->
        AshAtproto.Blob.Handler.handle(conn, config.blob_store)

      # Feed generator
      {"GET", ["xrpc", "app.bsky.feed.describeFeedGenerator"]} ->
        handle_describe_feed_generator(conn, domain)

      {"GET", ["xrpc", "app.bsky.feed.getFeedSkeleton"]} ->
        handle_get_feed_skeleton(conn, domain, handlers, conn.assigns[:current_did])

      # Repo operations
      {"GET", ["xrpc", nsid]} when nsid in @repo_queries ->
        dispatch_repo_query(conn, domain, nsid)

      {"POST", ["xrpc", nsid]} when nsid in @repo_procedures ->
        dispatch_repo_procedure(conn, domain, nsid)

      {"GET", ["xrpc", nsid]} ->
        dispatch_custom(conn, domain, nsid, handlers, :query)

      {"POST", ["xrpc", nsid]} ->
        dispatch_custom(conn, domain, nsid, handlers, :procedure)

      {"GET", ["lexicons"]} ->
        handle_list_lexicons(conn, domain)

      {"GET", ["lexicons", nsid]} ->
        handle_get_lexicon(conn, domain, nsid)

      _ ->
        xrpc_error(conn, 404, "NotFound", "Endpoint not found: #{conn.request_path}")
    end
  end

  # ------------------------------------------------------------------
  # Well-known and server endpoints

  defp handle_did_doc(conn, domain) do
    did = DomainInfo.service_did(domain)
    handle = DomainInfo.handle(domain)

    if did do
      doc = AshAtproto.Identity.build_did_doc(did,
        handle: handle,
        service_endpoint: "https://#{handle || "example.com"}"
      )
      send_json(conn, 200, doc)
    else
      xrpc_error(conn, 404, "NotFound", "service_did not configured on this domain")
    end
  end

  defp handle_atproto_did(conn, domain) do
    case DomainInfo.service_did(domain) do
      nil -> xrpc_error(conn, 404, "NotFound", "service_did not configured")
      did -> send_resp(conn |> put_resp_content_type("text/plain"), 200, did) |> halt()
    end
  end

  defp handle_describe_server(conn, domain) do
    did = DomainInfo.service_did(domain)
    handle = DomainInfo.handle(domain)
    feed_gens = DomainInfo.feed_generators(domain)

    links =
      if DomainInfo.labeler?(domain), do: %{"privacyPolicy" => nil}, else: %{}

    body = %{
      "did" => did || "did:web:unknown",
      "availableUserDomains" => [handle || "example.com"],
      "inviteCodeRequired" => false,
      "phoneVerificationRequired" => false,
      "links" => links,
      "contact" => %{"email" => nil}
    }

    body =
      if feed_gens != [] do
        Map.put(body, "feedGenerators", Enum.map(feed_gens, & &1.id))
      else
        body
      end

    send_json(conn, 200, body)
  end

  defp handle_create_session(conn, _domain, %{session_store: store, keypair: keypair})
       when not is_nil(store) and not is_nil(keypair) do
    body = conn.body_params
    identifier = body["identifier"]
    password = body["password"]

    # Production: verify credentials against your user store.
    # Here we issue a session for any non-empty credentials as a demonstration stub.
    if identifier && password && String.length(password) > 0 do
      did = if String.starts_with?(identifier, "did:"), do: identifier, else: "did:plc:#{Base.encode16(:crypto.hash(:sha256, identifier), case: :lower) |> binary_part(0, 16)}"
      handle = if String.starts_with?(identifier, "did:"), do: nil, else: identifier

      {:ok, access} = AshAtproto.JWT.sign(%{"sub" => did, "scope" => "com.atproto.access"}, keypair.private, ttl_seconds: 3600)
      {:ok, refresh} = AshAtproto.JWT.sign(%{"sub" => did, "scope" => "com.atproto.refresh"}, keypair.private, ttl_seconds: 86_400 * 30)

      store.put(access, did, handle, refresh)

      send_json(conn, 200, %{
        "did" => did,
        "handle" => handle || identifier,
        "accessJwt" => access,
        "refreshJwt" => refresh
      })
    else
      xrpc_error(conn, 401, "AuthenticationRequired", "Invalid credentials")
    end
  end

  defp handle_create_session(conn, _domain, _config) do
    xrpc_error(conn, 501, "NotImplemented", "Pass :session_store and :keypair to AshAtproto.Plug to enable sessions")
  end

  defp handle_delete_session(conn, %{session_store: store}) when not is_nil(store) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] ->
        store.delete(token)
        send_json(conn, 200, %{})
      _ ->
        xrpc_error(conn, 401, "AuthRequired", "Authorization header required")
    end
  end

  defp handle_delete_session(conn, _config) do
    xrpc_error(conn, 501, "NotImplemented", "Pass :session_store to AshAtproto.Plug to enable sessions")
  end

  defp handle_refresh_session(conn, _domain, %{session_store: store, keypair: keypair})
       when not is_nil(store) and not is_nil(keypair) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> refresh_token | _] ->
        case store.refresh(refresh_token) do
          {:ok, {did, handle}} ->
            {:ok, access} = AshAtproto.JWT.sign(%{"sub" => did, "scope" => "com.atproto.access"}, keypair.private, ttl_seconds: 3600)
            {:ok, new_refresh} = AshAtproto.JWT.sign(%{"sub" => did, "scope" => "com.atproto.refresh"}, keypair.private, ttl_seconds: 86_400 * 30)
            store.put(access, did, handle, new_refresh)
            send_json(conn, 200, %{"did" => did, "handle" => handle, "accessJwt" => access, "refreshJwt" => new_refresh})

          {:error, :invalid_refresh_token} ->
            xrpc_error(conn, 401, "InvalidToken", "Refresh token is invalid or expired")
        end

      _ ->
        xrpc_error(conn, 401, "AuthRequired", "Authorization header required")
    end
  end

  defp handle_refresh_session(conn, _domain, _config) do
    xrpc_error(conn, 501, "NotImplemented", "Pass :session_store and :keypair to enable session refresh")
  end

  defp handle_resolve_handle(conn, _domain) do
    handle = conn.query_params["handle"]

    if handle do
      # Stub: in production resolve handle→DID from your user store
      did = "did:plc:#{Base.encode16(:crypto.hash(:sha256, handle), case: :lower) |> binary_part(0, 16)}"
      send_json(conn, 200, %{"did" => did})
    else
      xrpc_error(conn, 400, "InvalidRequest", "Missing required param: handle")
    end
  end

  defp handle_describe_feed_generator(conn, domain) do
    did = DomainInfo.service_did(domain)
    feeds = DomainInfo.feed_generators(domain)

    body = %{
      "did" => did || "did:web:unknown",
      "feeds" => Enum.map(feeds, fn fg ->
        %{
          "uri" => fg.id,
          "displayName" => fg.display_name || fg.id,
          "description" => fg.description
        }
      end)
    }

    send_json(conn, 200, body)
  end

  defp handle_get_feed_skeleton(conn, domain, handlers, actor_did) do
    feed_uri = conn.query_params["feed"]
    gens = DomainInfo.feed_generators(domain)
    gen = Enum.find(gens, &(&1.id == feed_uri))

    handler_mod = (gen && gen.handler) || Map.get(handlers, "app.bsky.feed.getFeedSkeleton")

    if handler_mod do
      context = %{actor_did: actor_did}
      case AshAtproto.Feed.Handler.call(handler_mod, conn.query_params, context) do
        {:ok, body} -> send_json(conn, 200, body)
        {:error, body} -> send_json(conn, 500, body)
      end
    else
      xrpc_error(conn, 404, "UnknownFeed", "No handler for feed: #{feed_uri}")
    end
  end

  # ------------------------------------------------------------------
  # Built-in com.atproto.repo.* routing

  defp dispatch_repo_query(conn, domain, "com.atproto.repo.getRecord"),
    do: RepoOperations.get_record(conn, domain)

  defp dispatch_repo_query(conn, domain, "com.atproto.repo.listRecords"),
    do: RepoOperations.list_records(conn, domain)

  defp dispatch_repo_procedure(conn, domain, "com.atproto.repo.createRecord"),
    do: RepoOperations.create_record(conn, domain)

  defp dispatch_repo_procedure(conn, domain, "com.atproto.repo.putRecord"),
    do: RepoOperations.put_record(conn, domain)

  defp dispatch_repo_procedure(conn, domain, "com.atproto.repo.deleteRecord"),
    do: RepoOperations.delete_record(conn, domain)

  # ------------------------------------------------------------------
  # Custom XRPC endpoint routing

  defp dispatch_custom(conn, domain, nsid, handlers, kind) do
    # Look for a handler module in the handlers map first
    case Map.get(handlers, nsid) do
      nil ->
        # Fall back to checking whether the domain declares this NSID
        declared? =
          case kind do
            :query ->
              domain |> DomainInfo.xrpc_queries() |> Enum.any?(&(&1.id == nsid))

            :procedure ->
              domain |> DomainInfo.xrpc_procedures() |> Enum.any?(&(&1.id == nsid))
          end

        if declared? do
          xrpc_error(conn, 501, "MethodNotImplemented",
            "#{nsid} is declared but has no handler module. " <>
              "Pass `handlers: %{#{inspect(nsid)} => MyHandler}` to AshAtproto.Plug."
          )
        else
          xrpc_error(conn, 404, "MethodNotFound", "Unknown XRPC method: #{nsid}")
        end

      handler_module ->
        params =
          if kind == :query, do: conn.query_params, else: conn.body_params

        case handler_module.handle(conn, params, domain) do
          {:ok, result} ->
            send_json(conn, 200, result)

          {:error, {status, code, message}} ->
            xrpc_error(conn, status, code, message)

          {:error, message} when is_binary(message) ->
            xrpc_error(conn, 400, "InvalidRequest", message)
        end
    end
  end

  # ------------------------------------------------------------------
  # Lexicon serving

  defp handle_list_lexicons(conn, domain) do
    lexicons =
      domain
      |> Ash.Domain.Info.resources()
      |> Enum.filter(&ResourceInfo.atproto_resource?/1)
      |> Enum.map(&ResourceInfo.nsid/1)

    send_json(conn, 200, %{"lexicons" => lexicons})
  end

  defp handle_get_lexicon(conn, domain, nsid) do
    resource =
      domain
      |> Ash.Domain.Info.resources()
      |> Enum.find(fn r ->
        ResourceInfo.atproto_resource?(r) and ResourceInfo.nsid(r) == nsid
      end)

    if resource do
      lexicon = AshAtproto.Lexicon.generate(resource)
      send_json(conn, 200, lexicon)
    else
      xrpc_error(conn, 404, "NotFound", "No lexicon found for NSID: #{nsid}")
    end
  end

  # ------------------------------------------------------------------
  # Body parsing — handles both pre-parsed (Phoenix) and raw (standalone) bodies

  defp maybe_parse_body(%Plug.Conn{body_params: %Plug.Conn.Unfetched{}} = conn) do
    case Plug.Conn.read_body(conn) do
      {:ok, body, conn} ->
        conn = Plug.Conn.assign(conn, :raw_body, body)

        case Jason.decode(body) do
          {:ok, params} -> %{conn | body_params: params}
          _ -> %{conn | body_params: %{}}
        end

      _ ->
        %{conn | body_params: %{}}
    end
  end

  defp maybe_parse_body(conn), do: conn

  # ------------------------------------------------------------------
  # Response helpers

  defp send_json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
    |> halt()
  end

  defp xrpc_error(conn, status, code, message) do
    send_json(conn, status, %{"error" => code, "message" => message})
  end
end
