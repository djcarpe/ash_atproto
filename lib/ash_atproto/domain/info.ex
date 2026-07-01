defmodule AshAtproto.Domain.Info do
  @moduledoc """
  Introspection helpers for reading `AshAtproto.Domain` DSL configuration.
  """

  alias Spark.Dsl.Extension

  @doc "Returns the service DID, or `nil` if not configured."
  @spec service_did(module() | map()) :: String.t() | nil
  def service_did(domain) do
    Extension.get_opt(domain, [:atproto], :service_did, nil)
  end

  @doc "Returns the service handle, or `nil` if not configured."
  @spec handle(module() | map()) :: String.t() | nil
  def handle(domain) do
    Extension.get_opt(domain, [:atproto], :handle, nil)
  end

  @doc "Returns the PLC directory URL."
  @spec plc_directory(module() | map()) :: String.t()
  def plc_directory(domain) do
    Extension.get_opt(domain, [:atproto], :plc_directory, "https://plc.directory")
  end

  @doc "Returns all declared XRPC query definitions."
  @spec xrpc_queries(module() | map()) :: [AshAtproto.Domain.XrpcQuery.t()]
  def xrpc_queries(domain) do
    Extension.get_entities(domain, [:atproto, :xrpc])
    |> Enum.filter(&is_struct(&1, AshAtproto.Domain.XrpcQuery))
  end

  @doc "Returns all declared XRPC procedure definitions."
  @spec xrpc_procedures(module() | map()) :: [AshAtproto.Domain.XrpcProcedure.t()]
  def xrpc_procedures(domain) do
    Extension.get_entities(domain, [:atproto, :xrpc])
    |> Enum.filter(&is_struct(&1, AshAtproto.Domain.XrpcProcedure))
  end

  @doc "Returns all XRPC endpoints (queries and procedures) combined."
  @spec xrpc_endpoints(module() | map()) :: [AshAtproto.Domain.XrpcQuery.t() | AshAtproto.Domain.XrpcProcedure.t()]
  def xrpc_endpoints(domain) do
    Extension.get_entities(domain, [:atproto, :xrpc])
  end

  @doc "Returns all declared feed generator definitions."
  @spec feed_generators(module() | map()) :: [AshAtproto.Domain.FeedGenerator.t()]
  def feed_generators(domain) do
    Extension.get_entities(domain, [:atproto])
    |> Enum.filter(&is_struct(&1, AshAtproto.Domain.FeedGenerator))
  end

  @doc "Returns whether this domain exposes a labeler service."
  @spec labeler?(module() | map()) :: boolean()
  def labeler?(domain) do
    Extension.get_opt(domain, [:atproto], :labeler?, false)
  end
end
