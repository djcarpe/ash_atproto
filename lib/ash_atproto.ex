defmodule AshAtproto do
  @moduledoc """
  Ash extensions for the AT Protocol (atproto) specification.

  ## Extensions

  - `AshAtproto.Resource` — add to any Ash resource representing an atproto record type
  - `AshAtproto.Domain` — add to an Ash domain exposing an atproto service

  ## Quick start

      defmodule MyApp.Post do
        use Ash.Resource,
          domain: MyApp.Social,
          extensions: [AshAtproto.Resource]

        atproto do
          nsid "app.bsky.feed.post"
          key_type :tid
          description "A Bluesky post"

          property :text do
            type :string
            required true
            max_length 3000
          end

          property :created_at do
            type :string
            format :datetime
            required true
            json_name "createdAt"
          end
        end
      end

      defmodule MyApp.Social do
        use Ash.Domain, extensions: [AshAtproto.Domain]

        resources do
          resource MyApp.Post
        end

        atproto do
          service_did "did:web:example.com"
          handle "example.com"
        end
      end

  ## Generated schema

      AshAtproto.Lexicon.generate(MyApp.Post)
      # => %{"lexicon" => 1, "id" => "app.bsky.feed.post", "defs" => %{"main" => ...}}

      AshAtproto.Lexicon.generate_json(MyApp.Post)
      # => JSON string of the lexicon schema

  ## Auto-added attributes

  The `AshAtproto.Resource` extension automatically adds the following attributes
  unless they are already defined on the resource:

  | Attribute       | Type                    | Notes                               |
  |-----------------|-------------------------|-------------------------------------|
  | `:rkey`         | `AshAtproto.Types.Tid`  | Primary key, auto-generated for TID |
  | `:atproto_type` | `AshAtproto.Types.Nsid` | Always the resource NSID            |
  | `:cid`          | `AshAtproto.Types.Cid`  | Content identifier, optional        |

  ## Auto-added actions

  The extension also adds these actions (unless `add_repo_actions?: false`):

  | Action          | Type      | Corresponds to                     |
  |-----------------|-----------|------------------------------------|
  | `:create_record`| `:create` | `com.atproto.repo.createRecord`    |
  | `:get_record`   | `:read`   | `com.atproto.repo.getRecord`       |
  | `:list_records` | `:read`   | `com.atproto.repo.listRecords`     |
  | `:put_record`   | `:update` | `com.atproto.repo.putRecord`       |
  | `:delete_record`| `:destroy`| `com.atproto.repo.deleteRecord`    |
  """
end
