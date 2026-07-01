defmodule AshAtproto.Types.Nsid do
  @moduledoc """
  Ash type for AT Protocol NSIDs (NameSpaced IDentifiers).

  Stored as a string. Validates the NSID format on input:
  at least three dot-separated segments, max 317 characters.

  ## Example

      "app.bsky.feed.post"
      "com.atproto.repo.createRecord"
      "io.example.status"
  """

  use Ash.Type

  @impl true
  def storage_type(_), do: :string

  @impl true
  def matches_type?(v, _), do: is_binary(v)

  @impl true
  def cast_input(nil, _), do: {:ok, nil}

  def cast_input(value, _) when is_binary(value) do
    if valid_nsid?(value) do
      {:ok, value}
    else
      {:error, message: "is not a valid NSID (expected at least 3 dot-separated segments)", value: value}
    end
  end

  def cast_input(value, _) do
    {:error, message: "expected a string NSID, got #{inspect(value)}"}
  end

  @impl true
  def cast_stored(nil, _), do: {:ok, nil}
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(nil, _), do: {:ok, nil}
  def dump_to_native(value, _) when is_binary(value), do: {:ok, value}

  # Per https://atproto.com/specs/nsid
  @regex ~r/
    ^
    [a-zA-Z]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?
    (\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+
    (\.[a-zA-Z][a-zA-Z0-9]*)
    $
  /x

  @doc "Returns `true` if the string is a valid NSID."
  @spec valid?(String.t()) :: boolean()
  def valid?(nsid) when is_binary(nsid), do: valid_nsid?(nsid)
  def valid?(_), do: false

  defp valid_nsid?(nsid) do
    byte_size(nsid) <= 317 and
      length(String.split(nsid, ".")) >= 3 and
      Regex.match?(@regex, nsid)
  end
end
