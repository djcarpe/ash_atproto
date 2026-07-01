defmodule AshAtproto.Plug.Serializer do
  @moduledoc """
  Converts Ash resource records to/from the AT Protocol JSON wire format.

  The main concerns are:
  - `:atproto_type` becomes `"$type"` (the AT Protocol type discriminator)
  - Atom attribute names are converted to camelCase JSON keys using the
    property's `json_name` override if set, otherwise `Property.json_key/1`
  - `BlobRef` values are serialized to AT Protocol's `{"$type":"blob",...}` form
  - Nil-valued attributes are omitted from the output
  """

  alias AshAtproto.Resource.{Info, Property}
  alias AshAtproto.Types.BlobRef

  @builtin_keys %{
    atproto_type: "$type",
    rkey: "rkey",
    cid: "cid"
  }

  @doc """
  Converts a loaded Ash record struct to a plain AT Protocol JSON-compatible map.

  Returns a map with string keys, including `"$type"` from `:atproto_type`.
  """
  def to_json(record) do
    resource = record.__struct__
    properties = Info.properties(resource)
    prop_keys = Map.new(properties, &{&1.name, Property.json_key(&1)})
    key_map = Map.merge(@builtin_keys, prop_keys)

    resource
    |> Ash.Resource.Info.attributes()
    |> Enum.reduce(%{}, fn attr, acc ->
      json_key = Map.get(key_map, attr.name)
      value = Map.get(record, attr.name)

      if is_nil(json_key) or is_nil(value) do
        acc
      else
        Map.put(acc, json_key, coerce_out(value))
      end
    end)
  end

  @doc """
  Converts an AT Protocol JSON record body to Ash attribute params.

  Uses the property definitions to map camelCase JSON keys back to the
  snake_case atom keys that Ash changesets expect.
  """
  def from_json(record_body, resource) do
    properties = Info.properties(resource)
    key_map = Map.new(properties, fn p -> {Property.json_key(p), p.name} end)

    Enum.reduce(record_body, %{}, fn {k, v}, acc ->
      case Map.get(key_map, k) do
        nil -> acc
        ash_key -> Map.put(acc, ash_key, v)
      end
    end)
  end

  # ------------------------------------------------------------------

  # BlobRef struct → AT Protocol blob wire format
  defp coerce_out(%{cid: cid, mime_type: mime_type, size: size})
       when is_binary(cid) and is_binary(mime_type) and is_integer(size) do
    case BlobRef.dump_to_native(%{cid: cid, mime_type: mime_type, size: size}, []) do
      {:ok, native} -> native
      _ -> %{"cid" => cid, "mimeType" => mime_type, "size" => size}
    end
  end

  defp coerce_out(value), do: value
end
