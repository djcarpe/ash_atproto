defmodule AshAtproto.LexiconTest do
  use ExUnit.Case, async: true

  alias AshAtproto.Lexicon
  alias AshAtproto.Test.{Post, Like, Social}

  describe "generate/1 — top-level structure" do
    setup do
      %{lexicon: Lexicon.generate(Post)}
    end

    test "lexicon version is 1", %{lexicon: lex} do
      assert lex["lexicon"] == 1
    end

    test "id matches the resource NSID", %{lexicon: lex} do
      assert lex["id"] == "app.bsky.feed.post"
    end

    test "defs contains a main entry", %{lexicon: lex} do
      assert is_map(lex["defs"]["main"])
    end

    test "main type is record", %{lexicon: lex} do
      assert lex["defs"]["main"]["type"] == "record"
    end

    test "main key is tid", %{lexicon: lex} do
      assert lex["defs"]["main"]["key"] == "tid"
    end

    test "description is included", %{lexicon: lex} do
      assert lex["defs"]["main"]["description"] == "A Bluesky post"
    end

    test "record is an object", %{lexicon: lex} do
      assert lex["defs"]["main"]["record"]["type"] == "object"
    end
  end

  describe "generate/1 — property schemas" do
    setup do
      props = get_in(Lexicon.generate(Post), ["defs", "main", "record", "properties"])
      %{props: props}
    end

    test "string property has correct type", %{props: props} do
      assert props["text"]["type"] == "string"
    end

    test "string property max_length is included", %{props: props} do
      assert props["text"]["maxLength"] == 3000
    end

    test "json_name override is applied (createdAt not created_at)", %{props: props} do
      assert Map.has_key?(props, "createdAt"), "expected createdAt key"
      refute Map.has_key?(props, "created_at"), "unexpected created_at key"
    end

    test "format is included as a string", %{props: props} do
      assert props["createdAt"]["format"] == "datetime"
    end

    test "integer property has correct type", %{props: props} do
      assert props["likeCount"]["type"] == "integer"
    end

    test "integer property minimum is included", %{props: props} do
      assert props["likeCount"]["minimum"] == 0
    end

    test "integer property maximum is included", %{props: props} do
      assert props["likeCount"]["maximum"] == 100_000_000
    end

    test "array property has correct type", %{props: props} do
      assert props["langs"]["type"] == "array"
    end

    test "array property maxLength is included", %{props: props} do
      assert props["langs"]["maxLength"] == 3
    end

    test "union property has refs", %{props: props} do
      assert props["embed"]["type"] == "union"
      assert "app.bsky.embed.images#main" in props["embed"]["refs"]
      assert "app.bsky.embed.external#main" in props["embed"]["refs"]
    end
  end

  describe "generate/1 — required fields" do
    test "required array contains only required property keys" do
      required = get_in(Lexicon.generate(Post), ["defs", "main", "record", "required"])
      assert "text" in required
      assert "createdAt" in required
      refute "likeCount" in required
    end
  end

  describe "generate/1 — ref type" do
    test "ref property schema" do
      props = get_in(Lexicon.generate(Like), ["defs", "main", "record", "properties"])
      assert props["subject"]["type"] == "ref"
      assert props["subject"]["ref"] == "com.atproto.repo.strongRef"
    end
  end

  describe "generate/1 — camelCase conversion" do
    test "snake_case property names are converted to camelCase" do
      props = get_in(Lexicon.generate(Post), ["defs", "main", "record", "properties"])
      assert Map.has_key?(props, "likeCount"), "expected likeCount"
      refute Map.has_key?(props, "like_count"), "unexpected like_count"
    end
  end

  describe "generate_json/1" do
    test "produces valid JSON" do
      json = Lexicon.generate_json(Post)
      assert {:ok, parsed} = Jason.decode(json)
      assert parsed["lexicon"] == 1
    end
  end

  describe "generate_all/1" do
    test "returns a lexicon for each resource in the domain" do
      lexicons = Lexicon.generate_all(Social)
      nsids = Enum.map(lexicons, & &1["id"])
      assert "app.bsky.feed.post" in nsids
      assert "app.bsky.feed.like" in nsids
    end
  end
end
