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

  defp definition(name), do: Enum.find(Commands.definitions(), &(&1.name == name))
  defp subcommand(group, name), do: Enum.find(definition(group).options, &(&1.name == name))

  defp invoked(name, options),
    do: Commands.invocation(%{data: %{name: name, options: options}})

  test "sound settings live under /sound with bounded options" do
    [seconds] = subcommand("sound", "crossfade").options
    assert {seconds.min_value, seconds.max_value} == {0, 12}

    eq = Enum.find(subcommand("sound", "filters").options, &(&1.name == "eq"))
    assert Enum.map(eq.choices, & &1.value) == ~w(flat bass heavy_bass vocal treble soft)
  end

  test "grouped commands route to the same handlers as before" do
    page = [%{type: 1, name: "show", options: [%{name: "page", value: 2}]}]
    volume = [%{type: 1, name: "volume", options: [%{name: "percent", value: 50}]}]
    free = [%{type: 1, name: "free", options: nil}]

    assert invoked("queue", page) == {"queue", %{"page" => 2}}
    assert invoked("sound", volume) == {"volume", %{"percent" => 50}}
    assert invoked("owner", free) == {"owner free", %{}}
    assert invoked("seek", [%{name: "seconds", value: 30}]) == {"seek", %{"seconds" => 30}}
    assert invoked("skip", nil) == {"skip", %{}}
  end

  test "help and owner replies are private, the rest are not" do
    assert Commands.private?("help")
    assert Commands.private?("owner status")
    refute Commands.private?("skip")
    refute Commands.private?("queue")
  end

  test "help lists every command with its arguments and hides owner tools from others" do
    sections = Map.new(Commands.help_sections(false))

    assert {"/play query [next]", _} = hd(sections["Playback"])
    assert {"/queue move from to", "Move a track in the queue"} in sections["Queue"]

    assert {"/sound filters [eq] [normalize] [compressor]", _} =
             Enum.find(sections["Sound"], &match?({"/sound filters" <> _, _}, &1))

    refute Map.has_key?(sections, "Owner")

    assert {"/owner free [address]", _} =
             List.keyfind(
               Map.new(Commands.help_sections(true))["Owner"],
               "/owner free [address]",
               0
             )
  end

  test "every command fits Discord's limits" do
    for command <- Commands.definitions(), option <- [command | Map.get(command, :options, [])] do
      assert option.name =~ ~r/^[a-z_]{1,32}$/
      assert String.length(option.description) in 1..100
    end

    assert length(Commands.definitions()) <= 100
  end

  test "owner tools are hidden from non-administrators and limited to servers" do
    owner = definition("owner")
    assert owner.default_member_permissions == "0"
    assert owner.contexts == [0]
  end
end
