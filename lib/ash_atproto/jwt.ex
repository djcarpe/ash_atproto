defmodule AshAtproto.JWT do
  @moduledoc """
  Minimal ES256 JWT implementation for AT Protocol sessions.

  Uses ECDSA with P-256 and SHA-256 (ES256), which is one of the two
  key algorithms supported by the AT Protocol spec (the other is ES256K
  for secp256k1 keys, requiring an external NIF).

  ## Token lifecycle

      # Issue (PDS side)
      {:ok, token} = AshAtproto.JWT.sign(%{"sub" => did, "scope" => "com.atproto.access"}, private_key)

      # Verify (any service)
      {:ok, claims} = AshAtproto.JWT.verify(token, public_key)

      # Inspect without verifying
      {:ok, claims} = AshAtproto.JWT.peek(token)
  """

  @header_b64 %{"alg" => "ES256", "typ" => "JWT"}
               |> Jason.encode!()
               |> Base.url_encode64(padding: false)

  @doc """
  Issue an ES256 JWT.

  Options:
  - `:ttl_seconds` — token lifetime in seconds (default: 3600)
  - `:issuer`      — `iss` claim value
  """
  @spec sign(map(), binary(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def sign(claims, private_key, opts \\ []) when is_map(claims) and is_binary(private_key) do
    now = System.system_time(:second)
    ttl = Keyword.get(opts, :ttl_seconds, 3600)

    full_claims =
      Map.merge(
        %{"iat" => now, "exp" => now + ttl, "jti" => generate_jti()},
        claims
      )

    payload = full_claims |> Jason.encode!() |> Base.url_encode64(padding: false)
    signing_input = @header_b64 <> "." <> payload

    der_sig = AshAtproto.Crypto.sign(signing_input, private_key)
    raw_sig = AshAtproto.Crypto.der_to_raw_sig(der_sig)
    sig_b64 = Base.url_encode64(raw_sig, padding: false)

    {:ok, signing_input <> "." <> sig_b64}
  rescue
    e -> {:error, e}
  end

  @doc "Verify an ES256 JWT. Returns `{:ok, claims}` or `{:error, reason}`."
  @spec verify(String.t(), binary()) :: {:ok, map()} | {:error, :expired | :invalid_signature | :malformed}
  def verify(token, public_key) when is_binary(token) and is_binary(public_key) do
    with [header_b64, payload_b64, sig_b64] <- String.split(token, "."),
         {:ok, raw_sig} <- Base.url_decode64(sig_b64, padding: false),
         {:ok, payload_json} <- Base.url_decode64(payload_b64, padding: false),
         {:ok, claims} <- Jason.decode(payload_json),
         :ok <- check_expiry(claims),
         der_sig = AshAtproto.Crypto.raw_to_der_sig(raw_sig),
         true <- AshAtproto.Crypto.verify(header_b64 <> "." <> payload_b64, der_sig, public_key) do
      {:ok, claims}
    else
      {:error, :expired} -> {:error, :expired}
      false -> {:error, :invalid_signature}
      _ -> {:error, :malformed}
    end
  rescue
    _ -> {:error, :malformed}
  end

  @doc "Decode a JWT without verifying (for debugging / introspection)."
  @spec peek(String.t()) :: {:ok, map()} | {:error, :malformed}
  def peek(token) when is_binary(token) do
    case String.split(token, ".") do
      [_, payload_b64, _] ->
        with {:ok, json} <- Base.url_decode64(payload_b64, padding: false),
             {:ok, claims} <- Jason.decode(json) do
          {:ok, claims}
        else
          _ -> {:error, :malformed}
        end

      _ ->
        {:error, :malformed}
    end
  end

  @doc "Check whether a token is expired (without verifying signature)."
  @spec expired?(String.t()) :: boolean()
  def expired?(token) do
    case peek(token) do
      {:ok, %{"exp" => exp}} -> System.system_time(:second) >= exp
      _ -> true
    end
  end

  defp check_expiry(%{"exp" => exp}) do
    if System.system_time(:second) < exp, do: :ok, else: {:error, :expired}
  end

  defp check_expiry(_), do: :ok

  defp generate_jti do
    :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
  end
end
