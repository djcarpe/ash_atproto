defmodule AshAtproto.Auth.Plug do
  @moduledoc """
  Plug that validates AT Protocol Bearer tokens (ES256 JWTs).

  On success, sets:
  - `conn.assigns.current_did`  — the authenticated DID (from `sub` claim)
  - `conn.assigns.atproto_jwt`  — the full claims map

  On failure with `require_auth: true` (default), returns a 401 XRPC error response.

  ## Usage

      # In your plug pipeline (before AshAtproto.Plug)
      plug AshAtproto.Auth.Plug,
        public_key: keypair.public,
        require_auth: false   # optional routes; sets current_did to nil on missing token
  """

  import Plug.Conn

  def init(opts) do
    %{
      public_key: Keyword.fetch!(opts, :public_key),
      require_auth: Keyword.get(opts, :require_auth, true)
    }
  end

  def call(conn, %{public_key: public_key, require_auth: require_auth}) do
    case extract_bearer(conn) do
      {:ok, token} ->
        case AshAtproto.JWT.verify(token, public_key) do
          {:ok, %{"sub" => did} = claims} ->
            conn
            |> assign(:current_did, did)
            |> assign(:atproto_jwt, claims)

          {:error, :expired} ->
            auth_error(conn, 401, "ExpiredToken", "Token has expired", require_auth)

          {:error, _} ->
            auth_error(conn, 401, "InvalidToken", "Token signature is invalid", require_auth)
        end

      :no_token when require_auth ->
        auth_error(conn, 401, "AuthRequired", "Authorization header required", true)

      :no_token ->
        conn
        |> assign(:current_did, nil)
        |> assign(:atproto_jwt, nil)
    end
  end

  defp extract_bearer(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] -> {:ok, String.trim(token)}
      _ -> :no_token
    end
  end

  defp auth_error(conn, status, code, message, true) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(%{"error" => code, "message" => message}))
    |> halt()
  end

  defp auth_error(conn, _status, _code, _message, false) do
    conn
    |> assign(:current_did, nil)
    |> assign(:atproto_jwt, nil)
  end
end
