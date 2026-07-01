defmodule AshAtproto.Jetstream.Event do
  @moduledoc """
  Normalized AT Protocol event from the Jetstream firehose.

  Jetstream delivers JSON events over WebSocket. This struct normalises
  them into a consistent shape for tap handlers.

  ## Event kinds

  - `:commit`   — a record was created, updated, or deleted in a repo
  - `:identity` — a DID's handle or identity info changed
  - `:account`  — a repo's account status changed (active, suspended, etc.)
  - `:unknown`  — unrecognised event type (raw map available in `:raw`)

  ## Example Jetstream commit event (JSON)

      {
        "did": "did:plc:abc123",
        "time_us": 1700000000000000,
        "kind": "commit",
        "commit": {
          "rev": "3kv5cqjkfkk26",
          "operation": "create",
          "collection": "app.bsky.feed.post",
          "rkey": "3kv5cqjkfkk26",
          "cid": "bafyrei...",
          "record": {"$type": "app.bsky.feed.post", "text": "hello"}
        }
      }
  """

  @type kind :: :commit | :identity | :account | :unknown
  @type operation :: :create | :update | :delete | nil

  @type t :: %__MODULE__{
          did: String.t() | nil,
          kind: kind(),
          time_us: integer() | nil,
          collection: String.t() | nil,
          rkey: String.t() | nil,
          operation: operation(),
          record: map() | nil,
          cid: String.t() | nil,
          rev: String.t() | nil,
          raw: map()
        }

  defstruct [
    :did,
    :kind,
    :time_us,
    :collection,
    :rkey,
    :operation,
    :record,
    :cid,
    :rev,
    :raw
  ]

  @doc "Parse a Jetstream JSON string into an event struct."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, term()}
  def from_json(json_str) when is_binary(json_str) do
    case Jason.decode(json_str) do
      {:ok, map} -> {:ok, from_map(map)}
      err -> err
    end
  end

  @doc "Build an event struct from a decoded JSON map."
  @spec from_map(map()) :: t()
  def from_map(%{"kind" => "commit"} = map) do
    commit = map["commit"] || %{}

    %__MODULE__{
      did: map["did"],
      kind: :commit,
      time_us: map["time_us"],
      collection: commit["collection"],
      rkey: commit["rkey"],
      operation: parse_op(commit["operation"]),
      record: commit["record"],
      cid: commit["cid"],
      rev: commit["rev"],
      raw: map
    }
  end

  def from_map(%{"kind" => "identity"} = map) do
    %__MODULE__{
      did: map["did"],
      kind: :identity,
      time_us: map["time_us"],
      raw: map
    }
  end

  def from_map(%{"kind" => "account"} = map) do
    %__MODULE__{
      did: map["did"],
      kind: :account,
      time_us: map["time_us"],
      raw: map
    }
  end

  def from_map(map) do
    %__MODULE__{
      did: map["did"],
      kind: :unknown,
      time_us: map["time_us"],
      raw: map
    }
  end

  @doc "Return the AT URI for a commit event's record."
  @spec at_uri(t()) :: String.t() | nil
  def at_uri(%__MODULE__{kind: :commit, did: did, collection: col, rkey: rkey})
      when is_binary(did) and is_binary(col) and is_binary(rkey) do
    "at://#{did}/#{col}/#{rkey}"
  end

  def at_uri(_), do: nil

  @doc "True if this is a record creation event."
  @spec create?(t()) :: boolean()
  def create?(%__MODULE__{kind: :commit, operation: :create}), do: true
  def create?(_), do: false

  @doc "True if this is a record deletion event."
  @spec delete?(t()) :: boolean()
  def delete?(%__MODULE__{kind: :commit, operation: :delete}), do: true
  def delete?(_), do: false

  defp parse_op("create"), do: :create
  defp parse_op("update"), do: :update
  defp parse_op("delete"), do: :delete
  defp parse_op(_), do: nil
end
