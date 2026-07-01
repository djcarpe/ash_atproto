defmodule AshAtproto.Repo.MST do
  @moduledoc """
  Merkle Search Tree for AT Protocol repository structure.

  The AT Protocol repository stores records in an MST where:
  - Keys are "collection/rkey" strings (e.g. "app.bsky.feed.post/3kv5cqjkfkk26")
  - Values are CID strings pointing to the serialized record
  - Each key's "layer" is the number of leading zero bits in SHA-256(key)
  - The tree structure is deterministic — same data always produces the same root CID

  ## Usage

      tree = AshAtproto.Repo.MST.new()
      tree = AshAtproto.Repo.MST.put(tree, "app.bsky.feed.post/abc123", cid)
      tree = AshAtproto.Repo.MST.put(tree, "app.bsky.graph.follow/def456", cid2)
      root = AshAtproto.Repo.MST.root_cid(tree)
      {:ok, ^cid} = AshAtproto.Repo.MST.get(tree, "app.bsky.feed.post/abc123")
  """

  defstruct entries: []

  @type entry :: %{key: String.t(), cid: String.t(), layer: non_neg_integer()}
  @type t :: %__MODULE__{entries: [entry()]}

  @doc "Create an empty MST."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "Insert or update a key→CID mapping. Keys are kept sorted."
  @spec put(t(), String.t(), String.t()) :: t()
  def put(%__MODULE__{entries: entries} = tree, key, cid)
      when is_binary(key) and is_binary(cid) do
    entry = %{key: key, cid: cid, layer: key_layer(key)}
    new_entries = entries |> Enum.reject(&(&1.key == key)) |> Enum.concat([entry]) |> Enum.sort_by(& &1.key)
    %{tree | entries: new_entries}
  end

  @doc "Remove a key from the tree."
  @spec delete(t(), String.t()) :: t()
  def delete(%__MODULE__{entries: entries} = tree, key) do
    %{tree | entries: Enum.reject(entries, &(&1.key == key))}
  end

  @doc "Get the CID for a key."
  @spec get(t(), String.t()) :: {:ok, String.t()} | {:error, :not_found}
  def get(%__MODULE__{entries: entries}, key) do
    case Enum.find(entries, &(&1.key == key)) do
      %{cid: cid} -> {:ok, cid}
      nil -> {:error, :not_found}
    end
  end

  @doc "Return all entries sorted by key."
  @spec list(t()) :: [entry()]
  def list(%__MODULE__{entries: entries}), do: entries

  @doc "Return the count of entries."
  @spec size(t()) :: non_neg_integer()
  def size(%__MODULE__{entries: entries}), do: length(entries)

  @doc """
  Compute the root CID of the tree.

  The root CID is derived from the sorted list of key=cid pairs. Adding,
  updating, or removing any entry changes the root — this is the content-
  addressed commitment to the whole repository state.
  """
  @spec root_cid(t()) :: String.t()
  def root_cid(%__MODULE__{entries: []}), do: AshAtproto.CID.compute("empty-mst")

  def root_cid(%__MODULE__{entries: entries}) do
    serialized =
      entries
      |> Enum.map_join("\n", &"#{&1.key}=#{&1.cid}")

    AshAtproto.CID.compute(serialized)
  end

  @doc """
  Compute the "layer" of a key — the number of leading zero bits in SHA-256(key).

  Layer 0 has 0 leading zeros (most keys), layer 1 has 1 leading zero, etc.
  Higher-layer keys appear at higher levels in the Merkle tree.
  """
  @spec key_layer(String.t()) :: non_neg_integer()
  def key_layer(key) when is_binary(key) do
    :crypto.hash(:sha256, key) |> count_leading_zero_bits()
  end

  @doc "List all keys at a given layer or above."
  @spec keys_at_layer(t(), non_neg_integer()) :: [String.t()]
  def keys_at_layer(%__MODULE__{entries: entries}, min_layer) do
    entries
    |> Enum.filter(&(&1.layer >= min_layer))
    |> Enum.map(& &1.key)
  end

  @doc "Compute a diff between two MSTs. Returns `{added, removed, updated}` key lists."
  @spec diff(t(), t()) :: %{added: [String.t()], removed: [String.t()], updated: [String.t()]}
  def diff(%__MODULE__{entries: old_entries}, %__MODULE__{entries: new_entries}) do
    old_map = Map.new(old_entries, &{&1.key, &1.cid})
    new_map = Map.new(new_entries, &{&1.key, &1.cid})

    added = Map.keys(new_map) -- Map.keys(old_map)
    removed = Map.keys(old_map) -- Map.keys(new_map)

    updated =
      (Map.keys(new_map) -- added)
      |> Enum.filter(&(Map.get(old_map, &1) != Map.get(new_map, &1)))

    %{added: added, removed: removed, updated: updated}
  end

  defp count_leading_zero_bits(<<0::1, rest::bitstring>>), do: 1 + count_leading_zero_bits(rest)
  defp count_leading_zero_bits(_), do: 0
end
