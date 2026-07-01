defmodule AshAtproto.Label.Store do
  @moduledoc """
  ETS-backed label store for AT Protocol labeler services.

  Labels are moderation signals applied to DIDs and AT URIs by labeler
  services. This store manages the label lifecycle and supports the
  `com.atproto.label.subscribeLabels` cursor protocol.

  ## Label structure

  A label identifies a subject (DID or AT URI) with a value string and
  optional metadata (expiry, negation, source info).

  ## Usage

      {:ok, _} = AshAtproto.Label.Store.start_link()

      :ok = AshAtproto.Label.Store.apply_label("did:plc:abc", "spam",
        src: "did:web:my.labeler.example",
        cts: DateTime.utc_now() |> DateTime.to_iso8601()
      )

      {:ok, labels} = AshAtproto.Label.Store.get_labels("did:plc:abc")
      # => [{:label, "did:plc:abc", "spam", %{src: ...}, seq: 1}]

      {:ok, labels} = AshAtproto.Label.Store.labels_since(0)
  """

  use GenServer

  @table :ash_atproto_labels
  @seq_key :__seq__

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl GenServer
  def init(_opts) do
    table = :ets.new(@table, [:named_table, :public, :ordered_set, read_concurrency: true])
    :ets.insert(table, {@seq_key, 0})
    {:ok, %{table: table, subscribers: []}}
  end

  @doc "Apply a label to a DID or AT URI."
  @spec apply_label(String.t(), String.t(), keyword()) :: {:ok, non_neg_integer()} | {:error, term()}
  def apply_label(subject, val, opts \\ []) do
    GenServer.call(__MODULE__, {:apply_label, subject, val, opts})
  end

  @doc "Negate (remove) a label from a subject."
  @spec negate_label(String.t(), String.t(), keyword()) :: {:ok, non_neg_integer()} | {:error, term()}
  def negate_label(subject, val, opts \\ []) do
    opts = Keyword.put(opts, :neg, true)
    GenServer.call(__MODULE__, {:apply_label, subject, val, opts})
  end

  @doc "Get all active labels for a subject."
  @spec get_labels(String.t()) :: {:ok, [map()]} | {:error, term()}
  def get_labels(subject) do
    labels =
      :ets.tab2list(@table)
      |> Enum.filter(fn
        {@seq_key, _} -> false
        {_seq, label} -> label.uri == subject and not label[:neg]
      end)
      |> Enum.map(fn {_seq, label} -> label end)

    {:ok, labels}
  end

  @doc "Get all labels emitted since a given sequence number (for subscribeLabels cursor)."
  @spec labels_since(non_neg_integer()) :: {:ok, [map()]} | {:error, term()}
  def labels_since(since_seq) when is_integer(since_seq) do
    labels =
      :ets.select(@table, [
        {{:"$1", :"$2"}, [{:>, :"$1", since_seq}, {:"/=", :"$1", @seq_key}], [{{:"$1", :"$2"}}]}
      ])
      |> Enum.sort_by(fn {seq, _} -> seq end)
      |> Enum.map(fn {seq, label} -> Map.put(label, :seq, seq) end)

    {:ok, labels}
  end

  @doc "Get the current sequence number."
  @spec current_seq() :: non_neg_integer()
  def current_seq do
    case :ets.lookup(@table, @seq_key) do
      [{@seq_key, seq}] -> seq
      [] -> 0
    end
  end

  # ----------------------------------------------------------------
  # GenServer callbacks

  @impl GenServer
  def handle_call({:apply_label, subject, val, opts}, _from, state) do
    seq = current_seq() + 1
    now = DateTime.utc_now() |> DateTime.to_iso8601()

    label = %{
      ver: 1,
      src: Keyword.get(opts, :src, "unknown"),
      uri: subject,
      val: val,
      neg: Keyword.get(opts, :neg, false),
      cts: Keyword.get(opts, :cts, now),
      exp: Keyword.get(opts, :exp)
    }

    :ets.insert(@table, {@seq_key, seq})
    :ets.insert(@table, {seq, label})

    {:reply, {:ok, seq}, state}
  end
end
