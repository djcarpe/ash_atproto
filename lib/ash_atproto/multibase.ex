defmodule AshAtproto.Multibase do
  @moduledoc """
  Multibase encoding utilities used by AT Protocol.

  Currently implements base58btc (multibase prefix `z`), which is required
  for did:key encoding of P-256 and secp256k1 public keys.
  """

  @alphabet ~c(123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz)
  @alphabet_map @alphabet |> Enum.with_index() |> Map.new()

  @doc "Encode bytes to a base58btc multibase string (prefix 'z')."
  @spec encode_base58btc(binary()) :: String.t()
  def encode_base58btc(bytes) when is_binary(bytes), do: "z" <> encode_base58(bytes)

  @doc "Decode a base58btc multibase string to bytes."
  @spec decode_base58btc(String.t()) :: {:ok, binary()} | {:error, :invalid_multibase}
  def decode_base58btc("z" <> encoded), do: decode_base58(encoded)
  def decode_base58btc(_), do: {:error, :invalid_multibase}

  @doc "Raw base58 encode (no multibase prefix)."
  @spec encode_base58(binary()) :: String.t()
  def encode_base58(<<>>), do: ""

  def encode_base58(bytes) do
    leading_zero_count = count_leading_zeros(bytes)
    n = :binary.decode_unsigned(bytes)
    encoded = encode_num(n, [])
    String.duplicate("1", leading_zero_count) <> encoded
  end

  @doc "Raw base58 decode."
  @spec decode_base58(String.t()) :: {:ok, binary()} | {:error, :invalid_base58}
  def decode_base58(str) do
    try do
      leading_ones = count_leading_char(str, ?1)

      n =
        str
        |> to_charlist()
        |> Enum.reduce(0, fn c, acc ->
          case Map.fetch(@alphabet_map, c) do
            {:ok, idx} -> acc * 58 + idx
            :error -> throw(:invalid_char)
          end
        end)

      prefix = :binary.list_to_bin(List.duplicate(0, leading_ones))

      result =
        if n == 0 do
          prefix
        else
          prefix <> :binary.encode_unsigned(n)
        end

      {:ok, result}
    catch
      :invalid_char -> {:error, :invalid_base58}
    end
  end

  defp encode_num(0, []), do: ""
  defp encode_num(0, acc), do: List.to_string(acc)

  defp encode_num(n, acc) do
    encode_num(div(n, 58), [Enum.at(@alphabet, rem(n, 58)) | acc])
  end

  defp count_leading_zeros(bytes) do
    bytes |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
  end

  defp count_leading_char(str, char) do
    str |> to_charlist() |> Enum.take_while(&(&1 == char)) |> length()
  end
end
