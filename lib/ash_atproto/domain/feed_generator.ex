defmodule AshAtproto.Domain.FeedGenerator do
  @moduledoc """
  Represents a feed generator declaration on an atproto domain.

  Corresponds to an `app.bsky.feed.generator` record that a PDS serves.
  """

  defstruct [
    :id,
    :display_name,
    :description,
    :handler,
    :avatar_cid,
    :__spark_metadata__,
    :__identifier__
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          display_name: String.t() | nil,
          description: String.t() | nil,
          handler: module() | nil,
          avatar_cid: String.t() | nil
        }
end
