#!/usr/bin/env elixir
#
# Standalone AshAtproto XRPC server
#
# Adds to mix.exs deps:
#   {:plug, "~> 1.14"},
#   {:bandit, "~> 1.5"}
#
# Then run from the project root:
#   mix run --no-halt examples/standalone_server.exs
#
# The server starts on http://localhost:4000.  Try the curl examples below.
#

# ---------------------------------------------------------------------------
# Resource and domain definitions
# ---------------------------------------------------------------------------

defmodule Server.Post do
  use Ash.Resource,
    domain: Server.Blog,
    data_layer: Ash.DataLayer.Simple,
    extensions: [AshAtproto.Resource]

  atproto do
    nsid "io.example.blog.post"
    key_type :tid
    description "A blog post served over XRPC"

    property :title do
      type :string
      required true
      max_length 300
    end

    property :body do
      type :string
      required true
      max_length 10_000
    end

    property :created_at do
      type :string
      format :datetime
      required true
      json_name "createdAt"
    end

    property :tags do
      type :array
      items :string
      max_items 10
    end
  end
end

defmodule Server.Blog do
  use Ash.Domain,
    extensions: [AshAtproto.Domain],
    validate_config_inclusion?: false

  resources do
    resource Server.Post
  end

  atproto do
    service_did "did:web:localhost"
    handle "localhost"

    xrpc do
      query "io.example.blog.getTimeline" do
        description "Returns recent posts (demo — returns static fixture data)"
      end
    end
  end
end

# ---------------------------------------------------------------------------
# Custom XRPC handler
# ---------------------------------------------------------------------------

defmodule Server.Handlers.GetTimeline do
  @behaviour AshAtproto.Plug.Handler

  @impl true
  def handle(_conn, params, _domain) do
    limit = params |> Map.get("limit", "10") |> parse_int(10) |> min(50)

    # In a real app you'd query Ash here; this returns static fixture data.
    posts =
      for i <- 1..limit do
        %{
          "uri" => "at://did:web:localhost/io.example.blog.post/tid#{String.pad_leading(to_string(i), 4, "0")}",
          "cid" => nil,
          "value" => %{
            "$type" => "io.example.blog.post",
            "title" => "Post #{i}",
            "body" => "Body of post #{i}",
            "createdAt" => DateTime.utc_now() |> DateTime.to_iso8601()
          }
        }
      end

    {:ok, %{"cursor" => nil, "feed" => posts}}
  end

  defp parse_int(s, default) when is_binary(s) do
    case Integer.parse(s) do
      {n, ""} when n > 0 -> n
      _ -> default
    end
  end
  defp parse_int(n, _) when is_integer(n), do: n
  defp parse_int(_, default), do: default
end

# ---------------------------------------------------------------------------
# Plug pipeline
# ---------------------------------------------------------------------------

defmodule Server.XrpcPipeline do
  use Plug.Builder

  # JSON body parsing — required for POST endpoints
  plug Plug.Parsers,
    parsers: [:json],
    pass: ["*/*"],
    json_decoder: Jason

  # The XRPC + lexicon server
  plug AshAtproto.Plug,
    domain: Server.Blog,
    handlers: %{
      "io.example.blog.getTimeline" => Server.Handlers.GetTimeline
    }
end

# ---------------------------------------------------------------------------
# Start
# ---------------------------------------------------------------------------

port = String.to_integer(System.get_env("PORT", "4000"))

IO.puts("""
Starting AshAtproto XRPC server on http://localhost:#{port}

Endpoints
  GET  /lexicons
  GET  /lexicons/:nsid
  GET  /xrpc/com.atproto.repo.getRecord?collection=...&rkey=...
  GET  /xrpc/com.atproto.repo.listRecords?collection=...&limit=25
  POST /xrpc/com.atproto.repo.createRecord
  POST /xrpc/com.atproto.repo.putRecord
  POST /xrpc/com.atproto.repo.deleteRecord
  GET  /xrpc/io.example.blog.getTimeline

NOTE: This demo uses Ash.DataLayer.Simple (in-memory, per-request only).
      Records created in one request will NOT be visible in the next.
      Use AshPostgres or AshSQLite for persistent data.
""")

{:ok, _} = Bandit.start_link(plug: Server.XrpcPipeline, port: port)

# Keep the script alive
Process.sleep(:infinity)

# ---------------------------------------------------------------------------
# curl examples (run these in another terminal)
# ---------------------------------------------------------------------------
#
# List all lexicons:
#   curl http://localhost:4000/lexicons
#
# Get the post lexicon schema:
#   curl http://localhost:4000/lexicons/io.example.blog.post | jq .
#
# Create a record:
#   curl -s -X POST http://localhost:4000/xrpc/com.atproto.repo.createRecord \
#     -H "Content-Type: application/json" \
#     -d '{
#       "repo": "did:plc:testuser",
#       "collection": "io.example.blog.post",
#       "record": {
#         "$type": "io.example.blog.post",
#         "title": "Hello from ash_atproto",
#         "body": "This record was created over XRPC.",
#         "createdAt": "2024-06-01T12:00:00Z"
#       }
#     }'
#
# Get a record (replace TID with one returned above):
#   curl "http://localhost:4000/xrpc/com.atproto.repo.getRecord?repo=did:plc:testuser&collection=io.example.blog.post&rkey=<tid>"
#
# List records:
#   curl "http://localhost:4000/xrpc/com.atproto.repo.listRecords?collection=io.example.blog.post&limit=10"
#
# Custom XRPC query:
#   curl "http://localhost:4000/xrpc/io.example.blog.getTimeline?limit=3" | jq .
#
# Delete a record:
#   curl -X POST http://localhost:4000/xrpc/com.atproto.repo.deleteRecord \
#     -H "Content-Type: application/json" \
#     -d '{
#       "repo": "did:plc:testuser",
#       "collection": "io.example.blog.post",
#       "rkey": "<tid>"
#     }'
