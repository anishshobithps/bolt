defmodule Bolt.Discord.CommandsTest do
  use ExUnit.Case, async: true

  alias Bolt.Discord.Commands
  alias Bolt.V1.{ResolveResponse, Track}

  defp track(id, title, extra \\ %{}) do
    Map.merge(
      %Track{
        id: "youtube:#{id}",
        source: "youtube",
        title: title,
        author: "Artist",
        duration_ms: 200_000,
        uri: "https://www.youtube.com/watch?v=#{id}"
      },
      extra
    )
  end

  test "/play's query asks for autocomplete" do
    play = Enum.find(Commands.definitions(), &(&1.name == "play"))
    query = Enum.find(play.options, &(&1.name == "query"))

    assert query.autocomplete
  end

  test "search suggestions are named title, author and duration and point at the link" do
    found = %ResolveResponse{tracks: [track("a", "Around The World")]}

    assert [%{name: "Around The World · Artist · 3:20", value: value}] =
             Commands.choices(found, "daft")

    assert value == "https://www.youtube.com/watch?v=a"
  end

  test "suggestion names never pass Discord's 100 character limit" do
    long = track("a", String.duplicate("very long title ", 20))
    [%{name: name}] = Commands.choices(%ResolveResponse{tracks: [long]}, "x")

    assert String.length(name) <= 100
    assert String.ends_with?(name, " · Artist · 3:20")
  end

  test "links that would not fit as a value and duplicates are dropped" do
    huge = track("b", "B", %{uri: "https://example.com/" <> String.duplicate("x", 120)})
    found = %ResolveResponse{tracks: [track("a", "A"), track("a", "A again"), huge]}

    assert [%{value: "https://www.youtube.com/watch?v=a"}] = Commands.choices(found, "a")
  end

  test "a playlist link suggests the playlist itself, not one of its tracks" do
    link = "https://www.youtube.com/playlist?list=PL1"

    found = %ResolveResponse{
      playlist_title: "Road trip",
      tracks: [track("a", "A"), track("b", "B")]
    }

    assert [%{name: "📃 Road trip · 2 tracks · 6:40", value: ^link}] =
             Commands.choices(found, link)
  end

  test "autocomplete ignores queries that are too short" do
    interaction = %{data: %{options: [%{name: "query", value: "a", focused: true}]}}
    assert Commands.autocomplete(interaction) == []
  end
end
