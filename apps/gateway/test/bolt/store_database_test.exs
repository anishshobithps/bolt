defmodule Bolt.StoreDatabaseTest do
  use ExUnit.Case

  @moduletag :database

  alias Bolt.Store
  alias Bolt.Store.Writer
  alias Bolt.V1.Track

  @guild 424_242

  defp saved_for(guild_id), do: Enum.find(Store.saved_queues(), &(&1.guild_id == guild_id))

  test "a muted volume persists instead of resetting to full" do
    Store.save_settings(@guild, %{Store.defaults() | volume: 0.0})
    Writer.flush()
    assert Store.settings(@guild).volume == 0.0

    Store.save_settings(@guild, %{Store.defaults() | volume: 1.4})
    Writer.flush()
    assert Store.settings(@guild).volume == 1.4
  end

  test "sound settings persist alongside volume" do
    sound = %{Store.defaults() | eq: "bass", normalize: true, crossfade_ms: 5_000, gapless: true}
    Store.save_settings(@guild, sound)
    Writer.flush()
    assert Store.settings(@guild) == sound
  end

  test "a partial change keeps the other stored settings" do
    Store.save_settings(@guild, %{Store.defaults() | eq: "vocal", crossfade_ms: 3_000})
    Writer.flush()

    Store.save_settings(@guild, %{volume: 0.4})
    Store.save_settings(@guild, %{normalize: true})
    Writer.flush()

    assert %{volume: 0.4, normalize: true, eq: "vocal", crossfade_ms: 3_000} =
             Store.settings(@guild)
  end

  test "a first partial change fills the rest with defaults" do
    guild = @guild + 1
    Store.save_settings(guild, %{gapless: true})
    Writer.flush()
    assert Store.settings(guild) == %{Store.defaults() | gapless: true}
  end

  test "queues are saved, overwritten by newer saves and forgotten" do
    track = %Track{id: "youtube:a", title: "A", duration_ms: 1_000, requester_id: 7}

    saved = %{
      voice_channel_id: 1,
      text_channel_id: 2,
      loop: :track,
      position_ms: 500,
      current: track,
      upcoming: [track]
    }

    Store.save_queue(@guild, saved)
    Store.save_queue(@guild, %{saved | position_ms: 900})
    Writer.flush()

    assert %{position_ms: 900, loop: :track, current: ^track, upcoming: [^track]} =
             saved_for(@guild)

    Store.forget_queue(@guild)
    Writer.flush()
    assert saved_for(@guild) == nil
  end

  test "progress moves a saved queue along without touching its tracks" do
    guild = @guild + 2
    track = %Track{id: "youtube:a", title: "A", duration_ms: 60_000}
    progress = %{voice_channel_id: 9, text_channel_id: 8, position_ms: 30_000}

    saved = %{
      voice_channel_id: 1,
      text_channel_id: 2,
      loop: :queue,
      position_ms: 0,
      current: track,
      upcoming: [track]
    }

    expected = saved |> Map.merge(progress) |> Map.put(:guild_id, guild)

    Store.save_queue(guild, saved)
    Writer.flush()
    Store.save_progress(guild, progress)
    Writer.flush()
    assert saved_for(guild) == expected

    Store.save_queue(guild, saved)
    Store.save_progress(guild, progress)
    Writer.flush()
    assert saved_for(guild) == expected

    Store.forget_queue(guild)
    Store.save_progress(guild, progress)
    Writer.flush()
    assert saved_for(guild) == nil
  end
end
