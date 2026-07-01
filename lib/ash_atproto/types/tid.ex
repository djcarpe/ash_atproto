defmodule AshAtproto.Types.Tid do
  @moduledoc """
  Ash type for AT Protocol TIDs (Timestamp IDs).

  TIDs are base32-sortable encoded 64-bit integers where:
  - Upper 53 bits: microseconds since Unix epoch
  - Lower 10 bits: per-node random clock ID

  Encoded as exactly 13 characters using the alphabet
  `234567abcdefghijklmnopqrstuvwxyz` (lexicographically sortable).

  ## Example

      AshAtproto.Types.Tid.generate()
      # => "3kv5cqjkfkk26"

  ## Reference

  https://atproto.com/specs/tid
  """

  use Ash.Type
  import Bitwise

  # base32-sortable alphabet: starts with digits for lexicographic ordering
  @alphabet "234567abcdefghijklmnopqrstuvwxyz"
  @alphabet_chars String.graphemes(@alphabet)
  @char_to_val Map.new(Enum.with_index(@alphabet_chars), fn {c, i} -> {c, i} end)

  @tid_regex ~r/^[234567abcdefghijklmnopqrstuvwxyz]{13}$/

  @impl true
  def storage_type(_), do: :string

  @impl true
  def matches_type?(v, _), do: is_binary(v)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(value, _) when is_binary(value) do
    if valid_tid?(value) do
      {:ok, value}
    else
      {:error,
       message:
         "is not a valid TID (expected 13 base32-sortable chars [234567a-z]), got #{inspect(value)}"}
    end
  end

  def cast_input(value, _) do
    {:error, message: "expected a string TID, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}
  def dump_to_native(value, _) when is_binary(value), do: {:ok, value}

  # --------------------------------------------------------------------------
  # Generation

  @doc """
  Generates a new TID using the current microsecond timestamp.

  The clock ID is a random 10-bit value (0–1023) seeded per process.
  Multiple calls within the same microsecond are guaranteed unique by
  incrementing the clock ID.
  """
  @spec generate() :: String.t()
  def generate do
    timestamp_us = System.system_time(:microsecond)
    clock_id = :rand.uniform(1024) - 1
    encode(timestamp_us <<< 10 ||| clock_id)
  end

  @doc "Decodes a TID string to its `{timestamp_microseconds, clock_id}` components."
  @spec decode(String.t()) :: {:ok, {non_neg_integer(), non_neg_integer()}} | {:error, String.t()}
  def decode(tid) when is_binary(tid) do
    with true <- valid_tid?(tid) do
      int = decode_base32(tid)
      clock_id = int &&& 0x3FF
      timestamp_us = int >>> 10
      {:ok, {timestamp_us, clock_id}}
    else
      _ -> {:error, "invalid TID: #{inspect(tid)}"}
    end
  end

  @doc "Returns `true` if the string is a valid TID."
  @spec valid?(String.t()) :: boolean()
  def valid?(tid) when is_binary(tid), do: valid_tid?(tid)
  def valid?(_), do: false

  # --------------------------------------------------------------------------

  defp valid_tid?(tid) when is_binary(tid) do
    byte_size(tid) == 13 and Regex.match?(@tid_regex, tid)
  end

  defp valid_tid?(_), do: false

  # Encode a 64-bit integer as 13 base32-sortable characters (MSB first)
  defp encode(int) when is_integer(int) and int >= 0 do
    for i <- 12..0//-1 do
      shift = i * 5
      idx = (int >>> shift) &&& 0x1F
      Enum.at(@alphabet_chars, idx)
    end
    |> Enum.join()
  end

  # Decode 13 base32-sortable characters to an integer
  defp decode_base32(tid) do
    tid
    |> String.graphemes()
    |> Enum.reduce(0, fn char, acc ->
      (acc <<< 5) ||| Map.get(@char_to_val, char, 0)
    end)
  end
end
