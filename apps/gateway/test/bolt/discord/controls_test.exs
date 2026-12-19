defmodule Bolt.Discord.ControlsTest do
  use ExUnit.Case, async: true

  alias Bolt.Discord.Controls

  defp ids(rows), do: for(row <- rows, button <- row.components, do: button.custom_id)

  test "player rows hold at most five buttons each with unique ids" do
    rows = Controls.player(%{status: :playing, loop: :off})

    assert Enum.all?(rows, &(length(&1.components) <= 5))
    assert ids(rows) == Enum.uniq(ids(rows))
    assert Enum.all?(ids(rows), &String.starts_with?(&1, "bolt:"))
  end

  test "the toggle and loop buttons reflect the player state" do
    [[_, paused | _], [looping | _]] =
      Enum.map(Controls.player(%{status: :paused, loop: :track}), & &1.components)

    assert paused.emoji.name == "▶️"
    assert looping.emoji.name == "🔂"
    assert looping.style == 1
  end

  test "the pager disables the edges" do
    [first] = Controls.pager(1, 3)
    [last] = Controls.pager(3, 3)

    assert hd(first.components).disabled
    refute List.last(first.components).disabled
    assert List.last(last.components).disabled
  end

  test "custom ids parse into actions and pages" do
    assert Controls.parse("bolt:toggle") == {:player, "toggle"}
    assert Controls.parse("bolt:page:4") == {:page, 4}
    assert Controls.parse("bolt:page:x") == :unknown
    assert Controls.parse("bolt:explode") == :unknown
    assert Controls.parse("other:toggle") == :unknown
  end

  test "loop cycles off, track, queue and back" do
    assert Controls.next_loop(:off) == :track
    assert Controls.next_loop(:track) == :queue
    assert Controls.next_loop(:queue) == :off
  end

  test "volume steps by ten percent and stays between mute and 200%" do
    assert Controls.step_volume(1.0, 1) == 1.1
    assert Controls.step_volume(0.05, -1) == 0.0
    assert Controls.step_volume(1.95, 1) == 2.0
  end
end
