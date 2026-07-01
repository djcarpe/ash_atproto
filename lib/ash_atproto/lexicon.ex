defmodule AshAtproto.Lexicon do
  @moduledoc """
  Generates AT Protocol lexicon schemas from `AshAtproto.Resource` resources.

  ## Usage

      # Single resource → lexicon map
      AshAtproto.Lexicon.generate(MyApp.Post)
      # => %{"lexicon" => 1, "id" => "app.bsky.feed.post", "defs" => %{"main" => ...}}

      # Encode as JSON
      AshAtproto.Lexicon.generate_json(MyApp.Post)
      # => "{\\n  \\"lexicon\\": 1, ..."

      # All resources in a domain
      AshAtproto.Lexicon.generate_all(MyApp.Social)
      # => [%{"lexicon" => 1, ...}, ...]

  ## Generated structure

  For a resource with `key_type: :tid`, the output follows the AT Protocol
  lexicon specification:

      {
        "lexicon": 1,
        "id": "app.bsky.feed.post",
        "defs": {
          "main": {
            "type": "record",
            "key": "tid",
            "description": "...",
            "record": {
              "type": "object",
              "required": ["text", "createdAt"],
              "properties": {
                "text":      { "type": "string", "maxLength": 3000 },
                "createdAt": { "type": "string", "format": "datetime" }
              }
            }
          }
        }
      }
  """

  alias AshAtproto.Resource.{Info, Property}

  @doc """
  Generates the lexicon schema map for a single resource module.

  Raises if the resource does not have `AshAtproto.Resource` configured.
  """
  @spec generate(module()) :: map()
  def generate(resource) when is_atom(resource) do
    nsid = Info.nsid!(resource)
    key_type = Info.key_type(resource)
    description = Info.description(resource)
    properties = Info.properties(resource)

    required_keys =
      properties
      |> Enum.filter(& &1.required)
      |> Enum.map(&Property.json_key/1)

    properties_map =
      Map.new(properties, fn prop ->
        {Property.json_key(prop), property_schema(prop)}
      end)

    record_obj =
      %{"type" => "object", "properties" => properties_map}
      |> put_if_nonempty("required", required_keys)

    main_def =
      %{"type" => "record", "key" => Atom.to_string(key_type)}
      |> put_if_present("description", description)
      |> Map.put("record", record_obj)

    %{
      "lexicon" => 1,
      "id" => nsid,
      "defs" => %{"main" => main_def}
    }
  end

  @doc "Encodes the lexicon schema as a pretty-printed JSON string."
  @spec generate_json(module()) :: String.t()
  def generate_json(resource) do
    resource |> generate() |> Jason.encode!(pretty: true)
  end

  @doc """
  Generates lexicon schemas for all atproto resources in an Ash domain.
  """
  @spec generate_all(module()) :: [map()]
  def generate_all(domain) when is_atom(domain) do
    domain
    |> Ash.Domain.Info.resources()
    |> Enum.filter(&Info.atproto_resource?/1)
    |> Enum.map(&generate/1)
  end

  # --------------------------------------------------------------------------
  # Property → lexicon schema node

  defp property_schema(%Property{type: :string} = prop) do
    %{"type" => "string"}
    |> put_if_present("description", prop.description)
    |> put_if_present("format", format_string(prop.format))
    |> put_if_present("minLength", prop.min_length)
    |> put_if_present("maxLength", prop.max_length)
    |> put_if_present("minGraphemes", prop.min_graphemes)
    |> put_if_present("maxGraphemes", prop.max_graphemes)
    |> put_if_nonempty("enum", prop.enum)
    |> put_if_present("const", prop.const)
    |> put_if_nonempty("knownValues", prop.known_values)
  end

  defp property_schema(%Property{type: :integer} = prop) do
    %{"type" => "integer"}
    |> put_if_present("description", prop.description)
    |> put_if_present("minimum", prop.minimum)
    |> put_if_present("maximum", prop.maximum)
  end

  defp property_schema(%Property{type: :boolean} = prop) do
    %{"type" => "boolean"}
    |> put_if_present("description", prop.description)
  end

  defp property_schema(%Property{type: :bytes} = prop) do
    %{"type" => "bytes"}
    |> put_if_present("description", prop.description)
    |> put_if_present("minLength", prop.min_length)
    |> put_if_present("maxLength", prop.max_length)
  end

  defp property_schema(%Property{type: :cid_link} = prop) do
    %{"type" => "cid-link"}
    |> put_if_present("description", prop.description)
  end

  defp property_schema(%Property{type: :blob} = prop) do
    %{"type" => "blob"}
    |> put_if_present("description", prop.description)
    |> put_if_nonempty("accept", prop.accept)
    |> put_if_present("maxSize", prop.max_size)
  end

  defp property_schema(%Property{type: :array} = prop) do
    items_schema = build_items_schema(prop.items)

    %{"type" => "array", "items" => items_schema}
    |> put_if_present("description", prop.description)
    |> put_if_present("minLength", prop.min_items)
    |> put_if_present("maxLength", prop.max_items)
  end

  defp property_schema(%Property{type: :object} = prop) do
    %{"type" => "object"}
    |> put_if_present("description", prop.description)
  end

  defp property_schema(%Property{type: :ref} = prop) do
    %{"type" => "ref", "ref" => prop.ref}
    |> put_if_present("description", prop.description)
  end

  defp property_schema(%Property{type: :union} = prop) do
    schema =
      %{"type" => "union", "refs" => prop.refs || []}
      |> put_if_present("description", prop.description)

    if is_boolean(prop.closed) do
      Map.put(schema, "closed", prop.closed)
    else
      schema
    end
  end

  defp property_schema(%Property{type: :unknown} = prop) do
    %{"type" => "unknown"}
    |> put_if_present("description", prop.description)
  end

  defp property_schema(%Property{type: :null}) do
    %{"type" => "null"}
  end

  # --------------------------------------------------------------------------

  # items can be:
  # - an atom like :string, :integer, :cid_link
  # - {:ref, "nsid#name"} for a ref
  # - {:union, ["nsid1", "nsid2"]} for a union
  defp build_items_schema(:string), do: %{"type" => "string"}
  defp build_items_schema(:integer), do: %{"type" => "integer"}
  defp build_items_schema(:boolean), do: %{"type" => "boolean"}
  defp build_items_schema(:bytes), do: %{"type" => "bytes"}
  defp build_items_schema(:cid_link), do: %{"type" => "cid-link"}
  defp build_items_schema(:blob), do: %{"type" => "blob"}
  defp build_items_schema({:ref, ref}), do: %{"type" => "ref", "ref" => ref}
  defp build_items_schema({:union, refs}), do: %{"type" => "union", "refs" => refs}
  defp build_items_schema(other) when is_binary(other), do: %{"type" => "ref", "ref" => other}
  defp build_items_schema(_), do: %{"type" => "unknown"}

  defp format_string(nil), do: nil
  defp format_string(:datetime), do: "datetime"
  defp format_string(:uri), do: "uri"
  defp format_string(:at_uri), do: "at-uri"
  defp format_string(:did), do: "did"
  defp format_string(:handle), do: "handle"
  defp format_string(:at_identifier), do: "at-identifier"
  defp format_string(:nsid), do: "nsid"
  defp format_string(:cid), do: "cid"
  defp format_string(:language), do: "language"
  defp format_string(:tid), do: "tid"
  defp format_string(:record_key), do: "record-key"
  defp format_string(other) when is_binary(other), do: other

  defp put_if_present(map, _key, nil), do: map
  defp put_if_present(map, key, value), do: Map.put(map, key, value)

  defp put_if_nonempty(map, _key, nil), do: map
  defp put_if_nonempty(map, _key, []), do: map
  defp put_if_nonempty(map, key, value), do: Map.put(map, key, value)
end
