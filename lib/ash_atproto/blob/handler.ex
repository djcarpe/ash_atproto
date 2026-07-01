defmodule AshAtproto.Blob.Handler do
  @moduledoc """
  XRPC handler for `com.atproto.repo.uploadBlob`.

  Accepts raw binary uploads, computes the CID, stores the blob, and
  returns a BlobRef that can be embedded in AT Protocol records.

  Mount this via `AshAtproto.Plug` by passing a `:blob_store` option:

      plug AshAtproto.Plug,
        domain: MyApp.Social,
        blob_store: AshAtproto.Blob.MemoryStore

  The Plug routes `POST /xrpc/com.atproto.repo.uploadBlob` here automatically
  when a blob store is configured.

  ## XRPC request

      POST /xrpc/com.atproto.repo.uploadBlob
      Content-Type: image/jpeg
      Authorization: Bearer <token>
      <binary body>

  ## Response

      {
        "blob": {
          "$type": "blob",
          "ref": {"$link": "bafyrei..."},
          "mimeType": "image/jpeg",
          "size": 204800
        }
      }
  """

  import Plug.Conn

  @max_blob_size 5 * 1024 * 1024  # 5 MB default limit

  @doc "Handle an uploadBlob XRPC request."
  def handle(conn, blob_store, opts \\ []) do
    max_size = Keyword.get(opts, :max_size, @max_blob_size)

    # If AshAtproto.Plug already read the body (which it does before routing),
    # reuse the stored raw bytes rather than re-reading an exhausted stream.
    {body, conn} =
      case conn.assigns[:raw_body] do
        raw when is_binary(raw) ->
          {raw, conn}

        nil ->
          case read_body(conn, length: max_size + 1) do
            {:ok, b, c} -> {b, c}
            _ -> {nil, conn}
          end
      end

    cond do
      is_nil(body) ->
        xrpc_error(conn, 400, "InvalidBlob", "Failed to read blob body")

      byte_size(body) > max_size ->
        xrpc_error(conn, 400, "BlobTooLarge", "Blob exceeds maximum size of #{max_size} bytes")

      true ->
        mime_type = get_content_type(conn)
        cid = AshAtproto.Blob.Store.cid_for(body)

        case blob_store.put(cid, body, mime_type) do
          :ok ->
            blob_ref = AshAtproto.Blob.Store.build_blob_ref(cid, mime_type, byte_size(body))
            send_json(conn, 200, %{"blob" => blob_ref})

          {:error, reason} ->
            xrpc_error(conn, 500, "UploadFailed", "Blob storage failed: #{inspect(reason)}")
        end
    end
  end

  defp get_content_type(conn) do
    case get_req_header(conn, "content-type") do
      [ct | _] -> ct |> String.split(";") |> hd() |> String.trim()
      [] -> "application/octet-stream"
    end
  end

  defp send_json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
    |> halt()
  end

  defp xrpc_error(conn, status, code, message) do
    send_json(conn, status, %{"error" => code, "message" => message})
  end
end
