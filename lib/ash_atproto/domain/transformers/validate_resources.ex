defmodule AshAtproto.Domain.Transformers.ValidateResources do
  @moduledoc false

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def transform(dsl_state) do
    resource_modules =
      dsl_state
      |> Transformer.get_entities([:resources])
      |> Enum.map(& &1.resource)

    non_atproto =
      Enum.reject(resource_modules, fn mod ->
        is_nil(mod) or not Code.ensure_loaded?(mod) or
          AshAtproto.Resource.Info.atproto_resource?(mod)
      end)

    case non_atproto do
      [] ->
        {:ok, dsl_state}

      modules ->
        names = Enum.map_join(modules, ", ", &inspect/1)

        {:error,
         Spark.Error.DslError.exception(
           path: [:resources],
           message: """
           The following resources in this domain do not have the `AshAtproto.Resource` extension:

             #{names}

           Either add `extensions: [AshAtproto.Resource]` to each resource,
           or remove them from the domain.
           """
         )}
    end
  end
end
