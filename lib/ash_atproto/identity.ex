defmodule AshAtproto.Identity do
  @moduledoc """
  DID document resolution and identity utilities for AT Protocol.

  Supports did:plc (via a PLC directory) and did:web (via HTTPS well-known).
  Requires `{:req, "~> 0.5"}` in your application's dependencies.

  ## Examples

      {:ok, doc} = AshAtproto.Identity.resolve("did:plc:ewvi7nxzyoun6zhhandbv25d")
      {:ok, doc} = AshAtproto.Identity.resolve("did:web:bsky.social")

      # Build a DID document for your own PDS
      doc = AshAtproto.Identity.build_did_doc("did:web:my.pds.example",
        handle: "my.pds.example",
        service_endpoint: "https://my.pds.example",
        signing_key_did: keypair.did_key
      )
  """

  @plc_directory "https://plc.directory"

  @doc """
  Resolve a DID to its DID document.

  Options:
  - `:plc_directory` — override the PLC directory URL (default: #{@plc_directory})
  """
  @spec resolve(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def resolve(did, opts \\ [])

  def resolve("did:plc:" <> _ = did, opts) do
    base = Keyword.get(opts, :plc_directory, @plc_directory)
    do_get("#{base}/#{did}")
  end

  def resolve("did:web:" <> host_path, _opts) do
    {host, path} =
      case String.split(host_path, ":", parts: 2) do
        [host] -> {host, "/.well-known/did.json"}
        [host, path] -> {host, "/" <> String.replace(path, ":", "/") <> "/did.json"}
      end

    do_get("https://#{host}#{path}")
  end

  def resolve(did, _opts), do: {:error, {:unsupported_did_method, did}}

  @doc "Resolve a handle to a DID using a PDS's resolveHandle XRPC endpoint."
  @spec resolve_handle(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def resolve_handle(handle, pds_url) do
    url = "#{pds_url}/xrpc/com.atproto.identity.resolveHandle?handle=#{URI.encode(handle)}"

    case do_get(url) do
      {:ok, %{"did" => did}} -> {:ok, did}
      {:ok, _} -> {:error, :missing_did_in_response}
      err -> err
    end
  end

  @doc """
  Extract the PDS service endpoint URL from a DID document.
  Returns `nil` if no AtprotoPersonalDataServer service is declared.
  """
  @spec pds_endpoint(map()) :: String.t() | nil
  def pds_endpoint(%{"service" => services}) when is_list(services) do
    Enum.find_value(services, fn
      %{"type" => "AtprotoPersonalDataServer", "serviceEndpoint" => url} -> url
      _ -> nil
    end)
  end

  def pds_endpoint(_), do: nil

  @doc "Extract all `alsoKnownAs` handles from a DID document."
  @spec handles(map()) :: [String.t()]
  def handles(%{"alsoKnownAs" => aliases}) when is_list(aliases) do
    aliases
    |> Enum.filter(&String.starts_with?(&1, "at://"))
    |> Enum.map(&String.replace_prefix(&1, "at://", ""))
  end

  def handles(_), do: []

  @doc "Build a minimal DID document map suitable for a PDS well-known endpoint."
  @spec build_did_doc(String.t(), keyword()) :: map()
  def build_did_doc(did, opts \\ []) do
    handle = Keyword.get(opts, :handle)
    service_endpoint = Keyword.get(opts, :service_endpoint, "https://example.com")
    signing_key_did = Keyword.get(opts, :signing_key_did)

    doc = %{
      "@context" => [
        "https://www.w3.org/ns/did/v1",
        "https://w3id.org/security/suites/secp256k1-2019/v1"
      ],
      "id" => did,
      "service" => [
        %{
          "id" => "#atproto_pds",
          "type" => "AtprotoPersonalDataServer",
          "serviceEndpoint" => service_endpoint
        }
      ]
    }

    doc = if handle, do: Map.put(doc, "alsoKnownAs", ["at://#{handle}"]), else: doc

    if signing_key_did do
      Map.put(doc, "verificationMethod", [
        %{
          "id" => "#{did}#atproto",
          "type" => "EcdsaSecp256r1VerificationKey2019",
          "controller" => did,
          "publicKeyMultibase" => String.replace_prefix(signing_key_did, "did:key:", "")
        }
      ])
    else
      doc
    end
  end

  defp do_get(url) do
    unless Code.ensure_loaded?(Req) do
      raise "AshAtproto.Identity requires {:req, \"~> 0.5\"} in your deps"
    end

    case Req.get(url, decode_body: true, receive_timeout: 5_000) do
      {:ok, %Req.Response{status: 200, body: body}} -> {:ok, body}
      {:ok, %Req.Response{status: 404}} -> {:error, :not_found}
      {:ok, %Req.Response{status: status}} -> {:error, {:http_error, status}}
      {:error, reason} -> {:error, {:network_error, reason}}
    end
  end
end
