defmodule AshAtproto.Domain.XrpcQuery do
  @moduledoc """
  Represents an XRPC query endpoint definition on an atproto domain.

  Corresponds to a lexicon `def` entry with `"type": "query"`.
  """

  defstruct [
    :id,
    :description,
    :parameters,
    :output,
    :errors,
    :__spark_metadata__,
    :__identifier__
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          description: String.t() | nil,
          parameters: map() | nil,
          output: map() | nil,
          errors: [String.t()] | nil
        }
end
