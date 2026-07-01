defmodule AshAtproto.Types.AtUri do
  @moduledoc """
  Ash type for AT Protocol AT URIs.

  Stored as a string. Format: `at://<authority>/<collection>/<rkey>`
  where authority is a DID or handle.

  ## Examples

      "at://did:plc:ewvi7nxzyoun6zhhandbv25d/app.bsky.feed.post/3kv5cqjkfkk26"
      "at://alice.bsky.social/app.bsky.feed.post/3kv5cqjkfkk26"
      "at://did:plc:ewvi7nxzyoun6zhhandbv25d/app.bsky.feed.post"
      "at://did:plc:ewvi7nxzyoun6zhhandbv25d"

  ## Parsed components

      AshAtproto.Types.AtUri.parse("at://did:plc:abc/app.bsky.feed.post/tid")
      # => {:ok, %{authority: "did:plc:abc", collection: "app.bsky.feed.post", rkey: "tid"}}
  """

  use Ash.Type

  @at_uri_regex ~r|^at://([^/\s]+)(/[^/\s]+(/[^/\s]+)?)?$|

  @impl true
  def storage_type(_), do: :string

  @impl true
  def matches_type?(v, _), do: is_binary(v)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(value, _) when is_binary(value) do
    if Regex.match?(@at_uri_regex, value) and byte_size(value) <= 8192 do
      {:ok, value}
    else
      {:error, message: "is not a valid AT URI (expected `at://authority[/collection[/rkey]]`)", value: value}
    end
  end

  def cast_input(value, _) do
    {:error, message: "expected a string AT URI, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}
  def dump_to_native(value, _) when is_binary(value), do: {:ok, value}

  @doc """
  Parses an AT URI into its components.

  Returns `{:ok, %{authority: ..., collection: ..., rkey: ...}}` or `{:error, reason}`.
  `collection` and `rkey` are `nil` when not present.
  """
  @spec parse(String.t()) ::
          {:ok, %{authority: String.t(), collection: String.t() | nil, rkey: String.t() | nil}}
          | {:error, String.t()}
  def parse("at://" <> rest) do
    case String.split(rest, "/", parts: 3) do
      [authority] ->
        {:ok, %{authority: authority, collection: nil, rkey: nil}}

      [authority, collection] ->
        {:ok, %{authority: authority, collection: collection, rkey: nil}}

      [authority, collection, rkey] ->
        {:ok, %{authority: authority, collection: collection, rkey: rkey}}
    end
  end

  def parse(uri), do: {:error, "not an AT URI: #{inspect(uri)}"}

  @doc """
  Builds an AT URI from its components.

      AshAtproto.Types.AtUri.build("did:plc:abc", "app.bsky.feed.post", "tid123")
      # => "at://did:plc:abc/app.bsky.feed.post/tid123"
  """
  @spec build(String.t(), String.t() | nil, String.t() | nil) :: String.t()
  def build(authority, collection \\ nil, rkey \\ nil) do
    base = "at://#{authority}"

    base
    |> then(fn s -> if collection, do: "#{s}/#{collection}", else: s end)
    |> then(fn s -> if rkey, do: "#{s}/#{rkey}", else: s end)
  end

  @doc "Returns `true` if the string is a valid AT URI."
  @spec valid?(String.t()) :: boolean()
  def valid?(uri) when is_binary(uri) do
    Regex.match?(@at_uri_regex, uri) and byte_size(uri) <= 8192
  end

  def valid?(_), do: false
end
