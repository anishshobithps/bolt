defmodule Bolt.StoreTest do
  use ExUnit.Case, async: true

  alias Bolt.{Queue, Store}
  alias Bolt.V1.Track

  @current %Track{id: "youtube:a", title: "A", duration_ms: 1_000, requester_id: 7}
  @next %Track{id: "youtube:b", title: "B", is_live: true}

  test "a saved queue survives the trip through its database row" do
    saved = %{
      voice_channel_id: 10,
      text_channel_id: 20,
      loop: :queue,
      position_ms: 30_000,
      current: @current,
      upcoming: [@next]
    }

    row = Store.to_row(99, saved)

    assert is_binary(row.current)
    assert row.loop == "queue"
    assert Store.from_row(row) == Map.put(saved, :guild_id, 99)
  end

  test "unknown loop modes and empty rows fall back to safe values" do
    restored =
      Store.from_row(%{
        guild_id: 1,
        voice_channel_id: nil,
        text_channel_id: nil,
        loop: "spin",
        position_ms: nil,
        current: nil,
        upcoming: nil
      })

    assert restored.loop == :off
    assert restored.position_ms == 0
    assert restored.current == nil
    assert restored.upcoming == []
  end

  @tag :no_database
  test "without a database the store reads defaults and writes nothing" do
    refute Store.enabled?()
    assert Store.settings(1) == Store.defaults()
    assert Store.saved_queues() == []
    assert Store.save_settings(1, %{Store.defaults() | volume: 0.5}) == :ok
  end

  test "a restored queue keeps its order, size and loop mode" do
    queue = Queue.restore(@current, [@next, @current], :track)

    assert queue.current == @current
    assert queue.size == 2
    assert queue.loop == :track
    assert Queue.upcoming(queue) == [@next, @current]
  end
end
