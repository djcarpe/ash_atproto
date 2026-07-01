defmodule AshAtproto.PDS.SessionStore do
  @moduledoc """
  ETS-backed session store for AT Protocol PDS access and refresh tokens.

  Manages the full token lifecycle: create, lookup, refresh (rotation), and revoke.
  Start as a child in your application supervisor before mounting `AshAtproto.Plug`.

  ## Usage in application supervisor

      children = [
        AshAtproto.PDS.SessionStore,
        {AshAtproto.Blob.MemoryStore, name: :blob_store},
        {Bandit, plug: MyXrpcServer, port: 4000}
      ]

  ## Token rotation

  Each refresh token is single-use. Calling `refresh/1` invalidates the old
  access + refresh pair and the caller must issue new tokens using the returned DID.
  """

  use GenServer

  @table :ash_atproto_sessions

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(_opts) do
    table =
      :ets.new(@table, [:named_table, :public, :set, read_concurrency: true, write_concurrency: true])

    {:ok, %{table: table}}
  end

  @doc """
  Store a session keyed by access token.

  Stores two ETS entries:
  - `access_token` → `%{did, handle, refresh, created_at}`
  - `"refresh:" <> refresh_token` → access_token  (for rotation lookup)
  """
  @spec put(String.t(), String.t(), String.t() | nil, String.t()) :: :ok
  def put(access_token, did, handle, refresh_token) do
    session = %{
      did: did,
      handle: handle,
      refresh: refresh_token,
      created_at: System.system_time(:second)
    }

    :ets.insert(@table, {access_token, session})
    :ets.insert(@table, {"refresh:" <> refresh_token, access_token})
    :ok
  end

  @doc "Look up a session by access token."
  @spec get(String.t()) :: {:ok, map()} | {:error, :not_found}
  def get(access_token) do
    case :ets.lookup(@table, access_token) do
      [{_, session}] -> {:ok, session}
      [] -> {:error, :not_found}
    end
  end

  @doc "Revoke a session and its associated refresh token."
  @spec delete(String.t()) :: :ok
  def delete(access_token) do
    case get(access_token) do
      {:ok, %{refresh: refresh}} ->
        :ets.delete(@table, access_token)
        :ets.delete(@table, "refresh:" <> refresh)

      _ ->
        :ok
    end

    :ok
  end

  @doc """
  Rotate tokens using a refresh token.

  Invalidates the current access+refresh pair and returns `{:ok, {did, handle}}`
  so the caller can issue fresh tokens.
  """
  @spec refresh(String.t()) :: {:ok, {String.t(), String.t() | nil}} | {:error, :invalid_refresh_token}
  def refresh(refresh_token) do
    case :ets.lookup(@table, "refresh:" <> refresh_token) do
      [{_, old_access}] ->
        case get(old_access) do
          {:ok, %{did: did, handle: handle}} ->
            delete(old_access)
            {:ok, {did, handle}}

          _ ->
            {:error, :invalid_refresh_token}
        end

      [] ->
        {:error, :invalid_refresh_token}
    end
  end

  @doc "List all active sessions (did, handle, created_at)."
  @spec list_sessions() :: [map()]
  def list_sessions do
    :ets.tab2list(@table)
    |> Enum.filter(fn {key, _} -> not String.starts_with?(to_string(key), "refresh:") end)
    |> Enum.map(fn {_token, session} -> session end)
  end

  @doc "Count active sessions."
  @spec session_count() :: non_neg_integer()
  def session_count, do: length(list_sessions())
end
