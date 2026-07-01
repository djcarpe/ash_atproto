defmodule AshAtproto.Domain.Verifiers.VerifyLexiconResources do
  @moduledoc false

  use Spark.Dsl.Verifier

  alias AshAtproto.Domain.Info

  @impl true
  def verify(dsl_state) do
    module = Spark.Dsl.Verifier.get_persisted(dsl_state, :module)

    with :ok <- verify_service_did(dsl_state, module),
         :ok <- verify_xrpc_nsids(dsl_state, module) do
      :ok
    end
  end

  defp verify_service_did(dsl_state, module) do
    case Info.service_did(dsl_state) do
      nil ->
        :ok

      did when is_binary(did) ->
        if valid_did?(did) do
          :ok
        else
          raise Spark.Error.DslError,
            module: module,
            path: [:atproto, :service_did],
            message:
              "Invalid DID format: #{inspect(did)}. " <>
                "Expected `did:method:id`, e.g. `did:web:example.com` or `did:plc:abc123`."
        end
    end
  end

  defp verify_xrpc_nsids(dsl_state, module) do
    endpoints = Info.xrpc_endpoints(dsl_state)

    Enum.each(endpoints, fn endpoint ->
      id = endpoint.id

      unless valid_nsid?(id) do
        raise Spark.Error.DslError,
          module: module,
          path: [:atproto, :xrpc],
          message:
            "Invalid NSID #{inspect(id)} for XRPC endpoint. " <>
              "NSIDs must have at least 3 dot-separated segments, e.g. `app.bsky.feed.getTimeline`."
      end
    end)

    :ok
  end

  @did_regex ~r/^did:[a-z]+:[a-zA-Z0-9._:%-]*[a-zA-Z0-9._-]$/

  defp valid_did?(did) when is_binary(did) do
    Regex.match?(@did_regex, did) and byte_size(did) <= 2048
  end

  defp valid_did?(_), do: false

  @nsid_segments_regex ~r/^[a-zA-Z][a-zA-Z0-9-]*$/
  @nsid_name_regex ~r/^[a-zA-Z][a-zA-Z0-9]*$/

  defp valid_nsid?(nsid) when is_binary(nsid) do
    segments = String.split(nsid, ".")
    name_segment = List.last(segments)
    authority_segments = Enum.drop(segments, -1)

    length(segments) >= 3 and
      byte_size(nsid) <= 317 and
      Enum.all?(authority_segments, &Regex.match?(@nsid_segments_regex, &1)) and
      Regex.match?(@nsid_name_regex, name_segment)
  end

  defp valid_nsid?(_), do: false
end
