defmodule AshAtproto.Types.Cid do
  @moduledoc """
  Ash type for Content Identifiers (CIDs) used in AT Protocol.

  CIDs are multibase-encoded, self-describing content addresses.
  In atproto, records are encoded as DAG-CBOR and addressed by their CIDv1
  (multibase base32-lower / `b` prefix).

  Stored as a string. Validates the basic CID structure on input.

  ## Example

      "bafyreig2eqe3rdwgr5eiuqw4v25xyv27g2rdx5sljkl55tmjzqvjhtbki"

  ## Reference

  https://atproto.com/specs/data-model — AT Data Model
  https://github.com/multiformats/cid — CID spec
  """

  use Ash.Type

  # CIDv0: starts with "Qm" (base58btc SHA2-256)
  # CIDv1: multibase prefix (commonly "b" for base32lower) + multicodec + multihash
  @cidv0_regex ~r/^Qm[1-9A-HJ-NP-Za-km-z]{44}$/
  @cidv1_regex ~r|^[a-zA-Z0-9+/]{10,}$|

  @impl true
  def storage_type(_), do: :string

  @impl true
  def matches_type?(v, _), do: is_binary(v)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(value, _) when is_binary(value) do
    if valid_cid?(value) do
      {:ok, value}
    else
      {:error, message: "is not a valid CID", value: value}
    end
  end

  def cast_input(value, _) do
    {:error, message: "expected a string CID, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}
  def dump_to_native(value, _) when is_binary(value), do: {:ok, value}

  @doc "Returns `true` if the string looks like a valid CID."
  @spec valid?(String.t()) :: boolean()
  def valid?(cid) when is_binary(cid), do: valid_cid?(cid)
  def valid?(_), do: false

  @doc "Returns `:v0` or `:v1` for a CID string, or `nil` if not a CID."
  @spec version(String.t()) :: :v0 | :v1 | nil
  def version("Qm" <> _ = cid) when byte_size(cid) == 46, do: :v0
  def version(cid) when is_binary(cid) and byte_size(cid) >= 10, do: :v1
  def version(_), do: nil

  defp valid_cid?(cid) when is_binary(cid) and byte_size(cid) >= 10 do
    Regex.match?(@cidv0_regex, cid) or Regex.match?(@cidv1_regex, cid)
  end

  defp valid_cid?(_), do: false
end
