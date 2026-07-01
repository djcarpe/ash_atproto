defmodule AshAtproto.Resource.Info do
  @moduledoc """
  Introspection helpers for reading `AshAtproto.Resource` DSL configuration.

  All functions accept either a compiled resource module or a Spark DSL state map
  (the latter is useful inside transformers and verifiers).
  """

  alias Spark.Dsl.Extension

  @doc "Returns the NSID for the resource, raising if not configured."
  @spec nsid!(module() | map()) :: String.t()
  def nsid!(resource) do
    nsid(resource) ||
      raise ArgumentError,
            "#{inspect(resource)} does not have `nsid` configured in its `atproto` section"
  end

  @doc "Returns the NSID for the resource, or `nil` if not configured."
  @spec nsid(module() | map()) :: String.t() | nil
  def nsid(resource) do
    Extension.get_opt(resource, [:atproto], :nsid, nil)
  end

  @doc "Returns the key type for the record key (`:tid`, `:literal`, `:any`, or `:none`)."
  @spec key_type(module() | map()) :: :tid | :literal | :any | :none
  def key_type(resource) do
    Extension.get_opt(resource, [:atproto], :key_type, :tid)
  end

  @doc "Returns the human-readable description, or `nil`."
  @spec description(module() | map()) :: String.t() | nil
  def description(resource) do
    Extension.get_opt(resource, [:atproto], :description, nil)
  end

  @doc "Returns the collection name — the configured override or the NSID."
  @spec collection(module() | map()) :: String.t() | nil
  def collection(resource) do
    Extension.get_opt(resource, [:atproto], :collection, nil) || nsid(resource)
  end

  @doc "Returns `true` if auto-adding repo actions is enabled."
  @spec add_repo_actions?(module() | map()) :: boolean()
  def add_repo_actions?(resource) do
    Extension.get_opt(resource, [:atproto], :add_repo_actions?, true)
  end

  @doc "Returns the list of `AshAtproto.Resource.Property` structs defined on this resource."
  @spec properties(module() | map()) :: [AshAtproto.Resource.Property.t()]
  def properties(resource) do
    Extension.get_entities(resource, [:atproto])
  end

  @doc "Returns `true` if the module or DSL state has the `AshAtproto.Resource` extension."
  @spec atproto_resource?(module() | map()) :: boolean()
  def atproto_resource?(resource) do
    not is_nil(nsid(resource))
  end
end
