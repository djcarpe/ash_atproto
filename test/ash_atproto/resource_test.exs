defmodule AshAtproto.ResourceTest do
  use ExUnit.Case, async: true

  alias AshAtproto.Resource.Info
  alias AshAtproto.Test.Post

  describe "DSL configuration" do
    test "nsid/1 returns the configured NSID" do
      assert Info.nsid(Post) == "app.bsky.feed.post"
    end

    test "key_type/1 returns :tid" do
      assert Info.key_type(Post) == :tid
    end

    test "description/1 returns the configured description" do
      assert Info.description(Post) == "A Bluesky post"
    end

    test "collection/1 falls back to nsid" do
      assert Info.collection(Post) == "app.bsky.feed.post"
    end

    test "atproto_resource?/1 returns true for atproto resources" do
      assert Info.atproto_resource?(Post)
    end

    test "properties/1 returns all declared properties" do
      props = Info.properties(Post)
      names = Enum.map(props, & &1.name)
      assert :text in names
      assert :created_at in names
      assert :like_count in names
      assert :langs in names
      assert :embed in names
    end

    test "property required flag" do
      props = Info.properties(Post)
      text_prop = Enum.find(props, &(&1.name == :text))
      assert text_prop.required == true
    end

    test "property max_length constraint" do
      props = Info.properties(Post)
      text_prop = Enum.find(props, &(&1.name == :text))
      assert text_prop.max_length == 3000
    end

    test "property format" do
      props = Info.properties(Post)
      created_at = Enum.find(props, &(&1.name == :created_at))
      assert created_at.format == :datetime
    end

    test "property json_name override" do
      props = Info.properties(Post)
      created_at = Enum.find(props, &(&1.name == :created_at))
      assert created_at.json_name == "createdAt"
    end
  end

  describe "auto-added attributes" do
    test "rkey attribute is added" do
      attrs = Post |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
      assert :rkey in attrs
    end

    test "atproto_type attribute is added" do
      attrs = Post |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
      assert :atproto_type in attrs
    end

    test "cid attribute is added" do
      attrs = Post |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
      assert :cid in attrs
    end

    test "rkey is the primary key" do
      rkey_attr = Ash.Resource.Info.attribute(Post, :rkey)
      assert rkey_attr.primary_key? == true
    end

    test "atproto_type defaults to the NSID" do
      attr = Ash.Resource.Info.attribute(Post, :atproto_type)
      assert attr.default == "app.bsky.feed.post"
    end

    test "atproto_type is not writable" do
      attr = Ash.Resource.Info.attribute(Post, :atproto_type)
      assert attr.writable? == false
    end

    test "property attributes are added for each declared property" do
      attrs = Post |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
      assert :text in attrs
      assert :created_at in attrs
      assert :like_count in attrs
    end

    test "required property attributes have allow_nil?: false" do
      text_attr = Ash.Resource.Info.attribute(Post, :text)
      assert text_attr.allow_nil? == false
    end

    test "optional property attributes have allow_nil?: true" do
      like_count_attr = Ash.Resource.Info.attribute(Post, :like_count)
      assert like_count_attr.allow_nil? == true
    end
  end

  describe "auto-added actions" do
    test "create_record action is added" do
      action_names = Post |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
      assert :create_record in action_names
    end

    test "get_record action is added" do
      action_names = Post |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
      assert :get_record in action_names
    end

    test "list_records action is added" do
      action_names = Post |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
      assert :list_records in action_names
    end

    test "put_record action is added" do
      action_names = Post |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
      assert :put_record in action_names
    end

    test "delete_record action is added" do
      action_names = Post |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
      assert :delete_record in action_names
    end

    test "create_record is a :create action" do
      action = Ash.Resource.Info.action(Post, :create_record)
      assert action.type == :create
    end

    test "get_record is a :read action" do
      action = Ash.Resource.Info.action(Post, :get_record)
      assert action.type == :read
    end

    test "delete_record is a :destroy action" do
      action = Ash.Resource.Info.action(Post, :delete_record)
      assert action.type == :destroy
    end
  end

  describe "NSID validation" do
    test "rejects NSIDs with fewer than 3 segments" do
      assert_raise Spark.Error.DslError, ~r/Invalid NSID/, fn ->
        defmodule BadResource do
          use Ash.Resource,
            domain: nil,
            data_layer: Ash.DataLayer.Simple,
            extensions: [AshAtproto.Resource]

          atproto do
            nsid "app.post"
          end
        end
      end
    end
  end
end
