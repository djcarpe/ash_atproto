defmodule AshAtproto.Resource.Transformers.ValidateNsid do
  @moduledoc false

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def before?(AshAtproto.Resource.Transformers.AddAtprotoAttributes), do: true
  def before?(AshAtproto.Resource.Transformers.AddRepoActions), do: true
  def before?(_), do: false

  @impl true
  def transform(dsl_state) do
    nsid = Transformer.get_option(dsl_state, [:atproto], :nsid)

    cond do
      is_nil(nsid) ->
        {:error,
         Spark.Error.DslError.exception(
           path: [:atproto, :nsid],
           message: "`nsid` is required for AshAtproto.Resource"
         )}

      not valid_nsid?(nsid) ->
        {:error,
         Spark.Error.DslError.exception(
           path: [:atproto, :nsid],
           message: """
           Invalid NSID: #{inspect(nsid)}

           NSIDs must satisfy all of the following (AT Protocol spec):
             • At least three dot-separated segments
             • Total length ≤ 317 characters
             • Each segment contains only [a-zA-Z0-9-]
             • No segment starts or ends with a hyphen
             • Last segment (the name) starts with [a-zA-Z]

           Examples of valid NSIDs:
             app.bsky.feed.post
             com.atproto.repo.createRecord
             io.example.status
           """
         )}

      true ->
        {:ok, dsl_state}
    end
  end

  # Per https://atproto.com/specs/nsid
  # Authority: 1-3 dot-separated labels, each [a-zA-Z0-9-], no leading/trailing hyphen
  # Name: one or more segments after the authority, each [a-zA-Z][a-zA-Z0-9]*
  # Last segment must start with a letter (not a digit)
  @nsid_regex ~r/
    ^
    [a-zA-Z]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?   # first authority label
    (\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+  # subsequent authority labels
    (\.[a-zA-Z][a-zA-Z0-9]*)                     # at least one name segment
    $
  /x

  defp valid_nsid?(nsid) when is_binary(nsid) do
    segments = String.split(nsid, ".")
    byte_size(nsid) <= 317 and length(segments) >= 3 and Regex.match?(@nsid_regex, nsid)
  end

  defp valid_nsid?(_), do: false
end
