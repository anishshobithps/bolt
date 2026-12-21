defmodule Bolt.Discord.Commands do
  @moduledoc "Slash command definitions, their handlers and `/play` autocomplete."

  alias Bolt.{Player, Resolver}
  alias Bolt.Discord.{Embeds, Format, Owner, Owners, Replies, Voice}
  alias Bolt.V1.{ResolveResponse, Track}
  alias Nostrum.Api.ApplicationCommand

  @subcommand 1
  @string 3
  @integer 4
  @boolean 5
  @suggestions 8
  @suggest_timeout 2_200
  @choice_limit 100
  @min_query 2
  @eq_presets ~w(flat bass heavy_bass vocal treble soft)
  @controls ~w(skip back pause resume stop leave seek loop shuffle remove move) ++
              ~w(volume filters crossfade gapless)
  @routes %{
    "queue show" => "queue",
    "queue shuffle" => "shuffle",
    "queue remove" => "remove",
    "queue move" => "move",
    "sound show" => "sound",
    "sound volume" => "volume",
    "sound filters" => "filters",
    "sound crossfade" => "crossfade",
    "sound gapless" => "gapless"
  }

  def definitions do
    [
      command("play", "Play a song or playlist from a link or search", [
        option(@string, "query", "Song name or link. Start with scsearch: for SoundCloud",
          required: true,
          autocomplete: true
        ),
        option(@boolean, "next", "Put it at the front of the queue")
      ]),
      command("skip", "Skip the current track"),
      command("back", "Go back to the previous track"),
      command("pause", "Pause playback"),
      command("resume", "Resume playback"),
      command("stop", "Stop and clear the queue"),
      command("leave", "Leave the voice channel"),
      command("nowplaying", "Show the current track with controls"),
      command("seek", "Jump to a position in the track", [
        option(@integer, "seconds", "Position in seconds", required: true, min_value: 0)
      ]),
      command("loop", "Set the loop mode", [
        option(@string, "mode", "Loop mode",
          required: true,
          choices: [choice("off"), choice("track"), choice("queue")]
        )
      ]),
      command("queue", "See and change the queue", [
        subcommand("show", "Show the queue", [
          option(@integer, "page", "Page number", min_value: 1)
        ]),
        subcommand("shuffle", "Shuffle the upcoming tracks"),
        subcommand("remove", "Remove a track from the queue", [
          option(@integer, "position", "Queue position", required: true, min_value: 1)
        ]),
        subcommand("move", "Move a track in the queue", [
          option(@integer, "from", "Current position", required: true, min_value: 1),
          option(@integer, "to", "New position", required: true, min_value: 1)
        ])
      ]),
      command("sound", "See and change how this server's music sounds", [
        subcommand("show", "Show the sound settings"),
        subcommand("volume", "Set the volume", [
          option(@integer, "percent", "0 to 200", required: true, min_value: 0, max_value: 200)
        ]),
        subcommand("filters", "Equalizer, loudness and compression", [
          option(@string, "eq", "Equalizer preset", choices: Enum.map(@eq_presets, &choice/1)),
          option(@boolean, "normalize", "Even out loudness between tracks"),
          option(@boolean, "compressor", "Smooth out loud and quiet parts")
        ]),
        subcommand("crossfade", "Blend the end of each track into the next", [
          option(@integer, "seconds", "0 turns it off, up to 12",
            required: true,
            min_value: 0,
            max_value: 12
          )
        ]),
        subcommand("gapless", "Start the next track without a gap", [
          option(@boolean, "enabled", "On or off", required: true)
        ])
      ]),
      command("help", "List every command"),
      Owner.definition()
    ]
  end

  def invocation(%{data: %{name: name} = data}) do
    case data do
      %{options: [%{type: @subcommand, name: chosen} = sub]} ->
        {Map.get(@routes, "#{name} #{chosen}", "#{name} #{chosen}"), values(sub)}

      _ ->
        {name, values(data)}
    end
  end

  def private?(name), do: name == "help" or owner?(name)

  def precheck("play", %{guild_id: guild_id, member: member}) do
    with {:ok, _channel} <- Voice.user_channel(guild_id, member.user_id),
         :ok <- Voice.available(guild_id, member.user_id) do
      :ok
    else
      error -> {:error, Replies.play_error(error)}
    end
  end

  def precheck(name, %{guild_id: guild_id, member: member}) when name in @controls do
    with {:error, _} = error <- Voice.listening(guild_id, member.user_id),
         do: {:error, Replies.result(error, name)}
  end

  def precheck(name, interaction) do
    if owner?(name), do: Owner.precheck(interaction), else: :ok
  end

  def run("play", interaction, options), do: play(interaction, options)

  def run("help", %{member: member}, _options),
    do: Embeds.help(help_sections(Owners.owner?(member.user_id)))

  def run("owner " <> chosen, _interaction, options), do: Owner.run(chosen, options)

  def run(name, %{guild_id: guild_id}, options) do
    guild_id |> dispatch(name, options) |> Replies.result(name)
  end

  def register do
    case Application.get_env(:bolt, :dev_guild_id) do
      nil ->
        ApplicationCommand.bulk_overwrite_global_commands(definitions())

      guild ->
        ApplicationCommand.bulk_overwrite_guild_commands(String.to_integer(guild), definitions())
    end
  end

  def help_sections(owner?) do
    definitions()
    |> Enum.reject(&(&1.name == "owner" and not owner?))
    |> Enum.split_with(&(subcommands(&1) == []))
    |> then(fn {plain, grouped} ->
      [{"Playback", Enum.map(plain, &usage(&1.name, &1))} | Enum.map(grouped, &group_section/1)]
    end)
  end

  def autocomplete(%{data: %{options: options}}) when is_list(options) do
    case Enum.find(options, & &1.focused) do
      %{name: "query", value: value} -> value |> to_string() |> String.trim() |> suggest()
      _ -> []
    end
  end

  def autocomplete(_interaction), do: []

  def choices(%ResolveResponse{playlist_title: title, tracks: tracks}, query) when title != "" do
    if String.length(query) <= @choice_limit,
      do: [
        choice_of(
          "📃 #{title} · #{length(tracks)} tracks · #{Format.clock(Format.total_ms(tracks))}",
          query
        )
      ],
      else: []
  end

  def choices(%ResolveResponse{tracks: tracks}, _query) do
    tracks
    |> Enum.filter(&(&1.uri not in [nil, ""] and String.length(&1.uri) <= @choice_limit))
    |> Enum.uniq_by(& &1.uri)
    |> Enum.map(&choice_of(suggestion_name(&1), &1.uri))
  end

  defp suggest(query) when byte_size(query) < @min_query, do: []

  defp suggest(query) do
    task =
      Task.Supervisor.async_nolink(Bolt.TaskSupervisor, fn ->
        Resolver.resolve(query, @suggestions)
      end)

    case Task.yield(task, @suggest_timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, {:ok, %ResolveResponse{} = found}} -> choices(found, query)
      _ -> []
    end
  end

  defp suggestion_name(%Track{} = track) do
    author = if track.author in [nil, ""], do: Format.source(track), else: track.author
    tail = " · #{Format.truncate(author, 30)} · #{Format.duration(track)}"
    Format.truncate(track.title, @choice_limit - String.length(tail)) <> tail
  end

  defp choice_of(name, value), do: %{name: Format.truncate(name, @choice_limit), value: value}

  defp dispatch(guild_id, "skip", _), do: Player.skip(guild_id)
  defp dispatch(guild_id, "back", _), do: Player.back(guild_id)
  defp dispatch(guild_id, "pause", _), do: Player.pause(guild_id)
  defp dispatch(guild_id, "resume", _), do: Player.resume(guild_id)
  defp dispatch(guild_id, "stop", _), do: Player.stop(guild_id)
  defp dispatch(guild_id, "leave", _), do: Player.leave(guild_id)
  defp dispatch(guild_id, "shuffle", _), do: Player.shuffle(guild_id)
  defp dispatch(guild_id, "nowplaying", _), do: Player.snapshot(guild_id)
  defp dispatch(guild_id, "queue", options), do: Player.page(guild_id, options["page"] || 1)

  defp dispatch(guild_id, "volume", %{"percent" => percent}) do
    volume = percent / 100

    with {:ok, _} <- Player.volume(guild_id, volume),
         do: {:ok, volume}
  end

  defp dispatch(guild_id, "seek", %{"seconds" => seconds}),
    do: Player.seek(guild_id, seconds * 1000)

  defp dispatch(guild_id, "loop", %{"mode" => mode}) do
    mode = String.to_existing_atom(mode)
    with :ok <- Player.loop(guild_id, mode), do: {:ok, mode}
  end

  defp dispatch(guild_id, "filters", options) do
    changes =
      options
      |> Map.take(["eq", "normalize", "compressor"])
      |> Map.new(fn {key, value} -> {String.to_existing_atom(key), value} end)

    Player.settings(guild_id, changes)
  end

  defp dispatch(guild_id, "sound", _), do: Player.settings(guild_id, %{})

  defp dispatch(guild_id, "crossfade", %{"seconds" => seconds}),
    do: Player.settings(guild_id, %{crossfade_ms: seconds * 1000})

  defp dispatch(guild_id, "gapless", %{"enabled" => enabled}),
    do: Player.settings(guild_id, %{gapless: enabled})

  defp dispatch(guild_id, "remove", %{"position" => position}),
    do: Player.remove(guild_id, position)

  defp dispatch(guild_id, "move", %{"from" => from, "to" => to}),
    do: Player.move(guild_id, from, to)

  defp play(interaction, options) do
    %{guild_id: guild_id, channel_id: text_channel_id, member: member} = interaction
    position = if options["next"], do: :next, else: :end

    with {:ok, voice_channel} <- Voice.user_channel(guild_id, member.user_id),
         {:ok, %ResolveResponse{tracks: [_ | _]} = found} <- Resolver.resolve(options["query"]),
         found = %{found | tracks: Enum.map(found.tracks, &%{&1 | requester_id: member.user_id})},
         :ok <- Player.join(guild_id, voice_channel, text_channel_id),
         {:ok, placement} <- Player.enqueue(guild_id, found.tracks, position) do
      Embeds.queued(found, placement)
    else
      error -> Replies.play_error(error)
    end
  end

  defp owner?(name), do: String.starts_with?(name, "owner ")

  defp values(%{options: options}) when is_list(options),
    do: Map.new(options, &{&1.name, &1.value})

  defp values(_data), do: %{}

  defp subcommands(%{options: options}), do: Enum.filter(options, &(&1.type == @subcommand))

  defp group_section(group) do
    {String.capitalize(group.name),
     Enum.map(subcommands(group), &usage("#{group.name} #{&1.name}", &1))}
  end

  defp usage(name, %{description: description} = definition) do
    arguments = Enum.map(Map.get(definition, :options, []), &argument/1)
    {Enum.join(["/#{name}" | arguments], " "), description}
  end

  defp argument(%{required: true, name: name}), do: name
  defp argument(%{name: name}), do: "[#{name}]"

  defp command(name, description, options \\ []),
    do: %{name: name, description: description, options: options}

  defp subcommand(name, description, options \\ []),
    do: %{type: @subcommand, name: name, description: description, options: options}

  defp option(type, name, description, extra \\ []),
    do: Map.merge(%{type: type, name: name, description: description}, Map.new(extra))

  defp choice(value), do: %{name: value, value: value}
end
