defmodule Bolt.Store.GuildSetting do
  @moduledoc "Per-guild settings that outlive a player: volume and sound."

  use Ecto.Schema

  @primary_key {:guild_id, :integer, autogenerate: false}

  schema "guild_settings" do
    field :volume, :float, default: 1.0
    field :eq, :string, default: "flat"
    field :normalize, :boolean, default: false
    field :compressor, :boolean, default: false
    field :crossfade_ms, :integer, default: 0
    field :gapless, :boolean, default: false
    timestamps(type: :utc_datetime_usec)
  end
end
