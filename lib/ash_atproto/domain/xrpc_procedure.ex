defmodule AshAtproto.Domain.XrpcProcedure do
  @moduledoc """
  Represents an XRPC procedure endpoint definition on an atproto domain.

  Corresponds to a lexicon `def` entry with `"type": "procedure"`.
  """

  defstruct [
    :id,
    :description,
    :parameters,
    :input,
    :output,
    :errors,
    :__spark_metadata__,
    :__identifier__
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          description: String.t() | nil,
          parameters: map() | nil,
          input: map() | nil,
          output: map() | nil,
          errors: [String.t()] | nil
        }
end
