defmodule AshAtproto.Feed.Handler do
  @moduledoc """
  Behaviour for AT Protocol feed generator skeleton endpoints.

  Implement this to power a `app.bsky.feed.getFeedSkeleton` XRPC endpoint.
  Register your handler in the domain DSL and the `AshAtproto.Plug` will
  route requests to it automatically.

  ## Example

      defmodule MyApp.TimelineFeed do
        @behaviour AshAtproto.Feed.Handler

        @impl true
        def feed_generator_did, do: "did:web:feed.myapp.example"

        @impl true
        def get_feed_skeleton(%{"limit" => limit, "cursor" => cursor}, _context) do
          limit = String.to_integer(limit || "20") |> min(100)
          posts = MyApp.Posts.get_timeline(limit: limit, cursor: cursor)

          {:ok, %{
            feed: Enum.map(posts, &%{"post" => &1.at_uri}),
            cursor: List.last(posts)&.rkey
          }}
        end
      end

  ## Domain DSL registration

      defmodule MyApp.Social do
        use Ash.Domain, extensions: [AshAtproto.Domain]

        atproto do
          service_did "did:web:myapp.example"

          feed_generator "at://did:web:myapp.example/app.bsky.feed.generator/timeline" do
            display_name "My Timeline"
            description "Personalised timeline"
            handler MyApp.TimelineFeed
          end
        end
      end
  """

  @doc "Return the DID of this feed generator service (for the descriptor endpoint)."
  @callback feed_generator_did() :: String.t()

  @doc """
  Compute and return a feed skeleton.

  `params` contains XRPC query params: `"feed"`, `"limit"`, `"cursor"`, etc.
  `context` contains `%{actor_did: did_or_nil}` from the authenticated request.

  Return `{:ok, %{feed: [%{"post" => at_uri}], cursor: cursor_or_nil}}`.
  """
  @callback get_feed_skeleton(params :: map(), context :: map()) ::
              {:ok, %{feed: [%{String.t() => String.t()}], cursor: String.t() | nil}}
              | {:error, term()}

  @optional_callbacks [feed_generator_did: 0]

  @doc "Invoke a handler and normalise its response for the XRPC wire format."
  @spec call(module(), map(), map()) :: {:ok, map()} | {:error, map()}
  def call(handler_module, params, context) do
    case handler_module.get_feed_skeleton(params, context) do
      {:ok, %{feed: feed} = result} ->
        body = %{"feed" => Enum.map(feed, &normalise_feed_item/1)}
        body = if cursor = result[:cursor], do: Map.put(body, "cursor", cursor), else: body
        {:ok, body}

      {:error, reason} ->
        {:error, %{"error" => "FeedGeneratorError", "message" => inspect(reason)}}
    end
  end

  defp normalise_feed_item(%{"post" => _} = item), do: item
  defp normalise_feed_item(%{post: at_uri}), do: %{"post" => at_uri}
  defp normalise_feed_item(at_uri) when is_binary(at_uri), do: %{"post" => at_uri}
end
