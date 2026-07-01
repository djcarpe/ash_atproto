defmodule AshAtproto.Jetstream.Supervisor do
  @moduledoc """
  Supervisor for the Jetstream WebSocket client and its tap processes.

  Use this in your application supervisor for a production setup that
  restarts the Jetstream connection on failure.

  ## Application supervisor

      children = [
        AshAtproto.PDS.SessionStore,
        {AshAtproto.Jetstream.Supervisor,
          taps: [MyApp.PostTap, MyApp.LikeTap],
          collections: ["app.bsky.feed.post", "app.bsky.feed.like"],
          cursor_store: MyApp.CursorStore  # optional — module with get/put
        }
      ]

  ## Cursor persistence

  Implement a cursor store to survive restarts without replaying all events:

      defmodule MyApp.CursorStore do
        def get, do: MyApp.Repo.get_cursor()
        def put(cursor), do: MyApp.Repo.save_cursor(cursor)
      end
  """

  use Supervisor

  def start_link(opts) do
    Supervisor.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(opts) do
    cursor_store = Keyword.get(opts, :cursor_store)
    cursor = if cursor_store && function_exported?(cursor_store, :get, 0), do: cursor_store.get(), else: nil

    client_opts =
      opts
      |> Keyword.put(:cursor, cursor)
      |> Keyword.put(:name, AshAtproto.Jetstream.Client)

    children = [
      {AshAtproto.Jetstream.Client, client_opts}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
