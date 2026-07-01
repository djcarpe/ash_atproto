#!/usr/bin/env elixir
#
# AshAtproto demo script
#
# Run from the project root:
#
#   mix run demo.exs
#

defmodule Demo.Post do
  use Ash.Resource,
    domain: Demo.Social,
    data_layer: Ash.DataLayer.Simple,
    extensions: [AshAtproto.Resource]

  atproto do
    nsid "io.example.blog.post"
    key_type :tid
    description "A blog post in the Example social network"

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

    property :langs do
      type :array
      items :string
      max_items 3
    end

    property :embed do
      type :union
      refs ["io.example.blog.image#main", "io.example.blog.link#main"]
      closed false
    end

    property :like_count do
      type :integer
      minimum 0
      maximum 1_000_000
    end

    property :thumbnail do
      type :blob
      accept ["image/jpeg", "image/png", "image/webp"]
      max_size 1_000_000
    end
  end
end

defmodule Demo.Comment do
  use Ash.Resource,
    domain: Demo.Social,
    data_layer: Ash.DataLayer.Simple,
    extensions: [AshAtproto.Resource]

  atproto do
    nsid "io.example.blog.comment"
    key_type :tid
    description "A comment on a blog post"

    property :text do
      type :string
      required true
      max_length 2_000
    end

    property :parent do
      type :ref
      ref "com.atproto.repo.strongRef"
      required true
    end

    property :created_at do
      type :string
      format :datetime
      required true
      json_name "createdAt"
    end
  end
end

defmodule Demo.Social do
  use Ash.Domain,
    extensions: [AshAtproto.Domain],
    validate_config_inclusion?: false

  resources do
    resource Demo.Post
    resource Demo.Comment
  end

  atproto do
    service_did "did:web:blog.example.io"
    handle "blog.example.io"

    xrpc do
      query "io.example.blog.getTimeline" do
        description "Returns posts for the authenticated user's timeline"
      end

      query "io.example.blog.searchPosts" do
        description "Full-text search over posts in a repository"
      end

      procedure "io.example.blog.createPost" do
        description "Creates a new post and returns its AT URI"
      end

      procedure "io.example.blog.deletePost" do
        description "Deletes a post by rkey"
      end
    end
  end
end

# ---------------------------------------------------------------------------
# Helpers

separator = fn label ->
  IO.puts("\n" <> String.duplicate("─", 60))
  IO.puts("  #{label}")
  IO.puts(String.duplicate("─", 60))
end

# ---------------------------------------------------------------------------

separator.("1  RESOURCE INTROSPECTION")

alias AshAtproto.Resource.Info

IO.puts("Demo.Post")
IO.puts("  nsid:        #{Info.nsid(Demo.Post)}")
IO.puts("  key_type:    #{Info.key_type(Demo.Post)}")
IO.puts("  collection:  #{Info.collection(Demo.Post)}")
IO.puts("  description: #{Info.description(Demo.Post)}")
IO.puts("  atproto?     #{Info.atproto_resource?(Demo.Post)}")

IO.puts("\nProperties:")
for prop <- Info.properties(Demo.Post) do
  req = if prop.required, do: " ✱", else: "  "

  extras =
    [
      if(prop.max_length, do: "max_length=#{prop.max_length}"),
      if(prop.format, do: "format=#{prop.format}"),
      if(prop.json_name, do: "json_name=#{inspect(prop.json_name)}"),
      if(prop.refs, do: "refs=#{inspect(prop.refs)}"),
      if(prop.ref, do: "ref=#{inspect(prop.ref)}"),
      if(prop.accept, do: "accept=#{inspect(prop.accept)}")
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("  ")

  IO.puts("#{req} :#{prop.name} :: #{prop.type}  #{extras}")
end

# ---------------------------------------------------------------------------

separator.("2  AUTO-ADDED ATTRIBUTES")

IO.puts("Attributes on Demo.Post (including extension-added ones):\n")
for attr <- Ash.Resource.Info.attributes(Demo.Post) do
  pk = if attr.primary_key?, do: " 🗝", else: "   "
  ro = if attr.writable?, do: "  ", else: " R"
  nullable = if attr.allow_nil?, do: "?", else: " "
  default_s = if attr.default, do: "  default=#{inspect(attr.default)}", else: ""
  IO.puts("#{pk}#{ro} :#{attr.name}#{nullable}  #{inspect(attr.type)}#{default_s}")
end

IO.puts("\nKey:")
IO.puts("  🗝  = primary key,  R = read-only,  ? = nullable")

# ---------------------------------------------------------------------------

separator.("3  AUTO-ADDED ACTIONS")

IO.puts("Actions on Demo.Post:\n")
for action <- Ash.Resource.Info.actions(Demo.Post) do
  primary = if action.primary?, do: " ★", else: "  "
  IO.puts("#{primary} :#{action.name}  (#{action.type})")
  if action.description, do: IO.puts("     #{action.description}")
end

IO.puts("\nNote: ★ = primary action for its type")

# ---------------------------------------------------------------------------

separator.("4  DOMAIN INTROSPECTION")

alias AshAtproto.Domain.Info, as: DInfo

IO.puts("Demo.Social")
IO.puts("  service_did:    #{DInfo.service_did(Demo.Social)}")
IO.puts("  handle:         #{DInfo.handle(Demo.Social)}")
IO.puts("  plc_directory:  #{DInfo.plc_directory(Demo.Social)}")

IO.puts("\nXRPC queries:")
for q <- DInfo.xrpc_queries(Demo.Social) do
  IO.puts("  GET  #{q.id}")
  IO.puts("       #{q.description}")
end

IO.puts("\nXRPC procedures:")
for p <- DInfo.xrpc_procedures(Demo.Social) do
  IO.puts("  POST #{p.id}")
  IO.puts("       #{p.description}")
end

# ---------------------------------------------------------------------------

separator.("5  LEXICON GENERATION — Demo.Post")

lexicon = AshAtproto.Lexicon.generate(Demo.Post)
IO.puts("Lexicon map keys:   #{inspect(Map.keys(lexicon))}")
IO.puts("lexicon version:    #{lexicon["lexicon"]}")
IO.puts("id:                 #{lexicon["id"]}")
main = lexicon["defs"]["main"]
IO.puts("main.type:          #{main["type"]}")
IO.puts("main.key:           #{main["key"]}")
IO.puts("main.description:   #{main["description"]}")
IO.puts("required fields:    #{inspect(main["record"]["required"])}")
IO.puts("\nProperty schemas:")
for {key, schema} <- main["record"]["properties"] do
  extras =
    schema
    |> Map.drop(["type"])
    |> Enum.map_join("  ", fn {k, v} -> "#{k}=#{inspect(v)}" end)

  IO.puts("  #{String.pad_trailing(key, 12)} :: #{schema["type"]}  #{extras}")
end

# ---------------------------------------------------------------------------

separator.("6  LEXICON JSON — Demo.Comment")

IO.puts(AshAtproto.Lexicon.generate_json(Demo.Comment))

# ---------------------------------------------------------------------------

separator.("7  ALL LEXICONS IN DEMO.SOCIAL")

all = AshAtproto.Lexicon.generate_all(Demo.Social)
IO.puts("#{length(all)} lexicons generated:\n")
for lex <- all do
  IO.puts("  #{lex["id"]}")
end

# ---------------------------------------------------------------------------

separator.("8  TYPE: NSID")

alias AshAtproto.Types.Nsid

pairs = [
  {"app.bsky.feed.post", true},
  {"com.atproto.repo.createRecord", true},
  {"io.example.blog.post", true},
  {"app.post", false},
  {"", false},
  {String.duplicate("a.b.c", 80), false}
]

IO.puts("  #{String.pad_trailing("NSID", 40)} valid?")
IO.puts("  #{String.duplicate("-", 50)}")
for {nsid, expected} <- pairs do
  result = Nsid.valid?(nsid)
  mark = if result == expected, do: "✓", else: "✗"
  display = String.slice(nsid, 0, 40) |> String.pad_trailing(40)
  IO.puts("  #{display} #{result}  #{mark}")
end

# ---------------------------------------------------------------------------

separator.("9  TYPE: DID")

alias AshAtproto.Types.Did

examples = [
  {"did:plc:ewvi7nxzyoun6zhhandbv25d", []},
  {"did:web:bsky.social", []},
  {"did:web:example.com", [allowed_methods: ["web"]]},
  {"did:plc:abc123", [allowed_methods: ["web"]]},
  {"not-a-did", []}
]

IO.puts("  DID                                      constraints               status")
IO.puts("  #{String.duplicate("-", 70)}")
for {did, constraints} <- examples do
  {status, result} = Did.cast_input(did, constraints)
  c_str = if constraints == [], do: "none", else: inspect(constraints)
  msg = case {status, result} do
    {:ok, _} -> "ok"
    {:error, kw} -> "err: #{String.slice(kw[:message] || "", 0, 25)}"
  end
  IO.puts("  #{String.pad_trailing(did, 42)} #{String.pad_trailing(c_str, 26)} #{msg}")
end

IO.puts("\nMethod extraction:")
for did <- ["did:plc:abc", "did:web:example.com", "not-a-did"] do
  IO.puts("  #{did}  →  #{inspect(Did.method(did))}")
end

# ---------------------------------------------------------------------------

separator.("10  TYPE: AT URI")

alias AshAtproto.Types.AtUri

uris = [
  "at://did:plc:ewvi7nxzyoun6zhhandbv25d/io.example.blog.post/3kv5cqjkfkk26",
  "at://blog.example.io/io.example.blog.post/abc",
  "at://did:plc:ewvi7nxzyoun6zhhandbv25d/io.example.blog.post",
  "at://did:plc:ewvi7nxzyoun6zhhandbv25d",
  "https://not-an-at-uri.example.com"
]

for uri <- uris do
  case AtUri.cast_input(uri, []) do
    {:ok, _} ->
      {:ok, %{authority: auth, collection: coll, rkey: rkey}} = AtUri.parse(uri)
      IO.puts("  ✓  #{String.slice(uri, 0, 55)}")
      IO.puts("     authority=#{auth}  collection=#{inspect(coll)}  rkey=#{inspect(rkey)}")
    {:error, _} ->
      IO.puts("  ✗  #{uri}")
  end
end

IO.puts("\nBuilding AT URIs:")
IO.puts("  " <> AtUri.build("did:plc:abc", "io.example.blog.post", "tid123"))
IO.puts("  " <> AtUri.build("did:plc:abc", "io.example.blog.post"))
IO.puts("  " <> AtUri.build("did:plc:abc"))

# ---------------------------------------------------------------------------

separator.("11  TYPE: TID (TIMESTAMP ID)")

alias AshAtproto.Types.Tid

IO.puts("Generating 5 TIDs:\n")
tids = for _ <- 1..5 do
  tid = Tid.generate()
  {:ok, {ts_us, clock_id}} = Tid.decode(tid)
  {tid, ts_us, clock_id}
end

IO.puts("  TID             timestamp_us         clock_id")
IO.puts("  #{String.duplicate("-", 50)}")
for {tid, ts_us, clock_id} <- tids do
  IO.puts("  #{tid}  #{ts_us}  #{clock_id}")
end

IO.puts("\nLexicographic order = chronological order?")
gen_order = Enum.map(tids, &elem(&1, 0))
lex_order = Enum.sort(gen_order)
IO.puts("  #{inspect(gen_order == lex_order)}")

IO.puts("\nValidation:")
[
  {Tid.generate(), "freshly generated"},
  {"short", "too short (5 chars)"},
  {"AAAAAAAAAAAAA", "wrong charset (uppercase)"},
  {"aaaaaaaaaaaaa", "wrong charset (all 'a', but 'a' IS in alphabet)"}
]
|> Enum.each(fn {tid, label} ->
  IO.puts("  #{Tid.valid?(tid)}  \"#{tid}\"  (#{label})")
end)

IO.puts("\nDecode a TID to its timestamp + clock_id:")
{tid, ts_us, clock_id} = hd(tids)
dt = DateTime.from_unix!(div(ts_us, 1_000), :millisecond)
IO.puts("  tid:          #{tid}")
IO.puts("  timestamp_us: #{ts_us}  →  #{DateTime.to_string(dt)}")
IO.puts("  clock_id:     #{clock_id}  (0–1023)")

# ---------------------------------------------------------------------------

separator.("12  TYPE: BLOBREF")

alias AshAtproto.Types.BlobRef

cid_str = "bafyreig2eqe3rdwgr5eiuqw4v25xyv27g2rdx5sljkl55tmjzqvjhtbki"

IO.puts("Casting from Elixir map:")
blob = %{cid: cid_str, mime_type: "image/jpeg", size: 204_800}
{:ok, cast} = BlobRef.cast_input(blob, accept: ["image/jpeg", "image/png"], max_size: 1_000_000)
IO.inspect(cast, label: "  result")

IO.puts("\nCasting from JSON wire format (XRPC response payload):")
json_blob = %{
  "$type" => "blob",
  "ref" => %{"$link" => cid_str},
  "mimeType" => "image/webp",
  "size" => 51_200
}
{:ok, from_json} = BlobRef.cast_input(json_blob, [])
IO.inspect(from_json, label: "  result")

IO.puts("\ndump_to_native (Elixir → JSON wire format):")
{:ok, native} = BlobRef.dump_to_native(from_json, [])
IO.inspect(native, label: "  result")

IO.puts("\nConstraint violations:")
{:error, kw} = BlobRef.cast_input(blob, accept: ["image/png"])
IO.puts("  wrong MIME:  #{kw[:message]}")
{:error, kw} = BlobRef.cast_input(blob, max_size: 1_024)
IO.puts("  too large:   #{kw[:message]}")

# ---------------------------------------------------------------------------

separator.("13  FULL CREATE-RECORD SIMULATION")

IO.puts("Simulating what happens when a client calls createRecord on Demo.Post\n")

# Step 1 — TID rkey generated by AshAtproto.Changes.GenerateTid
rkey = Tid.generate()
IO.puts("Step 1  rkey auto-generated by GenerateTid change:")
IO.puts("        #{rkey}")

# Step 2 — $type is always the NSID (set by attribute default)
type_value = Info.nsid(Demo.Post)
IO.puts("\nStep 2  atproto_type set by attribute default:")
IO.puts("        #{type_value}")

# Step 3 — AT URI constructed from repo DID + collection + rkey
repo_did = "did:plc:ewvi7nxzyoun6zhhandbv25d"
collection = Info.collection(Demo.Post)
at_uri = AtUri.build(repo_did, collection, rkey)
IO.puts("\nStep 3  AT URI:")
IO.puts("        #{at_uri}")

# Step 4 — Lexicon validates the JSON payload before writing
post_json = %{
  "$type" => type_value,
  "title" => "Hello AT Protocol from Ash",
  "body" => "This post was written using ash_atproto.",
  "createdAt" => DateTime.utc_now() |> DateTime.to_iso8601()
}
IO.puts("\nStep 4  Record JSON payload:")
IO.puts(Jason.encode!(post_json, pretty: true))

lexicon = AshAtproto.Lexicon.generate(Demo.Post)
required_keys = get_in(lexicon, ["defs", "main", "record", "required"])
all_present? = Enum.all?(required_keys, &Map.has_key?(post_json, &1))
IO.puts("\nStep 5  Lexicon required fields: #{inspect(required_keys)}")
IO.puts("        All present in payload?  #{all_present?}")

# ---------------------------------------------------------------------------

separator.("DONE")
IO.puts("\nAll ash_atproto capabilities demonstrated successfully.\n")
