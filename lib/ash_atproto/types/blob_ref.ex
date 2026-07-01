defmodule AshAtproto.Types.BlobRef do
  @moduledoc """
  Ash type for AT Protocol blob references.

  A blob reference is a structured value that points to binary data stored
  separately from the record (in the repository's blob store). In JSON/CBOR,
  it is encoded as:

      {
        "$type": "blob",
        "ref": { "$link": "<cid>" },
        "mimeType": "image/jpeg",
        "size": 12345
      }

  In Elixir, the value is represented as a map with atom keys:

      %{
        cid: "bafyreig...",
        mime_type: "image/jpeg",
        size: 12345
      }

  ## Constraints

  - `:accept` — list of accepted MIME type strings, e.g. `["image/png", "image/jpeg"]`
  - `:max_size` — maximum size in bytes

  ## Reference

  https://atproto.com/specs/lexicon#blob-type
  """

  use Ash.Type

  @constraints [
    accept: [
      type: {:list, :string},
      doc: "Allowed MIME types for this blob (e.g. `[\"image/png\", \"image/jpeg\"]`)"
    ],
    max_size: [
      type: :non_neg_integer,
      doc: "Maximum allowed blob size in bytes"
    ]
  ]

  @impl true
  def constraints, do: @constraints

  @impl true
  def storage_type(_), do: :map

  @impl true
  def matches_type?(v, _), do: is_map(v) and Map.has_key?(v, :cid)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(%{cid: cid, mime_type: mime, size: size} = value, constraints)
      when is_binary(cid) and is_binary(mime) and is_integer(size) and size >= 0 do
    with :ok <- check_accept(mime, Keyword.get(constraints, :accept)),
         :ok <- check_max_size(size, Keyword.get(constraints, :max_size)) do
      {:ok, Map.take(value, [:cid, :mime_type, :size])}
    end
  end

  def cast_input(%{"$type" => "blob"} = json_value, constraints) do
    cid =
      case json_value do
        %{"ref" => %{"$link" => link}} -> link
        %{"ref" => link} when is_binary(link) -> link
        _ -> nil
      end

    mime = json_value["mimeType"]
    size = json_value["size"]

    if is_binary(cid) and is_binary(mime) and is_integer(size) do
      cast_input(%{cid: cid, mime_type: mime, size: size}, constraints)
    else
      {:error, message: "blob ref is missing required fields: ref.$link, mimeType, size"}
    end
  end

  def cast_input(value, _) when is_map(value) do
    {:error,
     message:
       "expected a blob ref map with :cid, :mime_type, :size keys, or a JSON blob object"}
  end

  def cast_input(value, _) do
    {:error, message: "expected a blob ref map, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}

  def dump_to_native(%{cid: cid, mime_type: mime, size: size}, _) do
    {:ok, %{"$type" => "blob", "ref" => %{"$link" => cid}, "mimeType" => mime, "size" => size}}
  end

  # --------------------------------------------------------------------------

  defp check_accept(_mime, nil), do: :ok
  defp check_accept(_mime, []), do: :ok

  defp check_accept(mime, accepted) when is_list(accepted) do
    if mime in accepted do
      :ok
    else
      {:error, message: "MIME type #{inspect(mime)} is not in accepted list: #{Enum.join(accepted, ", ")}"}
    end
  end

  defp check_max_size(_size, nil), do: :ok

  defp check_max_size(size, max) when is_integer(max) do
    if size <= max do
      :ok
    else
      {:error, message: "blob size #{size} exceeds max_size #{max}"}
    end
  end
end
