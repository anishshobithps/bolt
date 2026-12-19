defmodule Bolt.Store do
  @moduledoc """
  Optional Postgres persistence. Off unless `BOLT_DATABASE_URL` is set, in which case
  per-guild volume and queues survive gateway restarts. Writes go through
  `Bolt.Store.Writer`, so a slow or missing database never blocks a player.
  """

  require Logger

  alias Bolt.Repo
  alias Bolt.Store.{GuildSetting, SavedQueue, Writer}
  alias Bolt.V1.Track

  @default_volume 1.0
  @loops ~w(off track queue)

  def enabled?, do: Application.get_env(:bolt, :database_url) not in [nil, ""]

  def volume(guild_id) do
    case read(fn -> Repo.get(GuildSetting, guild_id) end) do
      %GuildSetting{volume: volume} -> volume
      _ -> @default_volume
    end
  end

  def saved_queues do
    case read(fn -> Repo.all(SavedQueue) end) do
      rows when is_list(rows) -> Enum.map(rows, &from_row/1)
      _ -> []
    end
  end

  def save_volume(guild_id, volume), do: write({:volume, guild_id, volume})
  def save_queue(guild_id, saved), do: write({:queue, guild_id, to_row(guild_id, saved)})
  def forget_queue(guild_id), do: write({:forget, guild_id})

  def to_row(guild_id, saved) do
    %{
      guild_id: guild_id,
      voice_channel_id: saved.voice_channel_id,
      text_channel_id: saved.text_channel_id,
      loop: Atom.to_string(saved.loop),
      position_ms: saved.position_ms,
      current: encode(saved.current),
      upcoming: Enum.map(saved.upcoming, &encode/1)
    }
  end

  def from_row(row) do
    %{
      guild_id: row.guild_id,
      voice_channel_id: row.voice_channel_id,
      text_channel_id: row.text_channel_id,
      loop: loop_of(row.loop),
      position_ms: row.position_ms || 0,
      current: decode(row.current),
      upcoming: Enum.map(row.upcoming || [], &decode/1)
    }
  end

  defp encode(nil), do: nil
  defp encode(%Track{} = track), do: Track.encode(track)

  defp decode(nil), do: nil
  defp decode(binary), do: Track.decode(binary)

  defp loop_of(loop) when loop in @loops, do: String.to_existing_atom(loop)
  defp loop_of(_), do: :off

  defp write(operation) do
    if enabled?(), do: Writer.submit(operation)
    :ok
  end

  defp read(fun) do
    if enabled?(), do: fun.()
  rescue
    error ->
      Logger.warning("store read failed: #{Exception.message(error)}")
      nil
  end
end
