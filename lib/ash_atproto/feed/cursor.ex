defmodule AshAtproto.Feed.Cursor do
  @moduledoc """
  Opaque cursor encoding and decoding for AT Protocol feed pagination.

  Cursors encode arbitrary pagination state as a base64url string that
  is safe to include in query params and JSON responses.

  ## Usage

      # Encode a cursor map (e.g. from a DB query)
      cursor = AshAtproto.Feed.Cursor.encode(%{rkey: "3kv5cqjkfkk26", indexed_at: 1700000000})

      # Decode back when a client sends the cursor
      {:ok, %{"rkey" => "3kv5cqjkfkk26", "indexed_at" => 1700000000}} =
        AshAtproto.Feed.Cursor.decode(cursor)

  ## Opaque cursors

  The cursor format is intentionally opaque to clients — they receive and
  echo it back without parsing. This lets the server change pagination
  strategy without breaking in-flight clients.
  """

  @doc "Encode a map or string into an opaque cursor string."
  @spec encode(map() | String.t()) :: String.t()
  def encode(state) when is_map(state) do
    state |> Jason.encode!() |> Base.url_encode64(padding: false)
  end

  def encode(state) when is_binary(state) do
    Base.url_encode64(state, padding: false)
  end

  @doc "Decode an opaque cursor string. Returns `{:ok, map}` or `{:error, reason}`."
  @spec decode(String.t() | nil) :: {:ok, map()} | {:ok, nil} | {:error, :invalid_cursor}
  def decode(nil), do: {:ok, nil}

  def decode(cursor) when is_binary(cursor) do
    with {:ok, json} <- Base.url_decode64(cursor, padding: false),
         {:ok, state} <- Jason.decode(json) do
      {:ok, state}
    else
      _ -> {:error, :invalid_cursor}
    end
  end

  @doc "Decode a cursor or raise on invalid input."
  @spec decode!(String.t() | nil) :: map() | nil
  def decode!(nil), do: nil

  def decode!(cursor) do
    case decode(cursor) do
      {:ok, state} -> state
      {:error, reason} -> raise ArgumentError, "Invalid cursor: #{inspect(reason)}"
    end
  end

  @doc "Build a cursor from a TID (rkey) — the most common case."
  @spec from_rkey(String.t()) :: String.t()
  def from_rkey(rkey) when is_binary(rkey), do: encode(%{"rkey" => rkey})

  @doc "Extract the rkey from a cursor, returning `nil` if not present."
  @spec rkey(String.t() | nil) :: String.t() | nil
  def rkey(nil), do: nil

  def rkey(cursor) do
    case decode(cursor) do
      {:ok, %{"rkey" => rkey}} -> rkey
      _ -> nil
    end
  end
end
