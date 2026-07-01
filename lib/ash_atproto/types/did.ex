defmodule AshAtproto.Types.Did do
  @moduledoc """
  Ash type for AT Protocol DIDs (Decentralized Identifiers).

  Stored as a string. Validates the DID syntax on input:
  `did:<method>:<method-specific-id>` where method is lowercase alpha.

  Supported method examples:
  - `did:plc:abc123xyz` — PLC directory DID
  - `did:web:example.com` — Web DID

  ## Constraints

  - `:allowed_methods` — list of allowed DID method strings, e.g. `["plc", "web"]`

  ## Example

      "did:plc:ewvi7nxzyoun6zhhandbv25d"
      "did:web:bsky.social"
  """

  use Ash.Type

  @constraints [
    allowed_methods: [
      type: {:list, :string},
      doc: "If set, only allow these DID methods (e.g. `[\"plc\", \"web\"]`)"
    ]
  ]

  @impl true
  def constraints, do: @constraints

  @impl true
  def storage_type(_), do: :string

  @impl true
  def matches_type?(v, _), do: is_binary(v)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(value, constraints) when is_binary(value) do
    cond do
      not valid_did_syntax?(value) ->
        {:error,
         message:
           "is not a valid DID (expected `did:method:id`, e.g. `did:plc:abc` or `did:web:example.com`)",
         value: value}

      not allowed_method?(value, Keyword.get(constraints, :allowed_methods)) ->
        method = value |> String.split(":") |> Enum.at(1)
        allowed = constraints |> Keyword.get(:allowed_methods) |> Enum.join(", ")
        {:error, message: "DID method `#{method}` is not in allowed list: #{allowed}", value: value}

      true ->
        {:ok, value}
    end
  end

  def cast_input(value, _) do
    {:error, message: "expected a string DID, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}
  def dump_to_native(value, _) when is_binary(value), do: {:ok, value}

  # Per https://www.w3.org/TR/did-core/ and https://atproto.com/specs/did
  @did_regex ~r/^did:[a-z]+:[a-zA-Z0-9._:%-]*[a-zA-Z0-9._-]$/

  @doc "Returns `true` if the string is syntactically a valid DID."
  @spec valid?(String.t()) :: boolean()
  def valid?(did) when is_binary(did), do: valid_did_syntax?(did)
  def valid?(_), do: false

  @doc "Extracts the DID method, e.g. `\"plc\"` from `\"did:plc:abc\"`."
  @spec method(String.t()) :: String.t() | nil
  def method(did) when is_binary(did) do
    case String.split(did, ":", parts: 3) do
      ["did", method, _] -> method
      _ -> nil
    end
  end

  defp valid_did_syntax?(did) do
    byte_size(did) >= 7 and byte_size(did) <= 2048 and Regex.match?(@did_regex, did)
  end

  defp allowed_method?(_did, nil), do: true
  defp allowed_method?(_did, []), do: true

  defp allowed_method?(did, allowed) when is_list(allowed) do
    case method(did) do
      nil -> false
      m -> m in allowed
    end
  end
end
