defmodule AshAtproto.Resource.Transformers.AddRepoActions do
  @moduledoc false

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def after?(AshAtproto.Resource.Transformers.AddAtprotoAttributes), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl_state) do
    if Transformer.get_option(dsl_state, [:atproto], :add_repo_actions?, true) do
      key_type = Transformer.get_option(dsl_state, [:atproto], :key_type, :tid)

      with {:ok, dsl_state} <- maybe_add_resource_changes(dsl_state, key_type),
           {:ok, dsl_state} <- maybe_add_create(dsl_state),
           {:ok, dsl_state} <- maybe_add_get_record(dsl_state),
           {:ok, dsl_state} <- maybe_add_list_records(dsl_state),
           {:ok, dsl_state} <- maybe_add_put_record(dsl_state),
           {:ok, dsl_state} <- maybe_add_delete_record(dsl_state) do
        {:ok, dsl_state}
      end
    else
      {:ok, dsl_state}
    end
  end

  # Add a resource-level change to auto-generate TID rkeys on create
  defp maybe_add_resource_changes(dsl_state, :tid) do
    with {:ok, change} <-
           Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
             change: {AshAtproto.Changes.GenerateTid, []},
             on: [:create]
           ) do
      {:ok, Transformer.add_entity(dsl_state, [:changes], change)}
    end
  end

  defp maybe_add_resource_changes(dsl_state, _key_type), do: {:ok, dsl_state}

  # --------------------------------------------------------------------------
  # Actions — only added if an action with that name doesn't already exist

  defp maybe_add_create(dsl_state) do
    if action_exists?(dsl_state, :create_record) do
      {:ok, dsl_state}
    else
      # Accept all writable attrs except the read-only system ones (:atproto_type, :cid)
      accept = writable_accept(dsl_state, reject: [:atproto_type, :cid])

      with {:ok, action} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:actions], :create,
               name: :create_record,
               primary?: not has_primary_action?(dsl_state, :create),
               accept: accept,
               description:
                 "Creates a new record in the repository (com.atproto.repo.createRecord)"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:actions], action)}
      end
    end
  end

  defp maybe_add_get_record(dsl_state) do
    if action_exists?(dsl_state, :get_record) do
      {:ok, dsl_state}
    else
      with {:ok, action} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:actions], :read,
               name: :get_record,
               primary?: not has_primary_action?(dsl_state, :read),
               description:
                 "Fetches a single record by rkey (com.atproto.repo.getRecord)"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:actions], action)}
      end
    end
  end

  defp maybe_add_list_records(dsl_state) do
    if action_exists?(dsl_state, :list_records) do
      {:ok, dsl_state}
    else
      with {:ok, action} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:actions], :read,
               name: :list_records,
               primary?: false,
               description:
                 "Lists records in a collection with optional cursor pagination " <>
                   "(com.atproto.repo.listRecords)"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:actions], action)}
      end
    end
  end

  defp maybe_add_put_record(dsl_state) do
    if action_exists?(dsl_state, :put_record) do
      {:ok, dsl_state}
    else
      # Don't include :rkey on update (you don't change the primary key)
      accept = writable_accept(dsl_state, reject: [:atproto_type, :cid, :rkey])

      with {:ok, action} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:actions], :update,
               name: :put_record,
               primary?: not has_primary_action?(dsl_state, :update),
               accept: accept,
               description:
                 "Writes (upserts) a record at a given rkey (com.atproto.repo.putRecord)"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:actions], action)}
      end
    end
  end

  defp maybe_add_delete_record(dsl_state) do
    if action_exists?(dsl_state, :delete_record) do
      {:ok, dsl_state}
    else
      with {:ok, action} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:actions], :destroy,
               name: :delete_record,
               primary?: not has_primary_action?(dsl_state, :destroy),
               description:
                 "Deletes a record by rkey (com.atproto.repo.deleteRecord)"
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:actions], action)}
      end
    end
  end

  # --------------------------------------------------------------------------

  # Returns names of all writable attributes in dsl_state, minus the reject list.
  defp writable_accept(dsl_state, opts) do
    reject = Keyword.get(opts, :reject, [])

    dsl_state
    |> Transformer.get_entities([:attributes])
    |> Enum.filter(&Map.get(&1, :writable?, true))
    |> Enum.map(& &1.name)
    |> Enum.reject(&(&1 in reject))
  end

  defp action_exists?(dsl_state, name) do
    dsl_state
    |> Transformer.get_entities([:actions])
    |> Enum.any?(&(&1.name == name))
  end

  defp has_primary_action?(dsl_state, type) do
    dsl_state
    |> Transformer.get_entities([:actions])
    |> Enum.any?(&(Map.get(&1, :type) == type and Map.get(&1, :primary?) == true))
  end
end
