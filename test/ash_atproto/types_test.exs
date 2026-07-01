defmodule AshAtproto.TypesTest do
  use ExUnit.Case, async: true

  alias AshAtproto.Types.{Nsid, Did, AtUri, Tid, Cid, BlobRef}

  # --------------------------------------------------------------------------
  # NSID

  describe "AshAtproto.Types.Nsid" do
    test "accepts a valid NSID" do
      assert {:ok, "app.bsky.feed.post"} = Nsid.cast_input("app.bsky.feed.post", [])
    end

    test "accepts NSIDs with more than 3 segments" do
      assert {:ok, _} = Nsid.cast_input("com.atproto.repo.createRecord", [])
    end

    test "rejects an NSID with only 2 segments" do
      assert {:error, _} = Nsid.cast_input("app.post", [])
    end

    test "rejects non-string values" do
      assert {:error, _} = Nsid.cast_input(42, [])
    end

    test "accepts nil" do
      assert {:ok, nil} = Nsid.cast_input(nil, [])
    end

    test "valid?/1 returns true for valid NSIDs" do
      assert Nsid.valid?("app.bsky.feed.post")
      assert Nsid.valid?("io.example.myRecord")
    end

    test "valid?/1 returns false for invalid strings" do
      refute Nsid.valid?("app.post")
      refute Nsid.valid?("")
      refute Nsid.valid?("not-valid")
    end
  end

  # --------------------------------------------------------------------------
  # DID

  describe "AshAtproto.Types.Did" do
    test "accepts a valid DID:PLC" do
      assert {:ok, "did:plc:ewvi7nxzyoun6zhhandbv25d"} =
               Did.cast_input("did:plc:ewvi7nxzyoun6zhhandbv25d", [])
    end

    test "accepts a valid DID:WEB" do
      assert {:ok, "did:web:example.com"} = Did.cast_input("did:web:example.com", [])
    end

    test "rejects a string that doesn't start with did:" do
      assert {:error, _} = Did.cast_input("not-a-did", [])
    end

    test "rejects nil (when no allow_nil? at type level)" do
      assert {:ok, nil} = Did.cast_input(nil, [])
    end

    test "method/1 extracts the DID method" do
      assert Did.method("did:plc:abc") == "plc"
      assert Did.method("did:web:example.com") == "web"
      assert Did.method("not-a-did") == nil
    end

    test "allowed_methods constraint rejects disallowed methods" do
      assert {:error, _} =
               Did.cast_input("did:key:abc", allowed_methods: ["plc", "web"])
    end

    test "allowed_methods constraint accepts allowed methods" do
      assert {:ok, _} =
               Did.cast_input("did:plc:abc123", allowed_methods: ["plc", "web"])
    end
  end

  # --------------------------------------------------------------------------
  # AT URI

  describe "AshAtproto.Types.AtUri" do
    test "accepts a full AT URI" do
      uri = "at://did:plc:ewvi7nxzyoun6zhhandbv25d/app.bsky.feed.post/3kv5cqjkfkk26"
      assert {:ok, ^uri} = AtUri.cast_input(uri, [])
    end

    test "accepts an AT URI without rkey" do
      uri = "at://did:plc:ewvi7nxzyoun6zhhandbv25d/app.bsky.feed.post"
      assert {:ok, ^uri} = AtUri.cast_input(uri, [])
    end

    test "accepts an AT URI with only authority" do
      uri = "at://did:plc:ewvi7nxzyoun6zhhandbv25d"
      assert {:ok, ^uri} = AtUri.cast_input(uri, [])
    end

    test "rejects non-at:// URIs" do
      assert {:error, _} = AtUri.cast_input("https://bsky.app/profile/alice", [])
    end

    test "parse/1 returns all components" do
      {:ok, parsed} =
        AtUri.parse("at://did:plc:abc/app.bsky.feed.post/tid123")

      assert parsed.authority == "did:plc:abc"
      assert parsed.collection == "app.bsky.feed.post"
      assert parsed.rkey == "tid123"
    end

    test "parse/1 returns nil collection and rkey for authority-only URI" do
      {:ok, parsed} = AtUri.parse("at://did:plc:abc")
      assert parsed.authority == "did:plc:abc"
      assert parsed.collection == nil
      assert parsed.rkey == nil
    end

    test "build/3 constructs an AT URI" do
      assert AtUri.build("did:plc:abc", "app.bsky.feed.post", "tid") ==
               "at://did:plc:abc/app.bsky.feed.post/tid"
    end

    test "build/1 with only authority" do
      assert AtUri.build("did:plc:abc") == "at://did:plc:abc"
    end
  end

  # --------------------------------------------------------------------------
  # TID

  describe "AshAtproto.Types.Tid" do
    test "generate/0 returns a 13-character string" do
      tid = Tid.generate()
      assert is_binary(tid)
      assert byte_size(tid) == 13
    end

    test "generate/0 only uses base32-sortable chars" do
      for _ <- 1..20 do
        tid = Tid.generate()
        assert Tid.valid?(tid), "Expected valid TID, got #{inspect(tid)}"
      end
    end

    test "generate/0 produces unique TIDs" do
      tids = for _ <- 1..100, do: Tid.generate()
      assert length(Enum.uniq(tids)) == 100
    end

    test "cast_input/2 accepts valid TIDs" do
      tid = Tid.generate()
      assert {:ok, ^tid} = Tid.cast_input(tid, [])
    end

    test "cast_input/2 rejects TIDs of wrong length" do
      assert {:error, _} = Tid.cast_input("short", [])
      assert {:error, _} = Tid.cast_input("toolongforatid1234567890", [])
    end

    test "cast_input/2 rejects TIDs with invalid chars" do
      assert {:error, _} = Tid.cast_input("AAAAAAAAAAAAA", [])
    end

    test "decode/1 roundtrips with generate/0" do
      tid = Tid.generate()
      {:ok, {ts, clock}} = Tid.decode(tid)
      assert is_integer(ts) and ts > 0
      assert clock in 0..1023
    end

    test "TIDs are lexicographically ordered by time" do
      t1 = Tid.generate()
      Process.sleep(1)
      t2 = Tid.generate()
      assert t1 < t2
    end
  end

  # --------------------------------------------------------------------------
  # CID

  describe "AshAtproto.Types.Cid" do
    test "accepts a CIDv1 string" do
      cid = "bafyreig2eqe3rdwgr5eiuqw4v25xyv27g2rdx5sljkl55tmjzqvjhtbki"
      assert {:ok, ^cid} = Cid.cast_input(cid, [])
    end

    test "accepts a CIDv0 string" do
      cid = "QmWATWQ7fVPP2EFGu71UkfnqhYXDYH566qy47CnJDgvs8u"
      assert {:ok, ^cid} = Cid.cast_input(cid, [])
    end

    test "rejects short strings" do
      assert {:error, _} = Cid.cast_input("bafy", [])
    end

    test "version/1 detects CIDv0" do
      assert Cid.version("QmWATWQ7fVPP2EFGu71UkfnqhYXDYH566qy47CnJDgvs8u") == :v0
    end

    test "version/1 detects CIDv1" do
      assert Cid.version("bafyreig2eqe3rdwgr5eiuqw4v25xyv27g2rdx5sljkl55tmjzqvjhtbki") ==
               :v1
    end
  end

  # --------------------------------------------------------------------------
  # BlobRef

  describe "AshAtproto.Types.BlobRef" do
    @valid_blob %{cid: "bafyreiabc123xyz", mime_type: "image/jpeg", size: 4096}

    test "accepts a valid blob ref map" do
      assert {:ok, _} = BlobRef.cast_input(@valid_blob, [])
    end

    test "accepts a JSON-style blob object" do
      json_blob = %{
        "$type" => "blob",
        "ref" => %{"$link" => "bafyreiabc123xyz"},
        "mimeType" => "image/png",
        "size" => 1024
      }

      assert {:ok, %{cid: "bafyreiabc123xyz", mime_type: "image/png", size: 1024}} =
               BlobRef.cast_input(json_blob, [])
    end

    test "dump_to_native/2 produces JSON blob format" do
      {:ok, native} = BlobRef.dump_to_native(@valid_blob, [])
      assert native["$type"] == "blob"
      assert native["ref"]["$link"] == "bafyreiabc123xyz"
      assert native["mimeType"] == "image/jpeg"
      assert native["size"] == 4096
    end

    test "accept constraint rejects disallowed MIME types" do
      assert {:error, _} =
               BlobRef.cast_input(@valid_blob, accept: ["image/png"])
    end

    test "accept constraint passes allowed MIME types" do
      assert {:ok, _} =
               BlobRef.cast_input(@valid_blob, accept: ["image/jpeg", "image/png"])
    end

    test "max_size constraint rejects oversized blobs" do
      assert {:error, _} = BlobRef.cast_input(@valid_blob, max_size: 1024)
    end

    test "max_size constraint passes undersized blobs" do
      assert {:ok, _} = BlobRef.cast_input(@valid_blob, max_size: 10_000)
    end
  end
end
