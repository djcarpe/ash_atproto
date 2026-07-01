defmodule AshAtproto.Resource.Verifiers.VerifyAtprotoConfig do
  @moduledoc false

  use Spark.Dsl.Verifier

  alias AshAtproto.Resource.{Info, Property}

  @impl true
  def verify(dsl_state) do
    module = Spark.Dsl.Verifier.get_persisted(dsl_state, :module)
    nsid = Info.nsid(dsl_state)
    key_type = Info.key_type(dsl_state)
    properties = Info.properties(dsl_state)

    with :ok <- verify_nsid(nsid, module),
         :ok <- verify_key_type(key_type, module),
         :ok <- verify_properties(properties, module) do
      :ok
    end
  end

  defp verify_nsid(nil, module) do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :nsid],
      message: "`nsid` is required"
  end

  defp verify_nsid(_, _), do: :ok

  defp verify_key_type(key_type, _module) when key_type in [:tid, :literal, :any, :none], do: :ok

  defp verify_key_type(key_type, module) do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :key_type],
      message:
        "Invalid key_type #{inspect(key_type)}. Must be :tid, :literal, :any, or :none."
  end

  defp verify_properties(properties, module) do
    Enum.each(properties, fn %Property{} = prop ->
      verify_property(prop, module)
    end)

    :ok
  end

  defp verify_property(%Property{type: :ref, ref: nil}, module) do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :property],
      message: "A property with type `:ref` must specify the `ref` option (e.g. `ref \"app.bsky.feed.post#reply\"`)"
  end

  defp verify_property(%Property{type: :union, refs: refs}, module)
       when is_nil(refs) or refs == [] do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :property],
      message: "A property with type `:union` must specify at least one entry in `refs`"
  end

  defp verify_property(%Property{type: :array, items: nil}, module) do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :property],
      message:
        "A property with type `:array` must specify `items` " <>
          "(e.g. `items :string` or `items {:ref, \"app.bsky.richtext.facet\"}`)"
  end

  defp verify_property(%Property{type: :string, min_length: min, max_length: max}, module)
       when not is_nil(min) and not is_nil(max) and min > max do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :property],
      message: "`min_length` (#{min}) must be ≤ `max_length` (#{max})"
  end

  defp verify_property(%Property{type: :integer, minimum: min, maximum: max}, module)
       when not is_nil(min) and not is_nil(max) and min > max do
    raise Spark.Error.DslError,
      module: module,
      path: [:atproto, :property],
      message: "`minimum` (#{min}) must be ≤ `maximum` (#{max})"
  end

  defp verify_property(_, _), do: :ok
end
