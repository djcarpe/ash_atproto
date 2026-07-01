defmodule AshAtproto.Resource.Transformers.AddAtprotoAttributes do
  @moduledoc false

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer
  alias AshAtproto.Resource.Property

  @impl true
  def after?(AshAtproto.Resource.Transformers.ValidateNsid), do: true
  def after?(_), do: false

  @impl true
  # Must run before Ash caches the primary key and attribute maps
  def before?(Ash.Resource.Transformers.CachePrimaryKey), do: true
  def before?(Ash.Resource.Transformers.AttributesByName), do: true
  def before?(AshAtproto.Resource.Transformers.AddRepoActions), do: true
  def before?(_), do: false

  @impl true
  def transform(dsl_state) do
    nsid = Transformer.get_option(dsl_state, [:atproto], :nsid)
    key_type = Transformer.get_option(dsl_state, [:atproto], :key_type, :tid)
    properties = Transformer.get_entities(dsl_state, [:atproto])

    with {:ok, dsl_state} <- maybe_add_rkey(dsl_state, key_type),
         {:ok, dsl_state} <- maybe_add_atproto_type(dsl_state, nsid),
         {:ok, dsl_state} <- maybe_add_cid(dsl_state),
         {:ok, dsl_state} <- add_property_attributes(dsl_state, properties) do
      {:ok, dsl_state}
    end
  end

  # --------------------------------------------------------------------------
  # Standard atproto attributes

  defp maybe_add_rkey(dsl_state, key_type) do
    if attribute_exists?(dsl_state, :rkey) do
      {:ok, dsl_state}
    else
      with {:ok, attr} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute,
               name: :rkey,
               type: AshAtproto.Types.Tid,
               allow_nil?: false,
               primary_key?: true,
               writable?: key_type in [:tid, :any, :literal],
               description:
                 "Record key (rkey) — uniquely identifies this record within its collection"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:attributes], attr)}
      end
    end
  end

  defp maybe_add_atproto_type(dsl_state, nsid) do
    if attribute_exists?(dsl_state, :atproto_type) do
      {:ok, dsl_state}
    else
      with {:ok, attr} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute,
               name: :atproto_type,
               type: AshAtproto.Types.Nsid,
               allow_nil?: false,
               writable?: false,
               default: nsid,
               description:
                 "AT Protocol type identifier (NSID). Serialized as `$type` in JSON/CBOR."
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:attributes], attr)}
      end
    end
  end

  defp maybe_add_cid(dsl_state) do
    if attribute_exists?(dsl_state, :cid) do
      {:ok, dsl_state}
    else
      with {:ok, attr} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute,
               name: :cid,
               type: AshAtproto.Types.Cid,
               allow_nil?: true,
               writable?: false,
               description: "Content Identifier (CID) of this record's DAG-CBOR encoding"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:attributes], attr)}
      end
    end
  end

  # --------------------------------------------------------------------------
  # Property-derived attributes

  defp add_property_attributes(dsl_state, properties) do
    Enum.reduce_while(properties, {:ok, dsl_state}, fn %Property{} = prop, {:ok, acc} ->
      if attribute_exists?(acc, prop.name) do
        {:cont, {:ok, acc}}
      else
        case build_attribute(acc, prop) do
          {:ok, new_state} -> {:cont, {:ok, new_state}}
          {:error, _} = err -> {:halt, err}
        end
      end
    end)
  end

  defp build_attribute(dsl_state, %Property{} = prop) do
    ash_type = Property.ash_type(prop)
    constraints = Property.ash_constraints(prop)

    opts =
      [name: prop.name, type: ash_type, allow_nil?: not prop.required]
      |> put_if(not is_nil(prop.description), :description, prop.description)
      |> put_if(constraints != [], :constraints, constraints)

    with {:ok, attr} <- Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute, opts) do
      {:ok, Transformer.add_entity(dsl_state, [:attributes], attr)}
    end
  end

  # --------------------------------------------------------------------------
  # Helpers

  defp attribute_exists?(dsl_state, name) do
    dsl_state
    |> Transformer.get_entities([:attributes])
    |> Enum.any?(&(&1.name == name))
  end

  defp put_if(kw, true, key, value), do: Keyword.put(kw, key, value)
  defp put_if(kw, false, _key, _value), do: kw
end
