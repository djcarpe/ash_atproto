defmodule AshAtproto.Jetstream.Client do
  @moduledoc """
  WebSocket client for the Bluesky Jetstream service.

  Connects to a Jetstream endpoint and dispatches normalised events to
  registered tap modules. Reconnects automatically on disconnect.

  **Requires** `{:websockex, "~> 0.4"}` in your `mix.exs` dependencies.

  ## Usage

      {:ok, pid} = AshAtproto.Jetstream.Client.start_link(
        taps: [MyApp.PostTap, MyApp.LikeTap],
        collections: ["app.bsky.feed.post", "app.bsky.feed.like"],
        cursor: nil   # nil = start from now; integer time_us to resume from
      )

      # Inspect live stats
      AshAtproto.Jetstream.Client.stats(pid)
      # => %{received: 42, processed: 38, errors: 4, uptime_seconds: 120}

      # Checkpoint the cursor (for resume after restart)
      cursor = AshAtproto.Jetstream.Client.cursor(pid)

  ## Jetstream endpoints

  - `wss://jetstream1.us-east.bsky.network/subscribe`
  - `wss://jetstream2.us-east.bsky.network/subscribe`
  - `wss://jetstream1.us-west.bsky.network/subscribe`
  - `wss://jetstream2.us-west.bsky.network/subscribe`
  """

  require Logger

  @default_url "wss://jetstream2.us-east.bsky.network/subscribe"

  if Code.ensure_loaded?(WebSockex) do
    use WebSockex

    # ----------------------------------------------------------------
    # Public API

    @doc "Start a linked Jetstream client process."
    @spec start_link(keyword()) :: {:ok, pid()} | {:error, term()}
    def start_link(opts) do
      taps = Keyword.get(opts, :taps, [])
      collections = Keyword.get(opts, :collections, aggregate_collections(taps))
      cursor = Keyword.get(opts, :cursor)
      base_url = Keyword.get(opts, :url, @default_url)
      url = build_url(base_url, collections, cursor)

      state = %{
        taps: taps,
        cursor: cursor,
        started_at: System.monotonic_time(:second),
        stats: %{received: 0, processed: 0, errors: 0}
      }

      extra_opts = [handle_initial_conn_failure: true, async: false]
      extra_opts = if name = Keyword.get(opts, :name), do: [{:name, name} | extra_opts], else: extra_opts

      WebSockex.start_link(url, __MODULE__, state, extra_opts)
    end

    @doc "Get live stats from a running client."
    def stats(pid) do
      ref = make_ref()
      WebSockex.cast(pid, {:get_stats, self(), ref})

      receive do
        {:jetstream_stats, ^ref, stats} -> stats
      after
        5_000 -> {:error, :timeout}
      end
    end

    @doc "Get the latest cursor value (for persisting between restarts)."
    def cursor(pid) do
      ref = make_ref()
      WebSockex.cast(pid, {:get_cursor, self(), ref})

      receive do
        {:jetstream_cursor, ^ref, cursor} -> cursor
      after
        5_000 -> {:error, :timeout}
      end
    end

    # ----------------------------------------------------------------
    # WebSockex callbacks

    @impl WebSockex
    def handle_frame({:text, data}, state) do
      state = update_in(state, [:stats, :received], &(&1 + 1))

      state =
        case AshAtproto.Jetstream.Event.from_json(data) do
          {:ok, event} ->
            cursor = event.time_us || state.cursor
            dispatch_to_taps(event, state.taps)

            state
            |> Map.put(:cursor, cursor)
            |> update_in([:stats, :processed], &(&1 + 1))

          {:error, _} ->
            update_in(state, [:stats, :errors], &(&1 + 1))
        end

      {:ok, state}
    end

    def handle_frame(_frame, state), do: {:ok, state}

    @impl WebSockex
    def handle_cast({:get_stats, caller, ref}, state) do
      uptime = System.monotonic_time(:second) - state.started_at
      send(caller, {:jetstream_stats, ref, Map.put(state.stats, :uptime_seconds, uptime)})
      {:ok, state}
    end

    def handle_cast({:get_cursor, caller, ref}, state) do
      send(caller, {:jetstream_cursor, ref, state.cursor})
      {:ok, state}
    end

    @impl WebSockex
    def handle_disconnect(%{reason: reason}, state) do
      Logger.info("Jetstream disconnected (#{inspect(reason)}), reconnecting...")
      {:reconnect, state}
    end

    @impl WebSockex
    def handle_connect(_conn, state) do
      Logger.info("Jetstream connected")
      {:ok, state}
    end

    # ----------------------------------------------------------------
    # Private helpers

    defp dispatch_to_taps(event, taps) do
      Enum.each(taps, fn tap ->
        if AshAtproto.Jetstream.Tap.wants?(tap, event) do
          AshAtproto.Jetstream.Tap.dispatch(tap, event)
        end
      end)
    end

    defp aggregate_collections(taps) do
      taps
      |> Enum.flat_map(fn tap ->
        if function_exported?(tap, :collections, 0), do: tap.collections(), else: []
      end)
      |> Enum.uniq()
    end

    defp build_url(base, collections, cursor) do
      params =
        Enum.map(collections, &{"wantedCollections", &1}) ++
          if(cursor, do: [{"cursor", to_string(cursor)}], else: [])

      if params == [], do: base, else: "#{base}?#{URI.encode_query(params)}"
    end
  else
    @doc false
    def start_link(_opts) do
      {:error, "AshAtproto.Jetstream requires {:websockex, \"~> 0.4\"} in your mix.exs deps"}
    end

    @doc false
    def stats(_pid), do: {:error, :websockex_not_available}

    @doc false
    def cursor(_pid), do: {:error, :websockex_not_available}
  end
end
