defmodule AshAtproto.Blob.Store do
  @moduledoc """
  Behaviour for AT Protocol blob storage backends.

  A blob store manages binary uploads (images, videos, files) that are
  referenced from AT Protocol records via `BlobRef` values.

  ## Built-in implementations

  - `AshAtproto.Blob.MemoryStore` — ETS-backed, survives as long as the process
  - (planned) `AshAtproto.Blob.FileStore` — persists blobs to the filesystem

  ## Implementing a custom store

      defmodule MyApp.S3BlobStore do
        @behaviour AshAtproto.Blob.Store

        @impl true
        def put(cid, data, mime_type) do
          ExAws.S3.put_object("my-bucket", cid, data, content_type: mime_type)
          |> ExAws.request()
          |> case do
            {:ok, _} -> :ok
            {:error, reason} -> {:error, reason}
          end
        end

        @impl true
        def get(cid) do
          case ExAws.S3.get_object("my-bucket", cid) |> ExAws.request() do
            {:ok, %{body: data, headers: headers}} ->
              mime = Enum.find_value(headers, "application/octet-stream", fn
                {"Content-Type", v} -> v; _ -> nil
              end)
              {:ok, {data, mime}}
            {:error, {:http_error, 404, _}} -> {:error, :not_found}
            {:error, reason} -> {:error, reason}
          end
        end

        @impl true
        def delete(cid) do
          ExAws.S3.delete_object("my-bucket", cid) |> ExAws.request()
          :ok
        end

        @impl true
        def list(opts \\ []) do
          # ... implement listing
        end
      end
  """

  @doc "Store a blob. The CID is the content-addressed key."
  @callback put(cid :: String.t(), data :: binary(), mime_type :: String.t()) ::
              :ok | {:error, term()}

  @doc "Retrieve a blob by CID. Returns `{data, mime_type}` on success."
  @callback get(cid :: String.t()) ::
              {:ok, {binary(), String.t()}} | {:error, :not_found | term()}

  @doc "Delete a blob by CID."
  @callback delete(cid :: String.t()) :: :ok | {:error, term()}

  @doc "List stored CIDs, optionally filtered by mime_type prefix."
  @callback list(opts :: keyword()) :: {:ok, [String.t()]} | {:error, term()}

  @optional_callbacks [list: 1]

  @doc "Compute the CID for a blob's raw bytes."
  @spec cid_for(binary()) :: String.t()
  def cid_for(data) when is_binary(data) do
    AshAtproto.CID.compute(data)
  end

  @doc "Build a BlobRef map for use in AT Protocol records."
  @spec build_blob_ref(String.t(), String.t(), non_neg_integer()) :: map()
  def build_blob_ref(cid, mime_type, size) do
    %{
      "$type" => "blob",
      "ref" => %{"$link" => cid},
      "mimeType" => mime_type,
      "size" => size
    }
  end
end
