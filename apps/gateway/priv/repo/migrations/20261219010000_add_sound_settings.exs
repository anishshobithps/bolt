defmodule Bolt.Repo.Migrations.AddSoundSettings do
  use Ecto.Migration

  def change do
    alter table(:guild_settings) do
      add :eq, :string, null: false, default: "flat"
      add :normalize, :boolean, null: false, default: false
      add :compressor, :boolean, null: false, default: false
      add :crossfade_ms, :integer, null: false, default: 0
      add :gapless, :boolean, null: false, default: false
    end
  end
end
