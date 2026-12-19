defmodule Bolt.TransitionTest do
  use ExUnit.Case, async: true

  alias Bolt.{Queue, Transition}
  alias Bolt.V1.Track

  @song %Track{id: "a", duration_ms: 200_000}
  @next %Track{id: "b", duration_ms: 180_000}
  @crossfade %{crossfade_ms: 6_000, gapless: false}

  defp queue(current, upcoming, loop \\ :off), do: Queue.restore(current, upcoming, loop)

  test "a crossfade starts the next track early by its length" do
    assert Transition.delay(:playing, queue(@song, [@next]), @crossfade, 50_000) == 144_000
  end

  test "gapless overlaps by a quarter second when crossfade is off" do
    settings = %{crossfade_ms: 0, gapless: true}
    assert Transition.delay(:playing, queue(@song, [@next]), settings, 0) == 199_750
  end

  test "nothing blends when both are off" do
    settings = %{crossfade_ms: 0, gapless: false}
    assert Transition.delay(:playing, queue(@song, [@next]), settings, 0) == nil
  end

  test "live, looped, short and last tracks never blend, and neither does a paused player" do
    live = %{@song | is_live: true}
    short = %{@song | duration_ms: 9_000}

    assert Transition.delay(:playing, queue(live, [@next]), @crossfade, 0) == nil
    assert Transition.delay(:playing, queue(@song, [@next], :track), @crossfade, 0) == nil
    assert Transition.delay(:playing, queue(short, [@next]), @crossfade, 0) == nil
    assert Transition.delay(:playing, queue(@song, []), @crossfade, 0) == nil
    assert Transition.delay(:paused, queue(@song, [@next]), @crossfade, 0) == nil
  end

  test "a late position never gives a negative delay" do
    assert Transition.delay(:playing, queue(@song, [@next]), @crossfade, 199_000) == 0
  end
end
