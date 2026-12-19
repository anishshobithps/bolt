defmodule Bolt.Store.GuildSetting do
  @moduledoc "Per-guild settings that outlive a player."

  use Ecto.Schema

  @primary_key {:guild_id, :integer, autogenerate: false}

  schema "guild_settings" do
    field :volume, :float, default: 1.0
    timestamps(type: :utc_datetime_usec)
  end
end
