defmodule AshAtproto.PlugTest do
  use ExUnit.Case, async: true

  alias Plug.Test

  @opts AshAtproto.Plug.init(domain: AshAtproto.Test.Social)

  # -------------------------------------------------------------------------
  # Lexicon serving

  describe "GET /lexicons" do
    test "lists all lexicon NSIDs in the domain" do
      conn = Test.conn(:get, "/lexicons") |> AshAtproto.Plug.call(@opts)
      assert conn.status == 200
      body = Jason.decode!(conn.resp_body)
      assert "app.bsky.feed.post" in body["lexicons"]
      assert "app.bsky.feed.like" in body["lexicons"]
    end
  end

  describe "GET /lexicons/:nsid" do
    test "returns the full lexicon JSON for a known NSID" do
      conn =
        Test.conn(:get, "/lexicons/app.bsky.feed.post")
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 200
      body = Jason.decode!(conn.resp_body)
      assert body["lexicon"] == 1
      assert body["id"] == "app.bsky.feed.post"
      assert body["defs"]["main"]["type"] == "record"
    end

    test "returns 404 for an unknown NSID" do
      conn =
        Test.conn(:get, "/lexicons/io.does.not.exist")
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 404
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "NotFound"
    end
  end

  # -------------------------------------------------------------------------
  # XRPC routing errors

  describe "unknown XRPC method" do
    test "returns 404 MethodNotFound" do
      conn =
        Test.conn(:get, "/xrpc/io.unknown.method")
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 404
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "MethodNotFound"
    end
  end

  describe "declared XRPC method with no handler" do
    test "returns 501 MethodNotImplemented" do
      conn =
        Test.conn(:get, "/xrpc/app.bsky.feed.getTimeline")
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 501
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "MethodNotImplemented"
      assert body["message"] =~ "no handler module"
    end
  end

  describe "unknown collection" do
    test "getRecord with unknown collection returns 400" do
      conn =
        Test.conn(:get, "/xrpc/com.atproto.repo.getRecord?collection=io.bad.nsid&rkey=abc")
        |> Plug.Conn.fetch_query_params()
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 400
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "InvalidRequest"
    end

    test "listRecords with unknown collection returns 400" do
      conn =
        Test.conn(:get, "/xrpc/com.atproto.repo.listRecords?collection=io.bad.nsid")
        |> Plug.Conn.fetch_query_params()
        |> AshAtproto.Plug.call(@opts)

      assert conn.status == 400
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "InvalidRequest"
    end
  end

  # -------------------------------------------------------------------------
  # Custom handler routing

  describe "custom handler" do
    defmodule EchoHandler do
      @behaviour AshAtproto.Plug.Handler

      @impl true
      def handle(_conn, params, _domain) do
        {:ok, %{"echo" => params}}
      end
    end

    test "GET query is dispatched to handler with query_params" do
      opts =
        AshAtproto.Plug.init(
          domain: AshAtproto.Test.Social,
          handlers: %{"app.bsky.feed.getTimeline" => EchoHandler}
        )

      conn =
        Test.conn(:get, "/xrpc/app.bsky.feed.getTimeline?foo=bar")
        |> AshAtproto.Plug.call(opts)

      assert conn.status == 200
      body = Jason.decode!(conn.resp_body)
      assert body["echo"]["foo"] == "bar"
    end

    test "handler returning {:error, {status, code, msg}} propagates as XRPC error" do
      defmodule FailHandler do
        @behaviour AshAtproto.Plug.Handler

        @impl true
        def handle(_conn, _params, _domain) do
          {:error, {403, "Forbidden", "not allowed"}}
        end
      end

      opts =
        AshAtproto.Plug.init(
          domain: AshAtproto.Test.Social,
          handlers: %{"app.bsky.graph.follow" => FailHandler}
        )

      conn =
        Test.conn(:post, "/xrpc/app.bsky.graph.follow")
        |> Map.put(:body_params, %{})
        |> AshAtproto.Plug.call(opts)

      assert conn.status == 403
      body = Jason.decode!(conn.resp_body)
      assert body["error"] == "Forbidden"
    end
  end

  # -------------------------------------------------------------------------
  # Serializer unit tests

  describe "AshAtproto.Plug.Serializer.to_json/1" do
    test "maps :atproto_type to '$type', drops nil values" do
      # Build a fake struct that looks like a loaded Ash resource
      # We use AshAtproto.Test.Post's struct fields directly
      record = %AshAtproto.Test.Post{
        rkey: "3kv5cqjkfkk26",
        atproto_type: "app.bsky.feed.post",
        cid: nil,
        text: "Hello world",
        created_at: "2024-01-01T00:00:00Z",
        like_count: nil,
        langs: nil,
        embed: nil
      }

      json = AshAtproto.Plug.Serializer.to_json(record)

      assert json["$type"] == "app.bsky.feed.post"
      assert json["rkey"] == "3kv5cqjkfkk26"
      assert json["text"] == "Hello world"
      assert json["createdAt"] == "2024-01-01T00:00:00Z"
      # nil values are omitted
      refute Map.has_key?(json, "cid")
      refute Map.has_key?(json, "likeCount")
    end
  end

  describe "AshAtproto.Plug.Serializer.from_json/2" do
    test "converts camelCase JSON keys back to Ash attribute atoms" do
      record_body = %{
        "text" => "Hello",
        "createdAt" => "2024-01-01T00:00:00Z",
        "likeCount" => 5,
        "$type" => "app.bsky.feed.post"
      }

      params = AshAtproto.Plug.Serializer.from_json(record_body, AshAtproto.Test.Post)

      assert params[:text] == "Hello"
      assert params[:created_at] == "2024-01-01T00:00:00Z"
      assert params[:like_count] == 5
      # $type is not a declared property — ignored
      refute Map.has_key?(params, :atproto_type)
    end
  end
end
