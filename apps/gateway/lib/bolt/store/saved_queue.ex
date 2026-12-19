defmodule Bolt.Store.SavedQueue do
  @moduledoc "A guild's queue as it was when last saved. Tracks are protobuf-encoded."

  use Ecto.Schema

  @primary_key {:guild_id, :integer, autogenerate: false}

  schema "saved_queues" do
    field :voice_channel_id, :integer
    field :text_channel_id, :integer
    field :loop, :string, default: "off"
    field :position_ms, :integer, default: 0
    field :current, :binary
    field :upcoming, {:array, :binary}, default: []
    timestamps(type: :utc_datetime_usec)
  end
end
