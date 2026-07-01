defmodule AshAtproto.Test.Post do
  @moduledoc false

  use Ash.Resource,
    domain: AshAtproto.Test.Social,
    data_layer: Ash.DataLayer.Simple,
    extensions: [AshAtproto.Resource]

  atproto do
    nsid "app.bsky.feed.post"
    key_type :tid
    description "A Bluesky post"

    property :text do
      type :string
      required true
      max_length 3000
      description "The text content of the post"
    end

    property :created_at do
      type :string
      format :datetime
      required true
      json_name "createdAt"
    end

    property :like_count do
      type :integer
      minimum 0
      maximum 100_000_000
    end

    property :langs do
      type :array
      items :string
      max_items 3
    end

    property :embed do
      type :union
      refs ["app.bsky.embed.images#main", "app.bsky.embed.external#main"]
      closed false
    end
  end
end

defmodule AshAtproto.Test.Like do
  @moduledoc false

  use Ash.Resource,
    domain: AshAtproto.Test.Social,
    data_layer: Ash.DataLayer.Simple,
    extensions: [AshAtproto.Resource]

  atproto do
    nsid "app.bsky.feed.like"
    key_type :tid
    description "A Bluesky like"

    property :subject do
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

defmodule AshAtproto.Test.Social do
  @moduledoc false

  use Ash.Domain,
    extensions: [AshAtproto.Domain],
    validate_config_inclusion?: false

  resources do
    resource AshAtproto.Test.Post
    resource AshAtproto.Test.Like
  end

  atproto do
    service_did "did:web:example.com"
    handle "example.com"

    xrpc do
      query "app.bsky.feed.getTimeline" do
        description "Returns the authenticated user's home timeline"
      end

      procedure "app.bsky.graph.follow" do
        description "Creates a follow relationship"
      end
    end
  end
end
