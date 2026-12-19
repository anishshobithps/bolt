defmodule Bolt.Repo.Migrations.CreateGuildTables do
  use Ecto.Migration

  def change do
    create table(:guild_settings, primary_key: false) do
      add :guild_id, :bigint, primary_key: true
      add :volume, :float, null: false, default: 1.0
      timestamps(type: :utc_datetime_usec)
    end

    create table(:saved_queues, primary_key: false) do
      add :guild_id, :bigint, primary_key: true
      add :voice_channel_id, :bigint
      add :text_channel_id, :bigint
      add :loop, :string, null: false, default: "off"
      add :position_ms, :bigint, null: false, default: 0
      add :current, :binary
      add :upcoming, {:array, :binary}, null: false, default: []
      timestamps(type: :utc_datetime_usec)
    end
  end
end
