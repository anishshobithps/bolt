defmodule Bolt.Discord.Commands do
  @moduledoc "Slash command definitions, their handlers and `/play` autocomplete."

  alias Bolt.{Player, Resolver}
  alias Bolt.Discord.{Embeds, Format, Replies, Voice}
  alias Bolt.V1.{ResolveResponse, Track}

  @string 3
  @integer 4
  @boolean 5
  @suggestions 8
  @suggest_timeout 2_200
  @choice_limit 100
  @min_query 2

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
      command("queue", "Show the queue", [
        option(@integer, "page", "Page number", min_value: 1)
      ]),
      command("shuffle", "Shuffle the upcoming tracks"),
      command("volume", "Set the volume for this server", [
        option(@integer, "percent", "0 to 200", required: true, min_value: 0, max_value: 200)
      ]),
      command("seek", "Jump to a position in the track", [
        option(@integer, "seconds", "Position in seconds", required: true, min_value: 0)
      ]),
      command("loop", "Set the loop mode", [
        option(@string, "mode", "Loop mode",
          required: true,
          choices: [choice("off"), choice("track"), choice("queue")]
        )
      ]),
      command("remove", "Remove a track from the queue", [
        option(@integer, "position", "Queue position", required: true, min_value: 1)
      ]),
      command("move", "Move a track in the queue", [
        option(@integer, "from", "Current position", required: true, min_value: 1),
        option(@integer, "to", "New position", required: true, min_value: 1)
      ])
    ]
  end

  def precheck("play", %{guild_id: guild_id, member: member}) do
    case Voice.user_channel(guild_id, member.user_id) do
      {:ok, _channel} -> :ok
      error -> {:error, Replies.play_error(error)}
    end
  end

  def precheck(_name, _interaction), do: :ok

  def run("play", interaction, options), do: play(interaction, options)

  def run(name, %{guild_id: guild_id}, options) do
    guild_id |> dispatch(name, options) |> Replies.result(name)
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

  defp command(name, description, options \\ []),
    do: %{name: name, description: description, options: options}

  defp option(type, name, description, extra \\ []),
    do: Map.merge(%{type: type, name: name, description: description}, Map.new(extra))

  defp choice(value), do: %{name: value, value: value}
end
