defmodule AshAtproto.Crypto do
  import Bitwise

  @moduledoc """
  Cryptographic primitives for AT Protocol using NIST P-256 (prime256v1).

  AT Protocol supports both secp256k1 and P-256 (NIST P-256 / prime256v1).
  This module uses P-256 because it is natively supported by Erlang's :crypto
  with no NIF required. For secp256k1 support, add {:ex_secp256k1, "~> 0.7"}.

  ## Keypair format

  Keys are raw binaries from :crypto.generate_key/2:
    - public:  65-byte uncompressed point (0x04 prefix + 32-byte X + 32-byte Y)
    - private: 32-byte big-endian scalar

  did:key uses the compressed (33-byte) public key with the P-256 multicodec
  prefix (0x1200) and base58btc multibase encoding.
  """

  @curve :prime256v1
  # P-256 multicodec varint: 0x1200 → <<0x80, 0x24>>
  @p256_multicodec <<0x80, 0x24>>

  @doc "Generate a new P-256 keypair."
  @spec generate_keypair() :: %{public: binary(), private: binary(), curve: atom(), did_key: String.t()}
  def generate_keypair do
    {pub, priv} = :crypto.generate_key(:ecdh, @curve)

    %{
      public: pub,
      private: priv,
      curve: @curve,
      did_key: public_to_did_key(pub)
    }
  end

  @doc "Derive the public key from a private key."
  @spec derive_public_key(binary()) :: binary()
  def derive_public_key(private_key) when is_binary(private_key) do
    {pub, ^private_key} = :crypto.generate_key(:ecdh, @curve, private_key)
    pub
  end

  @doc "Sign data with a P-256 private key. Returns a DER-encoded ECDSA signature."
  @spec sign(binary(), binary()) :: binary()
  def sign(data, private_key) when is_binary(data) and is_binary(private_key) do
    :crypto.sign(:ecdsa, :sha256, data, [private_key, @curve])
  end

  @doc "Verify a DER-encoded ECDSA signature against a P-256 public key."
  @spec verify(binary(), binary(), binary()) :: boolean()
  def verify(data, der_sig, public_key) when is_binary(data) do
    :crypto.verify(:ecdsa, :sha256, data, der_sig, [public_key, @curve])
  end

  @doc "Convert a P-256 public key to a did:key string."
  @spec public_to_did_key(binary()) :: String.t()
  def public_to_did_key(public_key) when is_binary(public_key) do
    compressed = compress_public_key(public_key)
    encoded = AshAtproto.Multibase.encode_base58btc(@p256_multicodec <> compressed)
    "did:key:" <> encoded
  end

  @doc """
  Convert a DER-encoded ECDSA signature to raw R||S format (64 bytes).

  JWT ES256 requires the signature as concatenated 32-byte R and S integers,
  not the DER/ASN.1 encoding that Erlang's :crypto returns.
  """
  @spec der_to_raw_sig(binary()) :: binary()
  def der_to_raw_sig(<<0x30, _total::8, rest::binary>>) do
    <<0x02, r_len::8, rest2::binary>> = rest
    <<r::binary-size(r_len), 0x02, s_len::8, rest3::binary>> = rest2
    <<s::binary-size(s_len), _::binary>> = rest3
    pad32(r) <> pad32(s)
  end

  @doc """
  Convert a raw 64-byte R||S signature to DER encoding for :crypto.verify/5.
  """
  @spec raw_to_der_sig(binary()) :: binary()
  def raw_to_der_sig(<<r::binary-size(32), s::binary-size(32)>>) do
    r_der = asn1_integer(r)
    s_der = asn1_integer(s)
    inner = r_der <> s_der
    <<0x30, byte_size(inner), inner::binary>>
  end

  # Compress 65-byte uncompressed P-256 key (0x04 || X || Y) → 33-byte compressed
  defp compress_public_key(<<4, x::binary-size(32), y::binary-size(32)>>) do
    prefix = if (:binary.last(y) &&& 1) == 0, do: 2, else: 3
    <<prefix, x::binary>>
  end

  # Already compressed (0x02 or 0x03 prefix)
  defp compress_public_key(<<prefix, _::binary-size(32)>> = key) when prefix in [2, 3], do: key

  # Pad or strip to exactly 32 bytes (Erlang integers may have a leading 0x00)
  defp pad32(<<0, rest::binary>>), do: pad32(rest)

  defp pad32(bin) when byte_size(bin) < 32 do
    pad = 32 - byte_size(bin)
    <<0::size(pad * 8), bin::binary>>
  end

  defp pad32(bin), do: bin

  # Encode an integer as an ASN.1 DER INTEGER (0x02 || len || value)
  defp asn1_integer(bin) do
    stripped = strip_leading_zeros(bin)
    # Prepend 0x00 if the high bit is set (would be interpreted as negative)
    body =
      if byte_size(stripped) > 0 and (:binary.first(stripped) &&& 0x80) != 0 do
        <<0x00, stripped::binary>>
      else
        stripped
      end

    <<0x02, byte_size(body), body::binary>>
  end

  defp strip_leading_zeros(<<0, rest::binary>>) when byte_size(rest) > 0,
    do: strip_leading_zeros(rest)

  defp strip_leading_zeros(bin), do: bin
end
