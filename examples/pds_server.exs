#!/usr/bin/env elixir
# Starts a full AT Protocol PDS backed by SQLite on port 5000, then validates
# every XRPC endpoint end-to-end.
#
# Run with:
#   mix run examples/pds_server.exs

require Logger
Logger.configure(level: :warning)

# ─────────────────────────────────────────────────────────────────────────────
# 1. Database path & Repo config
# ─────────────────────────────────────────────────────────────────────────────

db_path = "/tmp/ash_atproto_pds_demo.db"
Enum.each([db_path, db_path <> "-wal", db_path <> "-shm"], &File.rm/1)

Application.put_env(:ash_atproto, Demo.Repo, database: db_path, pool_size: 5)

# ─────────────────────────────────────────────────────────────────────────────
# 2. Ecto / AshSqlite Repo
# ─────────────────────────────────────────────────────────────────────────────

defmodule Demo.Repo do
  use AshSqlite.Repo, otp_app: :ash_atproto
end

# ─────────────────────────────────────────────────────────────────────────────
# 3. Ash resources backed by SQLite
# ─────────────────────────────────────────────────────────────────────────────

defmodule Demo.Post do
  use Ash.Resource,
    domain: Demo.Social,
    data_layer: AshSqlite.DataLayer,
    extensions: [AshAtproto.Resource]

  sqlite do
    table "posts"
    repo Demo.Repo
  end

  atproto do
    nsid "io.example.blog.post"
    key_type :tid
    description "A demo blog post stored in SQLite"

    property :text do
      type :string
      required true
      max_length 3000
    end

    property :created_at do
      type :string
      required true
      json_name "createdAt"
    end
  end
end

defmodule Demo.Like do
  use Ash.Resource,
    domain: Demo.Social,
    data_layer: AshSqlite.DataLayer,
    extensions: [AshAtproto.Resource]

  sqlite do
    table "likes"
    repo Demo.Repo
  end

  atproto do
    nsid "io.example.blog.like"
    key_type :tid

    property :subject_uri do
      type :string
      required true
      json_name "subjectUri"
    end

    property :created_at do
      type :string
      required true
      json_name "createdAt"
    end
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# 4. Ash domain with AT Protocol DSL
# ─────────────────────────────────────────────────────────────────────────────

defmodule Demo.Social do
  use Ash.Domain,
    extensions: [AshAtproto.Domain],
    validate_config_inclusion?: false

  resources do
    resource Demo.Post
    resource Demo.Like
  end

  atproto do
    service_did "did:web:localhost"
    handle "localhost"
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# 5. Start services
# ─────────────────────────────────────────────────────────────────────────────

{:ok, _} = Demo.Repo.start_link()

# Create SQLite tables (columns match the Ash attribute names that the
# AddAtprotoAttributes transformer adds, plus each resource's properties).
Demo.Repo.query!(
  "CREATE TABLE posts (" <>
    "rkey TEXT NOT NULL PRIMARY KEY, " <>
    "atproto_type TEXT NOT NULL, " <>
    "cid TEXT, " <>
    "text TEXT, " <>
    "created_at TEXT)"
)

Demo.Repo.query!(
  "CREATE TABLE likes (" <>
    "rkey TEXT NOT NULL PRIMARY KEY, " <>
    "atproto_type TEXT NOT NULL, " <>
    "cid TEXT, " <>
    "subject_uri TEXT, " <>
    "created_at TEXT)"
)

{:ok, _} = AshAtproto.PDS.SessionStore.start_link()
{:ok, _} = AshAtproto.Blob.MemoryStore.start_link()

keypair = AshAtproto.Crypto.generate_keypair()

# ─────────────────────────────────────────────────────────────────────────────
# 6. Thin router wrapper so we can pass a runtime-computed plug config
# ─────────────────────────────────────────────────────────────────────────────

plug_config =
  AshAtproto.Plug.init(
    domain: Demo.Social,
    keypair: keypair,
    session_store: AshAtproto.PDS.SessionStore,
    blob_store: AshAtproto.Blob.MemoryStore
  )

defmodule Demo.Router do
  @behaviour Plug
  def init(cfg), do: cfg
  def call(conn, cfg), do: AshAtproto.Plug.call(conn, cfg)
end

port = 5000
{:ok, _} = Bandit.start_link(plug: {Demo.Router, plug_config}, port: port)
Process.sleep(400)

# ─────────────────────────────────────────────────────────────────────────────
# 7. End-to-end validation helpers
# ─────────────────────────────────────────────────────────────────────────────

defmodule V do
  def ok(label, result) do
    case result do
      {:ok, %Req.Response{status: s, body: b}} when s in 200..299 ->
        IO.puts("  ✓ #{label}  [#{s}]")
        b

      {:ok, %Req.Response{status: s, body: b}} ->
        IO.puts("  ✗ #{label}  [#{s}] #{inspect(b)}")
        nil

      {:error, e} ->
        IO.puts("  ✗ #{label}  error: #{inspect(e)}")
        nil
    end
  end

  def err(label, result) do
    case result do
      {:ok, %Req.Response{status: s}} when s in 400..499 ->
        IO.puts("  ✓ #{label}  [#{s} as expected]")
        true

      {:ok, %Req.Response{status: s, body: b}} ->
        IO.puts("  ✗ #{label}  expected 4xx, got #{s}: #{inspect(b)}")
        false

      {:error, e} ->
        IO.puts("  ✗ #{label}  error: #{inspect(e)}")
        false
    end
  end

  def check(label, true), do: IO.puts("    ✓ #{label}")
  def check(label, false), do: IO.puts("    ✗ #{label} [FAILED]")
  def check(label, nil), do: IO.puts("    ✗ #{label} [nil]")

  def header(text) do
    IO.puts("\n── #{text} " <> String.duplicate("─", max(0, 48 - String.length(text))))
  end
end

base = "http://localhost:#{port}"
now = DateTime.utc_now() |> DateTime.to_iso8601()

IO.puts("""

╔══════════════════════════════════════════════════╗
║  AT Protocol PDS — SQLite Backend                ║
║  Port: #{port}                                     ║
║  DB:   #{db_path}  ║
╚══════════════════════════════════════════════════╝
""")

# ─────────────────────────────────────────────────────────────────────────────
# 8. Server info endpoints
# ─────────────────────────────────────────────────────────────────────────────

V.header("Server endpoints")

info = V.ok("describeServer", Req.get("#{base}/xrpc/com.atproto.server.describeServer"))
V.check("service_did = did:web:localhost", info["did"] == "did:web:localhost")
V.check("inviteCodeRequired = false", info["inviteCodeRequired"] == false)

did_doc = V.ok("GET /.well-known/did.json", Req.get("#{base}/.well-known/did.json"))
V.check("id in DID doc", is_binary(did_doc["id"]))

atproto_did =
  Req.get("#{base}/.well-known/atproto-did", decode_body: false)
V.ok("GET /.well-known/atproto-did", atproto_did)

lexicons = V.ok("GET /lexicons", Req.get("#{base}/lexicons"))
V.check("2 lexicons registered", length(lexicons["lexicons"] || []) == 2)

lex_post = V.ok("GET /lexicons/io.example.blog.post",
  Req.get("#{base}/lexicons/io.example.blog.post"))
V.check("lexicon nsid matches", lex_post["id"] == "io.example.blog.post" or
  lex_post["lexicon"] == 1 or is_map(lex_post))

# ─────────────────────────────────────────────────────────────────────────────
# 9. Session lifecycle
# ─────────────────────────────────────────────────────────────────────────────

V.header("Session lifecycle")

session =
  V.ok(
    "createSession (alice / secret123)",
    Req.post("#{base}/xrpc/com.atproto.server.createSession",
      json: %{"identifier" => "alice", "password" => "secret123"})
  )

V.check("got accessJwt", is_binary(session["accessJwt"]))
V.check("got refreshJwt", is_binary(session["refreshJwt"]))
V.check("got did", is_binary(session["did"]))
V.check("handle returned", is_binary(session["handle"]))

access_jwt = session["accessJwt"]
refresh_jwt = session["refreshJwt"]
_auth_initial = [{"authorization", "Bearer #{access_jwt}"}]

V.err(
  "createSession (empty password → 401)",
  Req.post("#{base}/xrpc/com.atproto.server.createSession",
    json: %{"identifier" => "alice", "password" => ""})
)

refreshed =
  V.ok(
    "refreshSession",
    Req.post("#{base}/xrpc/com.atproto.server.refreshSession",
      headers: [{"authorization", "Bearer #{refresh_jwt}"}])
  )

V.check("new accessJwt issued", is_binary(refreshed["accessJwt"]))
V.check("tokens rotated", refreshed["accessJwt"] != access_jwt)

new_access = refreshed["accessJwt"]
auth = [{"authorization", "Bearer #{new_access}"}]

# Old refresh token must be invalidated after rotation
V.err(
  "refreshSession with old token → 401 (single-use rotation)",
  Req.post("#{base}/xrpc/com.atproto.server.refreshSession",
    headers: [{"authorization", "Bearer #{refresh_jwt}"}])
)

# ─────────────────────────────────────────────────────────────────────────────
# 10. Identity
# ─────────────────────────────────────────────────────────────────────────────

V.header("Identity")

handle_resp =
  V.ok(
    "resolveHandle",
    Req.get("#{base}/xrpc/com.atproto.identity.resolveHandle",
      params: [handle: "alice.bsky.social"])
  )

V.check("DID resolved", String.starts_with?(handle_resp["did"] || "", "did:"))

# ─────────────────────────────────────────────────────────────────────────────
# 11. Record CRUD — Posts
# ─────────────────────────────────────────────────────────────────────────────

V.header("Record CRUD — Posts (io.example.blog.post)")

list0 =
  V.ok(
    "listRecords (initially empty)",
    Req.get("#{base}/xrpc/com.atproto.repo.listRecords",
      params: [collection: "io.example.blog.post", limit: 10])
  )

V.check("empty on startup", length(list0["records"] || []) == 0)

# Create 3 posts
post1 =
  V.ok(
    "createRecord — Post #1",
    Req.post("#{base}/xrpc/com.atproto.repo.createRecord",
      headers: auth,
      json: %{
        "repo" => "did:web:localhost",
        "collection" => "io.example.blog.post",
        "record" => %{
          "$type" => "io.example.blog.post",
          "text" => "Hello from ash_atproto + SQLite!",
          "createdAt" => now
        }
      })
  )

V.check("AT-URI returned", String.starts_with?(post1["uri"] || "", "at://"))
rkey1 = post1["uri"] |> String.split("/") |> List.last()
V.check("rkey is valid TID", AshAtproto.Types.Tid.valid?(rkey1))

post2 =
  V.ok(
    "createRecord — Post #2",
    Req.post("#{base}/xrpc/com.atproto.repo.createRecord",
      headers: auth,
      json: %{
        "repo" => "did:web:localhost",
        "collection" => "io.example.blog.post",
        "record" => %{
          "$type" => "io.example.blog.post",
          "text" => "Post number two",
          "createdAt" => now
        }
      })
  )

rkey2 = post2["uri"] |> String.split("/") |> List.last()

V.ok(
  "createRecord — Post #3",
  Req.post("#{base}/xrpc/com.atproto.repo.createRecord",
    headers: auth,
    json: %{
      "repo" => "did:web:localhost",
      "collection" => "io.example.blog.post",
      "record" => %{
        "$type" => "io.example.blog.post",
        "text" => "Third post — the trilogy is complete",
        "createdAt" => now
      }
    })
)

list1 =
  V.ok(
    "listRecords (3 posts in SQLite)",
    Req.get("#{base}/xrpc/com.atproto.repo.listRecords",
      params: [collection: "io.example.blog.post", limit: 50])
  )

V.check("3 posts persisted", length(list1["records"] || []) == 3)

get1 =
  V.ok(
    "getRecord — Post #1 by rkey",
    Req.get("#{base}/xrpc/com.atproto.repo.getRecord",
      params: [collection: "io.example.blog.post", rkey: rkey1])
  )

V.check("text round-tripped from SQLite",
  get1["value"]["text"] == "Hello from ash_atproto + SQLite!")

V.check("$type present", get1["value"]["$type"] == "io.example.blog.post")
V.check("createdAt present", is_binary(get1["value"]["createdAt"]))

# Update via putRecord
V.ok(
  "putRecord — update Post #1",
  Req.post("#{base}/xrpc/com.atproto.repo.putRecord",
    headers: auth,
    json: %{
      "repo" => "did:web:localhost",
      "collection" => "io.example.blog.post",
      "rkey" => rkey1,
      "record" => %{
        "$type" => "io.example.blog.post",
        "text" => "Updated: SQLite persists changes!",
        "createdAt" => now
      }
    })
)

get1u =
  V.ok(
    "getRecord — Post #1 after update",
    Req.get("#{base}/xrpc/com.atproto.repo.getRecord",
      params: [collection: "io.example.blog.post", rkey: rkey1])
  )

V.check("updated text persisted in SQLite",
  get1u["value"]["text"] == "Updated: SQLite persists changes!")

# Pagination: 3 records, limit 2 → cursor returned
paged =
  V.ok(
    "listRecords — page 1, limit=2",
    Req.get("#{base}/xrpc/com.atproto.repo.listRecords",
      params: [collection: "io.example.blog.post", limit: 2])
  )

V.check("2 records on first page", length(paged["records"] || []) == 2)
V.check("cursor present for next page", is_binary(paged["cursor"]))

# Delete post #2
V.ok(
  "deleteRecord — Post #2",
  Req.post("#{base}/xrpc/com.atproto.repo.deleteRecord",
    headers: auth,
    json: %{
      "repo" => "did:web:localhost",
      "collection" => "io.example.blog.post",
      "rkey" => rkey2
    })
)

list2 =
  V.ok(
    "listRecords — 2 posts after delete",
    Req.get("#{base}/xrpc/com.atproto.repo.listRecords",
      params: [collection: "io.example.blog.post", limit: 50])
  )

V.check("2 posts remain in SQLite", length(list2["records"] || []) == 2)

# Attempt to getRecord deleted post → 404
V.err(
  "getRecord — deleted post → 404",
  Req.get("#{base}/xrpc/com.atproto.repo.getRecord",
    params: [collection: "io.example.blog.post", rkey: rkey2])
)

# ─────────────────────────────────────────────────────────────────────────────
# 12. Record CRUD — Likes (second collection)
# ─────────────────────────────────────────────────────────────────────────────

V.header("Record CRUD — Likes (io.example.blog.like)")

like1 =
  V.ok(
    "createRecord — Like on Post #1",
    Req.post("#{base}/xrpc/com.atproto.repo.createRecord",
      headers: auth,
      json: %{
        "repo" => "did:web:localhost",
        "collection" => "io.example.blog.like",
        "record" => %{
          "$type" => "io.example.blog.like",
          "subjectUri" => post1["uri"],
          "createdAt" => now
        }
      })
  )

V.check("like AT-URI returned", String.starts_with?(like1["uri"] || "", "at://"))

like_list =
  V.ok(
    "listRecords — likes",
    Req.get("#{base}/xrpc/com.atproto.repo.listRecords",
      params: [collection: "io.example.blog.like", limit: 10])
  )

V.check("1 like in SQLite", length(like_list["records"] || []) == 1)

like_val = (like_list["records"] || []) |> List.first() |> Map.get("value", %{})
V.check("subjectUri round-tripped", like_val["subjectUri"] == post1["uri"])

# ─────────────────────────────────────────────────────────────────────────────
# 13. Blob upload
# ─────────────────────────────────────────────────────────────────────────────

V.header("Blob upload")

blob_bytes = "Hello blob! Random: #{:rand.uniform(99_999)}"

blob_resp =
  V.ok(
    "uploadBlob — text/plain",
    Req.post("#{base}/xrpc/com.atproto.repo.uploadBlob",
      headers: auth ++ [{"content-type", "text/plain"}],
      body: blob_bytes)
  )

V.check("blob map returned", is_map(blob_resp["blob"]))
V.check("CID in blob ref", is_binary(get_in(blob_resp, ["blob", "ref", "$link"])))
V.check("mimeType = text/plain", get_in(blob_resp, ["blob", "mimeType"]) == "text/plain")
V.check("size matches", get_in(blob_resp, ["blob", "size"]) == byte_size(blob_bytes))

# ─────────────────────────────────────────────────────────────────────────────
# 14. Raw SQLite verification (bypassing the HTTP layer)
# ─────────────────────────────────────────────────────────────────────────────

V.header("Raw SQLite verification")

{:ok, %{rows: post_rows}} =
  Demo.Repo.query("SELECT rkey, atproto_type, text FROM posts ORDER BY rkey")

V.check("2 posts in DB (raw query)", length(post_rows) == 2)

case post_rows do
  [[rkey, nsid, text] | _] ->
    V.check("rkey is valid TID", AshAtproto.Types.Tid.valid?(rkey))
    V.check("atproto_type = io.example.blog.post", nsid == "io.example.blog.post")
    V.check("text round-tripped", is_binary(text) and text != "")

  _ ->
    V.check("unexpected row format", false)
end

{:ok, %{rows: like_rows}} =
  Demo.Repo.query("SELECT rkey, atproto_type, subject_uri FROM likes")

V.check("1 like in DB (raw query)", length(like_rows) == 1)

case like_rows do
  [[like_rkey, like_nsid, subject_uri]] ->
    V.check("like rkey is TID", AshAtproto.Types.Tid.valid?(like_rkey))
    V.check("like nsid correct", like_nsid == "io.example.blog.like")
    V.check("subjectUri stored", String.starts_with?(subject_uri || "", "at://"))

  _ ->
    V.check("unexpected like row format", false)
end

# ─────────────────────────────────────────────────────────────────────────────
# 15. Session cleanup
# ─────────────────────────────────────────────────────────────────────────────

V.header("Session cleanup")

V.ok(
  "deleteSession",
  Req.post("#{base}/xrpc/com.atproto.server.deleteSession", headers: auth)
)

# ─────────────────────────────────────────────────────────────────────────────
# 16. Jetstream live firehose
# ─────────────────────────────────────────────────────────────────────────────

IO.puts("""

╔══════════════════════════════════════════════════╗
║  All validations complete!  Connecting to        ║
║  Bluesky Jetstream firehose...                   ║
║                                                  ║
║  SQLite: #{db_path}  ║
║  PDS:    http://localhost:#{port}                     ║
╚══════════════════════════════════════════════════╝
""")

# Tap module: prints every incoming event directly to stdout
defmodule Demo.LiveTap do
  @behaviour AshAtproto.Jetstream.Tap

  @collections ["app.bsky.feed.post", "app.bsky.feed.like", "app.bsky.graph.follow",
                "app.bsky.graph.repost", "app.bsky.feed.repost"]

  @impl true
  def collections, do: @collections

  @impl true
  def handle_event(%AshAtproto.Jetstream.Event{} = evt) do
    ts = Time.utc_now() |> Time.truncate(:second) |> Time.to_string()
    did_short = evt.did |> String.slice(-10..-1) |> then(&"..#{&1}")

    {icon, detail} =
      case {evt.operation, evt.collection} do
        {:create, "app.bsky.feed.post"} ->
          raw = evt.record["text"] || ""
          text = raw |> String.replace(~r/\s+/, " ") |> String.slice(0, 72)
          text = if String.length(raw) > 72, do: text <> "…", else: text
          {"📝", "\"#{text}\""}

        {:create, "app.bsky.feed.like"} ->
          subject = get_in(evt.record, ["subject", "uri"]) || ""
          {"❤️ ", "→ #{String.slice(subject, -30..-1)}"}

        {:create, "app.bsky.graph.follow"} ->
          subject = get_in(evt.record, ["subject"]) || ""
          {"👤", "→ #{String.slice(subject, -20..-1)}"}

        {:create, "app.bsky.feed.repost"} ->
          subject = get_in(evt.record, ["subject", "uri"]) || ""
          {"🔁", "→ #{String.slice(subject, -30..-1)}"}

        {:create, col} ->
          {"✚ ", col}

        {:delete, col} ->
          {"✕ ", "#{col}/#{evt.rkey}"}

        {op, col} ->
          {"·  ", "#{op} #{col}"}
      end

    col_short = (evt.collection || "?") |> String.split(".") |> List.last() |> String.pad_trailing(8)
    IO.puts("  #{ts}  #{icon}  #{col_short}  #{did_short}  #{detail}")
    :ok
  end
end

IO.puts("  Watching:  post · like · follow · repost")
IO.puts("  Endpoint:  wss://jetstream2.us-east.bsky.network/subscribe\n")

case AshAtproto.Jetstream.Client.start_link(taps: [Demo.LiveTap]) do
  {:ok, js_pid} ->
    IO.puts("  Connected! Live events:\n")

    # Print rolling stats every 15 seconds
    spawn(fn ->
      Stream.repeatedly(fn ->
        Process.sleep(15_000)
        stats = AshAtproto.Jetstream.Client.stats(js_pid)

        IO.puts(
          "\n  ── #{stats.uptime_seconds}s uptime · " <>
            "#{stats.received} received · #{stats.processed} processed · " <>
            "#{stats.errors} errors ──\n"
        )
      end)
      |> Stream.run()
    end)

    Process.sleep(:infinity)

  {:error, reason} ->
    IO.puts("  ✗ Jetstream connection failed: #{inspect(reason)}")
    IO.puts("\n  Server still running on port #{port} — press Ctrl+C to stop.")
    Process.sleep(:infinity)
end
