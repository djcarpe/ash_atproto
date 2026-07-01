defmodule AshAtproto.Plug.RepoOperations do
  @moduledoc """
  Handles the five standard `com.atproto.repo.*` XRPC operations.

  Each function receives a `Plug.Conn` and the domain module, resolves the
  target Ash resource by matching the `collection` param against each
  resource's configured NSID, then delegates to the corresponding Ash action.
  """

  import Plug.Conn

  require Ash.Query

  alias AshAtproto.{Resource.Info, Types.AtUri}
  alias AshAtproto.Plug.Serializer

  # ------------------------------------------------------------------
  # Public handlers

  @doc """
  `GET /xrpc/com.atproto.repo.getRecord?repo=...&collection=...&rkey=...`

  Returns:
    `{"uri": "at://...", "cid": "...", "value": {...}}`
  """
  def get_record(conn, domain) do
    %{"collection" => collection, "rkey" => rkey} = require_params(conn, ["collection", "rkey"])
    repo = conn.query_params["repo"]

    with {:resource, resource} when not is_nil(resource) <- {:resource, find_resource(domain, collection)},
         {:ok, [record | _]} <- read_by_rkey(resource, rkey) do
      uri = AtUri.build(repo || "did:unknown", collection, rkey)
      send_json(conn, 200, %{
        "uri" => uri,
        "cid" => record.cid,
        "value" => Serializer.to_json(record)
      })
    else
      {:resource, nil} ->
        xrpc_error(conn, 400, "InvalidRequest", "Unknown collection: #{collection}")

      {:ok, []} ->
        xrpc_error(conn, 404, "RecordNotFound", "Record not found: #{collection}/#{rkey}")

      {:missing, missing} ->
        xrpc_error(conn, 400, "InvalidRequest", "Missing required params: #{Enum.join(missing, ", ")}")

      {:error, error} ->
        xrpc_error(conn, 500, "InternalServerError", Exception.message(error))
    end
  end

  @doc """
  `GET /xrpc/com.atproto.repo.listRecords?repo=...&collection=...&limit=25&cursor=...`

  Returns:
    `{"cursor": "...", "records": [{"uri": "...", "cid": "...", "value": {...}}, ...]}`
  """
  def list_records(conn, domain) do
    params = conn.query_params
    collection = params["collection"]
    repo = params["repo"]
    limit = parse_int(params["limit"], 50) |> min(100)
    cursor = params["cursor"]

    with {:resource, resource} when not is_nil(resource) <- {:resource, find_resource(domain, collection)},
         {:ok, records} <- run_list(resource, limit, cursor) do
      serialized =
        Enum.map(records, fn record ->
          %{
            "uri" => AtUri.build(repo || "did:unknown", collection, record.rkey),
            "cid" => record.cid,
            "value" => Serializer.to_json(record)
          }
        end)

      next_cursor =
        if length(records) == limit,
          do: List.last(records).rkey,
          else: nil

      body = %{"records" => serialized}
      body = if next_cursor, do: Map.put(body, "cursor", next_cursor), else: body
      send_json(conn, 200, body)
    else
      {:resource, nil} ->
        xrpc_error(conn, 400, "InvalidRequest", "Unknown collection: #{collection}")

      {:error, error} ->
        xrpc_error(conn, 500, "InternalServerError", Exception.message(error))
    end
  end

  @doc """
  `POST /xrpc/com.atproto.repo.createRecord`

  Body: `{"repo": "...", "collection": "...", "rkey": "...", "record": {...}}`

  Returns:
    `{"uri": "at://...", "cid": "...", "validationStatus": "valid"}`
  """
  def create_record(conn, domain) do
    body = conn.body_params
    collection = body["collection"]
    repo = body["repo"]
    record_data = body["record"] || %{}

    with {:resource, resource} when not is_nil(resource) <- {:resource, find_resource(domain, collection)},
         params <- build_params(resource, record_data, body["rkey"]),
         {:ok, record} <- run_create(resource, params) do
      uri = AtUri.build(repo || "did:unknown", collection, record.rkey)
      send_json(conn, 200, %{
        "uri" => uri,
        "cid" => record.cid,
        "validationStatus" => "valid"
      })
    else
      {:resource, nil} ->
        xrpc_error(conn, 400, "InvalidRequest", "Unknown collection: #{collection}")

      {:error, error} ->
        xrpc_error(conn, 400, "InvalidRequest", format_ash_error(error))
    end
  end

  @doc """
  `POST /xrpc/com.atproto.repo.putRecord`

  Body: `{"repo": "...", "collection": "...", "rkey": "...", "record": {...}}`

  Upserts the record — creates if it doesn't exist, updates if it does.

  Returns:
    `{"uri": "at://...", "cid": "...", "validationStatus": "valid"}`
  """
  def put_record(conn, domain) do
    body = conn.body_params
    collection = body["collection"]
    repo = body["repo"]
    rkey = body["rkey"]
    record_data = body["record"] || %{}

    with {:resource, resource} when not is_nil(resource) <- {:resource, find_resource(domain, collection)},
         params <- build_params(resource, record_data, rkey),
         result <- upsert(resource, rkey, params) do
      case result do
        {:ok, record} ->
          uri = AtUri.build(repo || "did:unknown", collection, record.rkey)
          send_json(conn, 200, %{
            "uri" => uri,
            "cid" => record.cid,
            "validationStatus" => "valid"
          })

        {:error, error} ->
          xrpc_error(conn, 400, "InvalidRequest", format_ash_error(error))
      end
    else
      {:resource, nil} ->
        xrpc_error(conn, 400, "InvalidRequest", "Unknown collection: #{collection}")
    end
  end

  @doc """
  `POST /xrpc/com.atproto.repo.deleteRecord`

  Body: `{"repo": "...", "collection": "...", "rkey": "..."}`

  Returns: `{}`
  """
  def delete_record(conn, domain) do
    body = conn.body_params
    collection = body["collection"]
    rkey = body["rkey"]

    with {:resource, resource} when not is_nil(resource) <- {:resource, find_resource(domain, collection)},
         {:ok, [record | _]} <- read_by_rkey(resource, rkey),
         :ok <- Ash.destroy(record, action: :delete_record) do
      send_json(conn, 200, %{})
    else
      {:resource, nil} ->
        xrpc_error(conn, 400, "InvalidRequest", "Unknown collection: #{collection}")

      {:ok, []} ->
        xrpc_error(conn, 404, "RecordNotFound", "Record not found: #{collection}/#{rkey}")

      {:error, error} ->
        xrpc_error(conn, 500, "InternalServerError", format_ash_error(error))
    end
  end

  # ------------------------------------------------------------------
  # Ash data access

  defp read_by_rkey(resource, rkey) do
    resource
    |> Ash.Query.for_read(:get_record)
    |> Ash.Query.filter(rkey == ^rkey)
    |> Ash.read()
  end

  defp run_list(resource, limit, cursor) do
    # Cursor is the last rkey seen; data layers that support filtering can
    # extend this with `Ash.Query.filter(query, rkey > ^cursor)`.
    result =
      resource
      |> Ash.Query.for_read(:list_records)
      |> Ash.Query.limit(limit)
      |> Ash.read()

    case {result, cursor} do
      {{:ok, records}, nil} ->
        {:ok, records}

      {{:ok, records}, cursor} ->
        # In-process fallback: drop records up to and including the cursor rkey
        filtered = Enum.drop_while(records, &(&1.rkey <= cursor))
        {:ok, Enum.take(filtered, limit)}

      {err, _} ->
        err
    end
  end

  defp run_create(resource, params) do
    resource
    |> Ash.Changeset.for_create(:create_record, params)
    |> Ash.create()
  end

  defp upsert(resource, rkey, params) do
    case read_by_rkey(resource, rkey) do
      {:ok, [record | _]} ->
        # :rkey is the primary key — don't pass it as a changeset input on update
        record
        |> Ash.Changeset.for_update(:put_record, Map.delete(params, :rkey))
        |> Ash.update()

      {:ok, []} ->
        run_create(resource, Map.put(params, :rkey, rkey))

      {:error, _} = err ->
        err
    end
  end

  # ------------------------------------------------------------------
  # Helpers

  defp find_resource(domain, collection) when is_binary(collection) do
    domain
    |> Ash.Domain.Info.resources()
    |> Enum.find(fn resource ->
      Info.atproto_resource?(resource) and Info.nsid(resource) == collection
    end)
  end

  defp find_resource(_domain, _), do: nil

  defp build_params(resource, record_data, rkey) do
    params = Serializer.from_json(record_data, resource)
    if rkey, do: Map.put(params, :rkey, rkey), else: params
  end

  defp require_params(conn, keys) do
    missing = Enum.reject(keys, &Map.has_key?(conn.query_params, &1))
    if missing == [], do: conn.query_params, else: {:missing, missing}
  end

  defp parse_int(nil, default), do: default
  defp parse_int(s, default) do
    case Integer.parse(s) do
      {n, ""} when n > 0 -> n
      _ -> default
    end
  end

  defp format_ash_error(%{errors: [_ | _] = errors}) do
    errors
    |> Enum.map(&Exception.message/1)
    |> Enum.join("; ")
  end

  defp format_ash_error(error), do: Exception.message(error)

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
