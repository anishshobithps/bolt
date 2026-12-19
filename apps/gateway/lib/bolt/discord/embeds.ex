defmodule Bolt.Discord.Embeds do
  @moduledoc "Discord message payloads: one embed plus its button rows."

  alias Bolt.Discord.{Controls, Format}
  alias Bolt.V1.{FreeAddressesResponse, GetRoutePlannerResponse, ResolveResponse, Track}

  @colors %{
    "youtube" => 0xFF0033,
    "soundcloud" => 0xFF5500,
    "bandcamp" => 0x1DA0C3,
    "twitch" => 0x9146FF,
    "vimeo" => 0x1AB7EA
  }
  @brand 0x5865F2
  @success 0x57F287
  @danger 0xED4245
  @preview 5
  @field_limit 25
  @banned_shown 10

  def now_playing(%{current: nil}), do: notice("Nothing is playing. Add something with `/play`.")

  def now_playing(%{current: track} = snapshot) do
    message(
      %{
        color: color(track),
        author: %{name: status_title(snapshot.status)},
        title: Format.truncate(track.title, 256),
        url: present(track.uri),
        description: Enum.join([byline(track), progress_line(snapshot, track)], "\n"),
        image: picture(track),
        fields: [
          field("Requested by", Format.mention(track.requester_id)),
          field("Up next", up_next(snapshot.next)),
          field("Loop", loop_label(snapshot.loop)),
          field("Volume", "#{round(snapshot.volume * 100)}%"),
          field("Sound", Format.sound(Map.get(snapshot, :settings)))
        ],
        footer: %{text: footer(track, snapshot)}
      },
      Controls.player(snapshot)
    )
  end

  def finished,
    do: message(%{color: @brand, description: "Queue finished. Add more with `/play`."}, [])

  def queued(%ResolveResponse{playlist_title: title, tracks: [first | _] = tracks}, placement)
      when title != "" do
    preview =
      tracks
      |> Enum.take(@preview)
      |> Enum.with_index(1)
      |> Enum.map(fn {track, index} -> "`#{index}.` #{Format.link(track, 50)}" end)

    more = if length(tracks) > @preview, do: ["…and #{length(tracks) - @preview} more"], else: []
    summary = "**#{length(tracks)} tracks** · #{Format.clock(Format.total_ms(tracks))}"

    message(
      %{
        color: color(first),
        author: %{name: "Playlist added"},
        title: Format.truncate(title, 256),
        description: Enum.join([summary, "" | preview ++ more], "\n"),
        thumbnail: picture(first),
        fields: [
          field("Starts", starts(placement)),
          field("Requested by", Format.mention(first.requester_id))
        ],
        footer: %{text: Format.source(first)}
      },
      []
    )
  end

  def queued(%ResolveResponse{tracks: [track | _]}, placement) do
    message(
      %{
        color: color(track),
        author: %{name: placement_title(placement)},
        title: Format.truncate(track.title, 256),
        url: present(track.uri),
        description: byline(track),
        thumbnail: picture(track),
        fields: [
          field("Position", position_label(placement)),
          field("Duration", Format.duration(track)),
          field("Starts", starts(placement)),
          field("Requested by", Format.mention(track.requester_id))
        ],
        footer: %{text: Format.source(track)}
      },
      []
    )
  end

  def queue(%{current: nil, size: 0}),
    do: notice("The queue is empty. Add something with `/play`.")

  def queue(page) do
    lines =
      Enum.map(page.tracks, fn {track, index} ->
        [
          "`#{index}.` #{Format.link(track, 48)} · `#{Format.duration(track)}`",
          Format.mention(track.requester_id)
        ]
        |> Enum.reject(&is_nil/1)
        |> Enum.join(" · ")
      end)

    message(
      %{
        color: @brand,
        title: "Queue",
        description: Enum.join(now_line(page) ++ lines, "\n"),
        thumbnail: page.current && picture(page.current),
        footer: %{text: queue_footer(page)}
      },
      if(page.pages > 1, do: Controls.pager(page.page, page.pages), else: [])
    )
  end

  def sound(settings) do
    message(
      %{
        color: @brand,
        title: "Sound settings",
        fields: [
          field("Equalizer", Format.eq_label(settings.eq)),
          field("Normalize", on_off(settings.normalize)),
          field("Compressor", on_off(settings.compressor)),
          field("Crossfade", Format.blend(settings)),
          field("Volume", "#{round(settings.volume * 100)}%")
        ],
        footer: %{text: sound_footer(settings)}
      },
      []
    )
  end

  def help(sections) do
    message(
      %{
        color: @brand,
        title: "Bolt commands",
        fields: Enum.map(sections, fn {title, usages} -> block(title, usage_lines(usages)) end)
      },
      []
    )
  end

  def status(%{players: players, database: database, nodes: nodes}) do
    message(
      %{
        color: @brand,
        title: "Bolt status",
        fields:
          [field("Players", "#{players}"), field("Database", database)] ++
            (nodes |> Enum.sort() |> Enum.take(@field_limit - 2) |> Enum.map(&node_field/1))
      },
      []
    )
  end

  def routes(%GetRoutePlannerResponse{enabled: false}),
    do: notice("IP rotation is off on this resolver.")

  def routes(%GetRoutePlannerResponse{} = planner) do
    message(
      %{
        color: @brand,
        title: "IP rotation",
        fields: [
          field("Strategy", planner.strategy),
          field("Block size", planner.block_size),
          field("Rotations", "#{planner.rotations}"),
          field("Current address", code(planner.current_address)),
          block("Blocks", planner.ip_blocks |> Enum.map(&code/1) |> Enum.join("\n")),
          block("Banned", banned(planner.failing_addresses))
        ]
      },
      []
    )
  end

  def freed(%FreeAddressesResponse{freed: 1}), do: success("Freed 1 banned address.")
  def freed(%FreeAddressesResponse{freed: freed}), do: success("Freed #{freed} banned addresses.")

  def refreshed(count, scope), do: success("Registered #{count} slash commands #{scope}.")

  def notice(text), do: message(%{color: @brand, description: text}, [])
  def success(text), do: message(%{color: @success, description: text}, [])
  def error(text), do: message(%{color: @danger, description: text}, [])

  defp message(embed, components), do: %{embeds: [compact(embed)], components: components}

  defp compact(embed) do
    embed
    |> Map.update(:fields, [], &Enum.reject(&1, fn field -> is_nil(field) end))
    |> Enum.reject(fn {_key, value} -> value in [nil, "", []] end)
    |> Map.new()
  end

  defp field(_name, nil), do: nil
  defp field(name, value), do: %{name: name, value: value, inline: true}

  defp block(name, ""), do: %{name: name, value: "None", inline: false}
  defp block(name, value), do: %{name: name, value: value, inline: false}

  defp usage_lines(usages),
    do: Enum.map_join(usages, "\n", fn {usage, description} -> "`#{usage}` #{description}" end)

  defp node_field({address, node}), do: block("Engine #{address}", node_line(node))

  defp node_line(%{status: status, guilds: guilds, stats: stats}),
    do: Enum.join(["#{node_status(status)}", "#{guilds} guilds" | stats_line(stats)], " · ")

  defp node_status(:up), do: "🟢 Up"
  defp node_status(:draining), do: "🟡 Draining"
  defp node_status(_status), do: "🔴 Down"

  defp stats_line(nil), do: []

  defp stats_line(stats),
    do: [
      "#{stats.playing_players}/#{stats.players} playing",
      "up #{Format.uptime(stats.uptime_ms)}"
    ]

  defp banned([]), do: ""

  defp banned(failing) do
    shown =
      failing
      |> Enum.take(@banned_shown)
      |> Enum.map(&"#{code(&1.address)} #{Format.relative(div(&1.failing_since_ms, 1000))}")

    more = length(failing) - @banned_shown
    Enum.join(if(more > 0, do: shown ++ ["and #{more} more"], else: shown), "\n")
  end

  defp code(""), do: "None"
  defp code(value), do: "`#{value}`"

  defp picture(%Track{artwork_url: url}) when is_binary(url) and url != "", do: %{url: url}
  defp picture(_track), do: nil

  defp present(""), do: nil
  defp present(value), do: value

  defp color(%Track{source: source}), do: Map.get(@colors, source, @brand)

  defp byline(%Track{author: author} = track) when author in [nil, ""], do: Format.source(track)
  defp byline(%Track{author: author}), do: "by **#{Format.escape(author)}**"

  defp progress_line(%{status: status}, _track) when status in [:loading, :pending],
    do: "Loading…"

  defp progress_line(_snapshot, %Track{is_live: true}), do: "🔴 Live"

  defp progress_line(snapshot, track) do
    bar =
      "`#{Format.clock(snapshot.position_ms)}` #{Format.progress(snapshot.position_ms, track.duration_ms)} `#{Format.clock(track.duration_ms)}`"

    case snapshot do
      %{status: :playing, ends_at: ends_at} when is_integer(ends_at) ->
        "#{bar}\nEnds #{Format.relative(ends_at)}"

      _ ->
        bar
    end
  end

  defp status_title(:playing), do: "Now playing"
  defp status_title(:paused), do: "Paused"
  defp status_title(status) when status in [:loading, :pending], do: "Loading"
  defp status_title(_status), do: "Stopped"

  defp up_next(nil), do: "Nothing queued"
  defp up_next(track), do: Format.link(track, 40)

  defp loop_label(:off), do: "Off"
  defp loop_label(:track), do: "Track"
  defp loop_label(:queue), do: "Queue"

  defp footer(track, snapshot) do
    [
      Format.source(track),
      "#{snapshot.size} in queue",
      snapshot.size > 0 && "#{Format.clock(snapshot.total_ms)} queued"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" · ")
  end

  defp placement_title(%{position: 0}), do: "Playing now"
  defp placement_title(%{position: 1}), do: "Playing next"
  defp placement_title(_placement), do: "Added to queue"

  defp position_label(%{position: 0}), do: "Now"
  defp position_label(%{position: position}), do: "##{position}"

  defp starts(%{position: 0}), do: "Now"
  defp starts(%{starts_in_ms: nil}), do: "After the live stream"

  defp starts(%{starts_in_ms: ms}),
    do: Format.relative(div(System.system_time(:millisecond) + ms, 1000))

  defp now_line(%{current: nil}), do: []

  defp now_line(%{current: track} = page) do
    position =
      if track.is_live,
        do: "LIVE",
        else: "#{Format.clock(page.position_ms)} / #{Format.clock(track.duration_ms)}"

    ["**Now:** #{Format.link(track, 56)} · `#{position}`", ""]
  end

  defp on_off(true), do: "On"
  defp on_off(_), do: "Off"

  defp sound_footer(settings) do
    if Format.filtered?(settings),
      do: "Filters re-encode the audio. Turn them all off to play the original stream.",
      else: "No filters: the original stream plays untouched."
  end

  defp queue_footer(page) do
    "#{page.size} tracks · #{Format.clock(page.total_ms)} · Loop: #{loop_label(page.loop)} · Page #{page.page} of #{page.pages}"
  end
end
