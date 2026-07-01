defmodule AshAtproto.CID do
  import Bitwise

  @moduledoc """
  CIDv1 computation for AT Protocol records.

  Uses SHA-256 multihash over JSON-encoded data with the dag-json codec (0x0129).
  String representation uses multibase base32 lowercase ("b" prefix), which is
  what Bluesky and the AT Protocol spec use everywhere.

  Production AT Protocol uses DAG-CBOR encoding for records; swap codec to 0x71
  and use a CBOR library when adding full DAG-CBOR support.
  """

  @codec_dag_json 0x0129
  @codec_dag_cbor 0x71
  @hash_sha2_256 0x12
  @sha256_len 32
  @cid_version 1

  @doc "Compute CIDv1 string from raw bytes using dag-json codec."
  @spec compute(binary()) :: String.t()
  def compute(data) when is_binary(data), do: do_compute(data, @codec_dag_json)

  @doc "Compute CIDv1 with an explicit codec (:dag_json | :dag_cbor)."
  @spec compute(binary(), :dag_json | :dag_cbor) :: String.t()
  def compute(data, :dag_json) when is_binary(data), do: do_compute(data, @codec_dag_json)
  def compute(data, :dag_cbor) when is_binary(data), do: do_compute(data, @codec_dag_cbor)

  @doc "Compute CIDv1 from a map by JSON-encoding it first."
  @spec from_map(map()) :: String.t()
  def from_map(map), do: map |> Jason.encode!() |> compute()

  @doc "Decode a CID string to its components."
  @spec decode(String.t()) :: {:ok, map()} | {:error, :invalid_cid}
  def decode("b" <> rest) do
    raw = Base.decode32!(String.upcase(rest), padding: false)

    with {1, after_ver} <- decode_varint(raw),
         {codec, after_codec} <- decode_varint(after_ver),
         <<@hash_sha2_256, @sha256_len, hash::binary-size(32)>> <- after_codec do
      {:ok, %{version: 1, codec: codec, hash_fn: @hash_sha2_256, hash: hash}}
    else
      _ -> {:error, :invalid_cid}
    end
  rescue
    _ -> {:error, :invalid_cid}
  end

  def decode(_), do: {:error, :invalid_cid}

  @doc "Return the hex SHA-256 digest of data (for debugging / logging)."
  @spec hex_digest(binary()) :: String.t()
  def hex_digest(data) when is_binary(data) do
    :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)
  end

  defp do_compute(data, codec) do
    hash = :crypto.hash(:sha256, data)
    multihash = encode_varint(@hash_sha2_256) <> <<@sha256_len>> <> hash
    cid_bytes = encode_varint(@cid_version) <> encode_varint(codec) <> multihash
    "b" <> Base.encode32(cid_bytes, case: :lower, padding: false)
  end

  # Unsigned LEB-128 varint encode
  @doc false
  def encode_varint(n) when n < 128, do: <<n>>
  def encode_varint(n), do: <<(n &&& 0x7F) ||| 0x80, encode_varint(n >>> 7)::binary>>

  # Unsigned LEB-128 varint decode → {value, rest}
  @doc false
  def decode_varint(<<0::1, n::7, rest::binary>>), do: {n, rest}

  def decode_varint(<<1::1, low::7, rest::binary>>) do
    {high, rest2} = decode_varint(rest)
    {low ||| (high <<< 7), rest2}
  end
end
