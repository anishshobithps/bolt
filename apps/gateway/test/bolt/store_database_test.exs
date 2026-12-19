defmodule Bolt.StoreDatabaseTest do
  use ExUnit.Case

  @moduletag :database

  alias Bolt.Store
  alias Bolt.Store.Writer
  alias Bolt.V1.Track

  @guild 424_242

  defp saved_for(guild_id), do: Enum.find(Store.saved_queues(), &(&1.guild_id == guild_id))

  test "a muted volume persists instead of resetting to full" do
    Store.save_volume(@guild, 0.0)
    Writer.flush()
    assert Store.volume(@guild) == 0.0

    Store.save_volume(@guild, 1.4)
    Writer.flush()
    assert Store.volume(@guild) == 1.4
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
end
