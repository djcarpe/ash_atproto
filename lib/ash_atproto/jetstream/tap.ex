defmodule AshAtproto.Jetstream.Tap do
  @moduledoc """
  Behaviour for AT Protocol Jetstream event consumers.

  A "tap" is a module that receives AT Protocol events from the Jetstream
  WebSocket firehose. Implement this behaviour to react to posts, follows,
  likes, or any other collection.

  ## Minimal example

      defmodule MyApp.PostTap do
        @behaviour AshAtproto.Jetstream.Tap

        @impl true
        def collections, do: ["app.bsky.feed.post"]

        @impl true
        def handle_event(%{operation: :create, did: did, record: record}) do
          IO.puts("New post from \#{did}: \#{record["text"]}")
          :ok
        end
        def handle_event(_event), do: :ok
      end

  ## Registration

  Pass tap modules to `AshAtproto.Jetstream.Client`:

      {:ok, _pid} = AshAtproto.Jetstream.Client.start_link(
        taps: [MyApp.PostTap, MyApp.LikeTap],
        collections: ["app.bsky.feed.post", "app.bsky.feed.like"]
      )

  Or supervise them via `AshAtproto.Jetstream.Supervisor`:

      children = [
        {AshAtproto.Jetstream.Supervisor,
          taps: [MyApp.PostTap],
          url: "wss://jetstream2.us-east.bsky.network/subscribe"}
      ]
  """

  @doc """
  Return the NSID collection strings this tap wants to receive.

  An empty list means the tap receives all collections.
  The Jetstream client uses this to build the WebSocket `wantedCollections`
  query param for server-side filtering.
  """
  @callback collections() :: [String.t()]

  @doc """
  Handle an incoming event.

  Return `:ok` on success. Returning `{:error, reason}` or raising will be
  logged but won't crash the Jetstream client process.
  """
  @callback handle_event(AshAtproto.Jetstream.Event.t()) :: :ok | {:error, term()}

  @optional_callbacks [collections: 0]

  @doc "Dispatch an event to a tap module, handling errors gracefully."
  @spec dispatch(module(), AshAtproto.Jetstream.Event.t()) :: :ok | {:error, term()}
  def dispatch(tap_module, %AshAtproto.Jetstream.Event{} = event) do
    try do
      case tap_module.handle_event(event) do
        :ok -> :ok
        {:error, _} = err -> err
        other -> {:error, {:unexpected_return, other}}
      end
    rescue
      e ->
        require Logger
        Logger.error("Tap #{inspect(tap_module)} raised #{Exception.message(e)}")
        {:error, e}
    end
  end

  @doc "Check whether a tap module wants to receive a given event."
  @spec wants?(module(), AshAtproto.Jetstream.Event.t()) :: boolean()
  def wants?(tap_module, %AshAtproto.Jetstream.Event{kind: :commit, collection: collection}) do
    if function_exported?(tap_module, :collections, 0) do
      tap_module.collections() == [] or collection in tap_module.collections()
    else
      true
    end
  end

  def wants?(_tap_module, _event), do: true
end
