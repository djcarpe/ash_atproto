defmodule AshAtproto.Plug.Handler do
  @moduledoc """
  Behaviour for custom XRPC endpoint handlers.

  Implement this in any module you pass to `AshAtproto.Plug` via the
  `handlers:` option to handle custom XRPC query or procedure NSIDs.

  ## Example

      defmodule MyApp.Handlers.GetTimeline do
        @behaviour AshAtproto.Plug.Handler

        @impl true
        def handle(_conn, params, _domain) do
          limit = Map.get(params, "limit", "50") |> String.to_integer()
          # ... fetch timeline posts ...
          {:ok, %{"cursor" => nil, "feed" => []}}
        end
      end

  The return value is either:
  - `{:ok, result_map}` — sends a 200 JSON response with `result_map`
  - `{:error, {status, code, message}}` — sends `status` with AT Protocol error body
  - `{:error, message}` — sends 400 InvalidRequest with the message string
  """

  @doc """
  Handle an XRPC request.

  - `conn` — the current `Plug.Conn` (query params already fetched)
  - `params` — `conn.query_params` for GET queries, `conn.body_params` for POST procedures
  - `domain` — the domain module configured on `AshAtproto.Plug`
  """
  @callback handle(Plug.Conn.t(), map(), module()) ::
              {:ok, map()}
              | {:error, {non_neg_integer(), String.t(), String.t()}}
              | {:error, String.t()}
end
