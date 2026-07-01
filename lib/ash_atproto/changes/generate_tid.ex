defmodule AshAtproto.Changes.GenerateTid do
  @moduledoc """
  Ash change that generates a TID (Timestamp ID) for the `rkey` attribute
  when no value has been provided by the caller.

  This change is automatically added to all create actions by the
  `AshAtproto.Resource` extension when `key_type: :tid`.

  You can also add it manually:

      create :my_create do
        change AshAtproto.Changes.GenerateTid
      end
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.fetch_change(changeset, :rkey) do
      {:ok, _value} ->
        changeset

      :error ->
        Ash.Changeset.force_change_attribute(changeset, :rkey, AshAtproto.Types.Tid.generate())
    end
  end
end
