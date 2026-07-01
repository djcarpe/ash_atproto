defmodule AshAtproto.Domain do
  @moduledoc """
  Ash extension for domains that expose an AT Protocol service.

  Add this extension to an `Ash.Domain` to configure service-level atproto metadata
  and declare XRPC query/procedure endpoints beyond the standard repo operations.

  ## Example

      defmodule MyApp.Social do
        use Ash.Domain, extensions: [AshAtproto.Domain]

        resources do
          resource MyApp.Post
          resource MyApp.Like
        end

        atproto do
          service_did "did:web:example.com"
          handle "example.com"

          xrpc do
            query "app.example.feed.getTimeline" do
              description "Returns the authenticated user's home timeline"
            end

            procedure "app.example.graph.follow" do
              description "Creates a follow relationship"
            end
          end
        end
      end

  ## Lexicon generation

      # Generate lexicons for all resources in the domain
      AshAtproto.Lexicon.generate_all(MyApp.Social)
      # => [%{"lexicon" => 1, ...}, ...]
  """

  alias AshAtproto.Domain.{XrpcQuery, XrpcProcedure, FeedGenerator}

  # ------------------------------------------------------------------
  # XRPC query entity

  @xrpc_query_schema [
    id: [
      type: :string,
      required: true,
      doc: "The NSID of this XRPC query, e.g. `\"app.bsky.feed.getTimeline\"`"
    ],
    description: [
      type: :string,
      doc: "Human-readable description of the query"
    ],
    parameters: [
      type: :map,
      doc: "Raw parameter schema map (see atproto lexicon spec)"
    ],
    output: [
      type: :map,
      doc: "Raw output schema map (see atproto lexicon spec)"
    ],
    errors: [
      type: {:list, :string},
      doc: "List of error NSIDs that this query may return"
    ]
  ]

  @xrpc_query %Spark.Dsl.Entity{
    name: :query,
    args: [:id],
    target: XrpcQuery,
    identifier: :id,
    schema: @xrpc_query_schema,
    describe: "Declares an XRPC query endpoint (read operation) for this service.",
    examples: [
      """
      query "app.bsky.feed.getTimeline" do
        description "Returns the authenticated user's home timeline"
      end
      """
    ]
  }

  # ------------------------------------------------------------------
  # XRPC procedure entity

  @xrpc_procedure_schema [
    id: [
      type: :string,
      required: true,
      doc: "The NSID of this XRPC procedure, e.g. `\"app.bsky.graph.follow\"`"
    ],
    description: [
      type: :string,
      doc: "Human-readable description of the procedure"
    ],
    parameters: [
      type: :map,
      doc: "Raw parameter schema map (see atproto lexicon spec)"
    ],
    input: [
      type: :map,
      doc: "Raw input body schema map (see atproto lexicon spec)"
    ],
    output: [
      type: :map,
      doc: "Raw output body schema map (see atproto lexicon spec)"
    ],
    errors: [
      type: {:list, :string},
      doc: "List of error NSIDs that this procedure may return"
    ]
  ]

  @xrpc_procedure %Spark.Dsl.Entity{
    name: :procedure,
    args: [:id],
    target: XrpcProcedure,
    identifier: :id,
    schema: @xrpc_procedure_schema,
    describe: "Declares an XRPC procedure endpoint (write operation) for this service.",
    examples: [
      """
      procedure "app.bsky.graph.follow" do
        description "Creates a follow relationship"
      end
      """
    ]
  }

  # ------------------------------------------------------------------
  # xrpc sub-section

  @xrpc_section %Spark.Dsl.Section{
    name: :xrpc,
    describe: "Declares XRPC endpoints beyond the standard atproto repo operations.",
    entities: [@xrpc_query, @xrpc_procedure]
  }

  # ------------------------------------------------------------------
  # Feed generator entity

  @feed_generator_schema [
    id: [
      type: :string,
      required: true,
      doc: "The AT URI of this feed generator, e.g. `\"at://did:web:feeds.example.com/app.bsky.feed.generator/timeline\"`"
    ],
    display_name: [
      type: :string,
      doc: "Human-readable display name shown in the Bluesky UI"
    ],
    description: [
      type: :string,
      doc: "Short description of what this feed shows"
    ],
    handler: [
      type: :atom,
      doc: "Module implementing `AshAtproto.Feed.Handler` behaviour"
    ],
    avatar_cid: [
      type: :string,
      doc: "CID of the feed's avatar blob (uploaded via uploadBlob)"
    ]
  ]

  @feed_generator %Spark.Dsl.Entity{
    name: :feed_generator,
    args: [:id],
    target: FeedGenerator,
    identifier: :id,
    schema: @feed_generator_schema,
    describe: "Declares a feed generator served by this domain.",
    examples: [
      """
      feed_generator "at://did:web:feeds.example.com/app.bsky.feed.generator/timeline" do
        display_name "My Timeline"
        description "Personalised posts from people you follow"
        handler MyApp.TimelineFeed
      end
      """
    ]
  }

  # ------------------------------------------------------------------
  # Main atproto domain section

  @atproto %Spark.Dsl.Section{
    name: :atproto,
    describe: "AT Protocol service configuration for this domain.",
    schema: [
      service_did: [
        type: :string,
        doc: """
        The DID of this service, e.g. `"did:web:bsky.social"`.
        Used in service declarations and as the `iss` in signed tokens.
        """
      ],
      handle: [
        type: :string,
        doc: """
        The atproto handle for this service, e.g. `"bsky.social"`.
        Must match the registered handle for `service_did`.
        """
      ],
      plc_directory: [
        type: :string,
        doc: "URL of the PLC directory to use (default: `https://plc.directory`).",
        default: "https://plc.directory"
      ],
      labeler?: [
        type: :boolean,
        default: false,
        doc: "Set to true to expose label subscription endpoints and the atproto-labeler well-known."
      ]
    ],
    entities: [@feed_generator],
    sections: [@xrpc_section],
    examples: [
      """
      atproto do
        service_did "did:web:example.com"
        handle "example.com"

        xrpc do
          query "app.example.feed.getTimeline" do
            description "Returns the home timeline"
          end
        end
      end
      """
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@atproto],
    transformers: [
      AshAtproto.Domain.Transformers.ValidateResources
    ],
    verifiers: [
      AshAtproto.Domain.Verifiers.VerifyLexiconResources
    ]
end
