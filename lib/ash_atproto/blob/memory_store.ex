defmodule AshAtproto.Blob.MemoryStore do
  @moduledoc """
  ETS-backed in-memory blob store for development and testing.

  Blobs are stored in an ETS table keyed by CID. Data is lost when the
  process stops. For production, implement `AshAtproto.Blob.Store` with
  a persistent backend (S3, filesystem, etc.).

  ## Usage

      # In your supervisor
      children = [
        {AshAtproto.Blob.MemoryStore, name: :blob_store}
      ]

      # Direct use
      {:ok, pid} = AshAtproto.Blob.MemoryStore.start_link()
      :ok = AshAtproto.Blob.MemoryStore.put(pid, cid, data, "image/jpeg")
      {:ok, {data, "image/jpeg"}} = AshAtproto.Blob.MemoryStore.get(pid, cid)
  """

  @behaviour AshAtproto.Blob.Store

  use GenServer

  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @impl GenServer
  def init(_opts) do
    table = :ets.new(:ash_atproto_blobs, [:named_table, :set, :public, read_concurrency: true])
    {:ok, %{table: table}}
  end

  # ----------------------------------------------------------------
  # AshAtproto.Blob.Store callbacks

  @impl AshAtproto.Blob.Store
  def put(cid, data, mime_type) when is_binary(data) do
    GenServer.call(__MODULE__, {:put, cid, data, mime_type})
  end

  @impl AshAtproto.Blob.Store
  def get(cid) do
    case :ets.lookup(table_name(), cid) do
      [{^cid, data, mime_type}] -> {:ok, {data, mime_type}}
      [] -> {:error, :not_found}
    end
  end

  @impl AshAtproto.Blob.Store
  def delete(cid) do
    GenServer.call(__MODULE__, {:delete, cid})
  end

  @impl AshAtproto.Blob.Store
  def list(opts \\ []) do
    mime_filter = Keyword.get(opts, :mime_type)

    results =
      :ets.tab2list(table_name())
      |> Enum.filter(fn {_cid, _data, mime} ->
        is_nil(mime_filter) or String.starts_with?(mime, mime_filter)
      end)
      |> Enum.map(fn {cid, _data, _mime} -> cid end)

    {:ok, results}
  end

  @doc "Return the total number of blobs stored."
  @spec count() :: non_neg_integer()
  def count, do: :ets.info(table_name(), :size)

  @doc "Compute the CID for data and store it, returning the CID."
  @spec store(binary(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def store(data, mime_type) when is_binary(data) do
    cid = AshAtproto.Blob.Store.cid_for(data)

    case put(cid, data, mime_type) do
      :ok -> {:ok, cid}
      err -> err
    end
  end

  # ----------------------------------------------------------------
  # GenServer callbacks

  @impl GenServer
  def handle_call({:put, cid, data, mime_type}, _from, %{table: table} = state) do
    :ets.insert(table, {cid, data, mime_type})
    {:reply, :ok, state}
  end

  def handle_call({:delete, cid}, _from, %{table: table} = state) do
    :ets.delete(table, cid)
    {:reply, :ok, state}
  end

  defp table_name do
    # Look up the table via the GenServer's state when called from the process,
    # or use ETS named lookup from outside.
    case :ets.info(:ash_atproto_blobs) do
      :undefined -> raise "AshAtproto.Blob.MemoryStore is not running"
      _ -> :ash_atproto_blobs
    end
  end
end
