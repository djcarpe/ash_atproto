defmodule AshAtproto.Resource do
  @moduledoc """
  Ash extension for AT Protocol record resources.

  Add this extension to any Ash resource that represents an atproto record type.
  The extension provides:

  - DSL for declaring the record's NSID, key type, and lexicon properties
  - Auto-generated `rkey`, `atproto_type`, and `cid` attributes
  - Auto-generated atproto repository CRUD actions
  - Lexicon JSON generation via `AshAtproto.Lexicon`

  ## DSL reference

      atproto do
        # required
        nsid "app.bsky.feed.post"

        # optional
        key_type :tid          # :tid | :literal | :any | :none (default: :tid)
        description "..."
        collection "app.bsky.feed.post"  # overrides the nsid as collection name
        add_repo_actions? true            # set false to skip auto actions

        property :text do
          type :string          # required
          required true
          max_length 3000
          description "Post text"
        end

        property :created_at do
          type :string
          format :datetime
          required true
          json_name "createdAt"
        end

        property :embed do
          type :union
          refs ["app.bsky.embed.images#main", "app.bsky.embed.external#main"]
          closed false
        end
      end

  ## Lexicon types

  | DSL type    | Ash type                 | atproto type  |
  |-------------|--------------------------|---------------|
  | `:string`   | `:string`                | `string`      |
  | `:integer`  | `:integer`               | `integer`     |
  | `:boolean`  | `:boolean`               | `boolean`     |
  | `:bytes`    | `:binary`                | `bytes`       |
  | `:cid_link` | `AshAtproto.Types.Cid`   | `cid-link`    |
  | `:blob`     | `AshAtproto.Types.BlobRef`| `blob`       |
  | `:array`    | `{:array, :map}`         | `array`       |
  | `:object`   | `:map`                   | `object`      |
  | `:ref`      | `:map`                   | `ref`         |
  | `:union`    | `:map`                   | `union`       |
  | `:unknown`  | `:map`                   | `unknown`     |
  """

  alias AshAtproto.Resource.Property

  @property_schema [
    name: [
      type: :atom,
      required: true,
      doc: "The property name (snake_case atom, e.g. `:created_at`)"
    ],
    type: [
      type:
        {:one_of,
         [
           :string,
           :integer,
           :boolean,
           :bytes,
           :cid_link,
           :blob,
           :array,
           :object,
           :ref,
           :union,
           :unknown,
           :null
         ]},
      required: true,
      doc: "The lexicon type of this property"
    ],
    description: [
      type: :string,
      doc: "Human-readable description"
    ],
    json_name: [
      type: :string,
      doc: "Override the JSON key name (defaults to camelCase of `:name`)"
    ],
    required: [
      type: :boolean,
      default: false,
      doc: "Whether this property is required in the lexicon schema"
    ],
    min_length: [
      type: :non_neg_integer,
      doc: "Minimum string or bytes length"
    ],
    max_length: [
      type: :non_neg_integer,
      doc: "Maximum string or bytes length"
    ],
    min_graphemes: [
      type: :non_neg_integer,
      doc: "Minimum grapheme count (string type only)"
    ],
    max_graphemes: [
      type: :non_neg_integer,
      doc: "Maximum grapheme count (string type only)"
    ],
    format: [
      type:
        {:one_of,
         [
           :datetime,
           :uri,
           :at_uri,
           :did,
           :handle,
           :at_identifier,
           :nsid,
           :cid,
           :language,
           :tid,
           :record_key
         ]},
      doc: "String format constraint (see AT Protocol lexicon spec)"
    ],
    enum: [
      type: {:list, :string},
      doc: "Exhaustive list of allowed string values"
    ],
    const: [
      type: :string,
      doc: "A single constant string value"
    ],
    known_values: [
      type: {:list, :string},
      doc: "Non-exhaustive list of suggested string values"
    ],
    minimum: [
      type: :integer,
      doc: "Minimum integer value (inclusive)"
    ],
    maximum: [
      type: :integer,
      doc: "Maximum integer value (inclusive)"
    ],
    items: [
      type: :any,
      doc: "Item type for array properties — atom type name or `{type, ref}` tuple"
    ],
    min_items: [
      type: :non_neg_integer,
      doc: "Minimum array length"
    ],
    max_items: [
      type: :non_neg_integer,
      doc: "Maximum array length"
    ],
    ref: [
      type: :string,
      doc: "Reference to another lexicon type — full NSID or local `#defName`"
    ],
    refs: [
      type: {:list, :string},
      doc: "Union type references — list of NSIDs or `#defName`"
    ],
    closed: [
      type: :boolean,
      doc: "When true, the union type rejects any refs not in `refs`"
    ],
    accept: [
      type: {:list, :string},
      doc: "Accepted MIME types for blob properties (e.g. `[\"image/png\"]`)"
    ],
    max_size: [
      type: :non_neg_integer,
      doc: "Maximum blob size in bytes"
    ],
    nullable: [
      type: :boolean,
      doc: "Whether this property may be null (distinct from `required`)"
    ]
  ]

  @property %Spark.Dsl.Entity{
    name: :property,
    args: [:name],
    target: Property,
    identifier: :name,
    schema: @property_schema,
    describe: "Declares a lexicon property that maps to an Ash attribute.",
    examples: [
      """
      property :text do
        type :string
        required true
        max_length 3000
      end
      """,
      """
      property :created_at do
        type :string
        format :datetime
        required true
        json_name "createdAt"
      end
      """
    ]
  }

  @atproto %Spark.Dsl.Section{
    name: :atproto,
    describe: "AT Protocol record configuration for this Ash resource.",
    schema: [
      nsid: [
        type: :string,
        required: true,
        doc: """
        The NSID (NameSpaced IDentifier) for this record type.
        Must have at least three dot-separated segments, e.g. `"app.bsky.feed.post"`.
        """
      ],
      key_type: [
        type: {:one_of, [:tid, :literal, :any, :none]},
        default: :tid,
        doc: """
        How the record key (rkey) is determined.

        - `:tid` — auto-generate a timestamp ID (default)
        - `:literal` — a fixed, single-value key defined by the lexicon
        - `:any` — any valid record-key string provided by the caller
        - `:none` — the collection uses no record key
        """
      ],
      description: [
        type: :string,
        doc: "Human-readable description of this record type, included in the generated lexicon."
      ],
      collection: [
        type: :string,
        doc: "Override the collection name used in AT URIs (defaults to the NSID)."
      ],
      add_repo_actions?: [
        type: :boolean,
        default: true,
        doc: """
        When true (default), the extension adds standard atproto repository actions:
        `:create_record`, `:get_record`, `:list_records`, `:put_record`, `:delete_record`.
        Set to false to define all actions manually.
        """
      ]
    ],
    entities: [@property],
    examples: [
      """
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
      """
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@atproto],
    transformers: [
      AshAtproto.Resource.Transformers.ValidateNsid,
      AshAtproto.Resource.Transformers.AddAtprotoAttributes,
      AshAtproto.Resource.Transformers.AddRepoActions
    ],
    verifiers: [
      AshAtproto.Resource.Verifiers.VerifyAtprotoConfig
    ]
end
