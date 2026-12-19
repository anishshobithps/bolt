defmodule Bolt.Discord.FormatTest do
  use ExUnit.Case, async: true

  alias Bolt.Discord.Format
  alias Bolt.V1.Track

  test "clock pads minutes and seconds and adds hours when needed" do
    assert Format.clock(0) == "0:00"
    assert Format.clock(242_000) == "4:02"
    assert Format.clock(3_842_000) == "1:04:02"
  end

  test "durations say LIVE for streams and ?:?? when unknown" do
    assert Format.duration(%Track{is_live: true, duration_ms: 0}) == "LIVE"
    assert Format.duration(%Track{duration_ms: 0}) == "?:??"
    assert Format.duration(%Track{duration_ms: 61_000}) == "1:01"
  end

  test "the progress bar keeps its width and puts the knob in place" do
    start = Format.progress(0, 100_000)
    middle = Format.progress(50_000, 100_000)
    finish = Format.progress(100_000, 100_000)

    assert Enum.map([start, middle, finish], &String.length/1) == [18, 18, 18]
    assert String.starts_with?(start, "●")
    assert String.ends_with?(finish, "●")
    assert String.contains?(middle, "━●─")
  end

  test "links escape markdown in titles and fall back to bold without a uri" do
    track = %Track{title: "a*b [live]", uri: "https://youtu.be/x"}

    assert Format.link(track, 60) == "[a\\*b \\[live\\]](https://youtu.be/x)"
    assert Format.link(%{track | uri: ""}, 60) == "**a\\*b \\[live\\]**"
  end

  test "truncate keeps short text and ends long text with an ellipsis" do
    assert Format.truncate("short", 10) == "short"
    assert Format.truncate("a much longer title", 10) == "a much lo…"
    assert String.length(Format.truncate(String.duplicate("x", 300), 100)) == 100
  end

  test "total_ms skips live tracks" do
    tracks = [
      %Track{duration_ms: 1_000},
      %Track{duration_ms: 9_000, is_live: true},
      %Track{duration_ms: 2_000}
    ]

    assert Format.total_ms(tracks) == 3_000
  end

  test "mentions only real user ids" do
    assert Format.mention(42) == "<@42>"
    assert Format.mention(0) == nil
  end

  test "the sound summary lists what is on and says Original when nothing is" do
    base = %{eq: "flat", normalize: false, compressor: false, crossfade_ms: 0, gapless: false}

    assert Format.sound(base) == "Original"

    assert Format.sound(%{base | eq: "heavy_bass", normalize: true, crossfade_ms: 5_000}) ==
             "Heavy bass · Normalized · 5s crossfade"

    assert Format.sound(%{base | gapless: true}) == "Gapless"
    refute Format.filtered?(%{base | gapless: true})
    assert Format.filtered?(%{base | compressor: true})
  end
end
