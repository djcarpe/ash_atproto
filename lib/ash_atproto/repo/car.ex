defmodule AshAtproto.Repo.CAR do
  import Bitwise

  @moduledoc """
  CAR v1 (Content Addressable aRchive) file format for AT Protocol repositories.

  CAR files are used by `com.atproto.sync.getRepo`, `subscribeRepos` commits,
  and offline repo exports. Format: a CBOR header followed by binary blocks,
  each prefixed with a varint length.

  The CBOR header is encoded with just enough CBOR to handle the standard
  `{"version": 1, "roots": [<cid_tag42>]}` structure (no full CBOR dependency).

  ## Building a CAR

      mst = AshAtproto.Repo.MST.new()
             |> AshAtproto.Repo.MST.put("app.bsky.feed.post/abc123", post_cid)
      root_cid = AshAtproto.Repo.MST.root_cid(mst)

      blocks = [
        {post_cid, Jason.encode!(post_record)},
        {root_cid, "mst-node-placeholder"}
      ]

      car_bytes = AshAtproto.Repo.CAR.build(root_cid, blocks)
      File.write!("repo.car", car_bytes)

  ## Parsing a CAR

      {:ok, %{root: root_cid, blocks: [{cid, data}, ...]}} =
        AshAtproto.Repo.CAR.parse(File.read!("repo.car"))
  """

  @doc """
  Build a CAR v1 file from a root CID and a list of `{cid_string, block_data}` pairs.
  """
  @spec build(String.t(), [{String.t(), binary()}]) :: binary()
  def build(root_cid, blocks) when is_binary(root_cid) and is_list(blocks) do
    root_bytes = cid_string_to_bytes(root_cid)
    header = encode_car_header(root_bytes)
    header_section = encode_varint(byte_size(header)) <> header

    body =
      Enum.map_join(blocks, fn {cid_str, data} ->
        cid_bytes = cid_string_to_bytes(cid_str)
        block = cid_bytes <> data
        encode_varint(byte_size(block)) <> block
      end)

    header_section <> body
  end

  @doc "Parse a CAR v1 binary into `{:ok, %{root: cid_string, blocks: [{cid, data}]}}` or `{:error, reason}`."
  @spec parse(binary()) :: {:ok, %{root: String.t(), blocks: [{String.t(), binary()}]}} | {:error, term()}
  def parse(car_bytes) when is_binary(car_bytes) do
    with {header_len, rest} <- decode_varint(car_bytes),
         <<header::binary-size(header_len), blocks_data::binary>> <- rest,
         {:ok, root_cid} <- decode_car_header(header),
         blocks <- parse_blocks(blocks_data, []) do
      {:ok, %{root: root_cid, blocks: blocks}}
    else
      err -> {:error, err}
    end
  rescue
    e -> {:error, e}
  end

  # CAR header: CBOR map(2) {"version": 1, "roots": [tag(42, bytes(0x00 ++ cid_bytes))]}
  defp encode_car_header(root_cid_bytes) do
    cid_cbor = cbor_tag(42, cbor_bytes(<<0x00>> <> root_cid_bytes))
    version_pair = cbor_text("version") <> <<0x01>>
    roots_pair = cbor_text("roots") <> cbor_array([cid_cbor])
    cbor_map_2(version_pair, roots_pair)
  end

  defp decode_car_header(header_cbor) do
    # Find CBOR tag 42 (0xD8 0x2A) — that's where the root CID lives
    case :binary.match(header_cbor, <<0xD8, 0x2A>>) do
      {pos, 2} ->
        rest = binary_part(header_cbor, pos + 2, byte_size(header_cbor) - pos - 2)
        extract_cid_bytes(rest)

      _ ->
        {:error, :no_cid_tag_in_header}
    end
  end

  # Extract CID bytes from the CBOR byte string following a tag(42)
  # The byte string has an extra 0x00 multibase identity prefix
  defp extract_cid_bytes(<<0x58, len, 0x00, rest::binary>>) do
    cid_len = len - 1
    <<cid_bytes::binary-size(cid_len), _::binary>> = rest
    {:ok, cid_bytes_to_string(cid_bytes)}
  end

  defp extract_cid_bytes(<<0x59, len::16, 0x00, rest::binary>>) do
    cid_len = len - 1
    <<cid_bytes::binary-size(cid_len), _::binary>> = rest
    {:ok, cid_bytes_to_string(cid_bytes)}
  end

  defp extract_cid_bytes(<<marker, 0x00, rest::binary>>) when marker in 0x41..0x57 do
    cid_len = (marker &&& 0x1F) - 1
    <<cid_bytes::binary-size(cid_len), _::binary>> = rest
    {:ok, cid_bytes_to_string(cid_bytes)}
  end

  defp extract_cid_bytes(_), do: {:error, :invalid_cid_byte_string}

  defp parse_blocks(<<>>, acc), do: Enum.reverse(acc)

  defp parse_blocks(data, acc) do
    {block_len, rest} = decode_varint(data)
    <<block::binary-size(block_len), remaining::binary>> = rest
    {cid_str, record_data} = split_cid_prefix(block)
    parse_blocks(remaining, [{cid_str, record_data} | acc])
  end

  # Split a CIDv1 prefix off the front of a block:
  # varint(version=1) + varint(codec) + varint(hash_fn) + varint(hash_len) + hash_bytes
  defp split_cid_prefix(block) do
    {1, after_version} = decode_varint(block)
    {_codec, after_codec} = decode_varint(after_version)
    {_hash_fn, after_hash_fn} = decode_varint(after_codec)
    {hash_len, after_hash_len} = decode_varint(after_hash_fn)
    <<_hash::binary-size(hash_len), record_data::binary>> = after_hash_len
    cid_len = byte_size(block) - byte_size(record_data)
    cid_bytes = binary_part(block, 0, cid_len)
    {cid_bytes_to_string(cid_bytes), record_data}
  end

  defp cid_string_to_bytes("b" <> rest) do
    Base.decode32!(String.upcase(rest), padding: false)
  end

  defp cid_bytes_to_string(bytes) do
    "b" <> Base.encode32(bytes, case: :lower, padding: false)
  end

  # Minimal CBOR encoding — only what's needed for the CAR header format

  defp cbor_text(str) do
    len = byte_size(str)
    if len < 24, do: <<0x60 ||| len, str::binary>>, else: <<0x78, len, str::binary>>
  end

  defp cbor_bytes(data) do
    len = byte_size(data)
    cond do
      len < 24 -> <<0x40 ||| len, data::binary>>
      len < 256 -> <<0x58, len, data::binary>>
      true -> <<0x59, len::16, data::binary>>
    end
  end

  defp cbor_tag(42, value), do: <<0xD8, 42, value::binary>>

  defp cbor_array([item]), do: <<0x81, item::binary>>
  defp cbor_array(items) do
    len = length(items)
    <<(0x80 ||| len), Enum.join(items)::binary>>
  end

  defp cbor_map_2(pair1, pair2), do: <<0xA2, pair1::binary, pair2::binary>>

  defp encode_varint(n) when n < 128, do: <<n>>
  defp encode_varint(n), do: <<(n &&& 0x7F) ||| 0x80, encode_varint(n >>> 7)::binary>>

  defp decode_varint(<<0::1, n::7, rest::binary>>), do: {n, rest}

  defp decode_varint(<<1::1, low::7, rest::binary>>) do
    {high, rest2} = decode_varint(rest)
    {low ||| (high <<< 7), rest2}
  end
end
