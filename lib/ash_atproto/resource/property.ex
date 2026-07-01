defmodule AshAtproto.Resource.Property do
  @moduledoc """
  Represents a single property in an atproto lexicon record definition.

  Corresponds to a property entry in the `properties` map of an atproto
  lexicon `object` or `record` schema.
  """

  defstruct [
    :name,
    :type,
    :description,
    :json_name,
    :__spark_metadata__,
    :__identifier__,
    # String constraints
    :min_length,
    :max_length,
    :min_graphemes,
    :max_graphemes,
    :format,
    :enum,
    :const,
    :known_values,
    # Integer constraints
    :minimum,
    :maximum,
    # Array constraints
    :items,
    :min_items,
    :max_items,
    # Ref / union
    :ref,
    :refs,
    :closed,
    # Blob constraints
    :accept,
    :max_size,
    # Nullability
    :nullable,
    required: false
  ]

  @type lexicon_type ::
          :string
          | :integer
          | :boolean
          | :bytes
          | :cid_link
          | :blob
          | :array
          | :object
          | :ref
          | :union
          | :unknown
          | :null

  @type t :: %__MODULE__{
          name: atom(),
          type: lexicon_type(),
          required: boolean(),
          description: String.t() | nil,
          json_name: String.t() | nil,
          min_length: non_neg_integer() | nil,
          max_length: non_neg_integer() | nil,
          min_graphemes: non_neg_integer() | nil,
          max_graphemes: non_neg_integer() | nil,
          format: atom() | nil,
          enum: [String.t()] | nil,
          const: String.t() | nil,
          known_values: [String.t()] | nil,
          minimum: integer() | nil,
          maximum: integer() | nil,
          items: any(),
          min_items: non_neg_integer() | nil,
          max_items: non_neg_integer() | nil,
          ref: String.t() | nil,
          refs: [String.t()] | nil,
          closed: boolean() | nil,
          accept: [String.t()] | nil,
          max_size: non_neg_integer() | nil,
          nullable: boolean() | nil
        }

  @doc "Returns the Ash type corresponding to this property's lexicon type."
  def ash_type(%__MODULE__{type: :string}), do: :string
  def ash_type(%__MODULE__{type: :integer}), do: :integer
  def ash_type(%__MODULE__{type: :boolean}), do: :boolean
  def ash_type(%__MODULE__{type: :bytes}), do: :binary
  def ash_type(%__MODULE__{type: :cid_link}), do: AshAtproto.Types.Cid
  def ash_type(%__MODULE__{type: :blob}), do: AshAtproto.Types.BlobRef
  def ash_type(%__MODULE__{type: :array, items: items}) do
    inner =
      case items do
        :string -> :string
        :integer -> :integer
        :boolean -> :boolean
        :bytes -> :binary
        _ -> :map
      end

    {:array, inner}
  end
  def ash_type(%__MODULE__{type: :object}), do: :map
  def ash_type(%__MODULE__{type: :ref}), do: :map
  def ash_type(%__MODULE__{type: :union}), do: :map
  def ash_type(%__MODULE__{type: :unknown}), do: :map
  def ash_type(%__MODULE__{type: :null}), do: :string

  @doc "Returns Ash attribute constraints for this property."
  def ash_constraints(%__MODULE__{type: :string} = prop) do
    []
    |> maybe_put(:min_length, prop.min_length)
    |> maybe_put(:max_length, prop.max_length)
  end

  def ash_constraints(%__MODULE__{type: :integer} = prop) do
    []
    |> maybe_put(:min, prop.minimum)
    |> maybe_put(:max, prop.maximum)
  end

  def ash_constraints(_), do: []

  @doc "Returns the JSON key name for this property (camelCase by default)."
  def json_key(%__MODULE__{json_name: name}) when is_binary(name), do: name

  def json_key(%__MODULE__{name: name}) do
    [first | rest] = name |> Atom.to_string() |> String.split("_")
    first <> Enum.map_join(rest, &String.capitalize/1)
  end

  defp maybe_put(list, _key, nil), do: list
  defp maybe_put(list, key, value), do: [{key, value} | list]
end
