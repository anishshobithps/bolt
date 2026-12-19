defmodule Bolt.Discord.Controls do
  @moduledoc "Button rows on player and queue messages, and what pressing each one does."

  alias Bolt.Player
  alias Bolt.Discord.{Embeds, Replies, Voice}

  @row 1
  @button 2
  @primary 1
  @secondary 2
  @success 3
  @danger 4
  @prefix "bolt:"
  @actions ~w(back toggle skip stop loop shuffle voldown volup queue)
  @volume_step 0.1
  @max_volume 2.0
  @update 7
  @reply 4
  @ephemeral 64

  def player(%{status: status, loop: loop}) do
    [
      row([
        button("back", "⏮️"),
        toggle(status),
        button("skip", "⏭️"),
        button("stop", "⏹️", @danger)
      ]),
      row([
        loop_button(loop),
        button("shuffle", "🔀"),
        button("voldown", "🔉"),
        button("volup", "🔊"),
        button("queue", "📜", @secondary, label: "Queue")
      ])
    ]
  end

  def pager(page, pages) do
    [
      row([
        button("page:#{page - 1}", "◀️", @secondary, disabled: page <= 1),
        %{
          type: @button,
          style: @secondary,
          custom_id: @prefix <> "pageinfo",
          label: "#{page} / #{pages}",
          disabled: true
        },
        button("page:#{page + 1}", "▶️", @secondary, disabled: page >= pages)
      ])
    ]
  end

  def parse(@prefix <> "page:" <> page) do
    case Integer.parse(page) do
      {number, ""} -> {:page, number}
      _ -> :unknown
    end
  end

  def parse(@prefix <> action) when action in @actions, do: {:player, action}
  def parse(_custom_id), do: :unknown

  def press(%{guild_id: guild_id, member: member, data: %{custom_id: custom_id}}) do
    case parse(custom_id) do
      {:page, page} -> update_page(guild_id, page)
      {:player, "queue"} -> ephemeral(queue_page(guild_id, 1))
      {:player, action} -> press_player(guild_id, member.user_id, action)
      :unknown -> {@reply, ephemeral_data(Embeds.error("That button no longer works."))}
    end
  end

  def next_loop(:off), do: :track
  def next_loop(:track), do: :queue
  def next_loop(:queue), do: :off

  def step_volume(volume, direction) do
    stepped = volume + direction * @volume_step
    stepped |> max(0.0) |> min(@max_volume) |> Float.round(1)
  end

  defp press_player(guild_id, user_id, action) do
    with {:ok, snapshot} <- Player.snapshot(guild_id),
         :ok <- listening(guild_id, user_id, snapshot.channel_id),
         {:ok, _} <- run(guild_id, action, snapshot),
         {:ok, fresh} <- Player.snapshot(guild_id) do
      {@update, Embeds.now_playing(fresh)}
    else
      {:error, :not_listening} ->
        ephemeral(Embeds.error("Join the bot's voice channel to use the controls."))

      error ->
        ephemeral(Replies.result(error, action))
    end
  end

  defp run(guild_id, "toggle", %{status: :paused}), do: Player.resume(guild_id)
  defp run(guild_id, "toggle", _snapshot), do: Player.pause(guild_id)
  defp run(guild_id, "back", _snapshot), do: Player.back(guild_id)
  defp run(guild_id, "skip", _snapshot), do: Player.skip(guild_id)
  defp run(guild_id, "stop", _snapshot), do: ok(Player.stop(guild_id))
  defp run(guild_id, "shuffle", _snapshot), do: ok(Player.shuffle(guild_id))

  defp run(guild_id, "loop", %{loop: loop}),
    do: ok(Player.loop(guild_id, next_loop(loop)))

  defp run(guild_id, "voldown", %{volume: volume}),
    do: Player.volume(guild_id, step_volume(volume, -1))

  defp run(guild_id, "volup", %{volume: volume}),
    do: Player.volume(guild_id, step_volume(volume, 1))

  defp ok(:ok), do: {:ok, nil}
  defp ok(other), do: other

  defp listening(_guild_id, _user_id, nil), do: :ok

  defp listening(guild_id, user_id, channel_id) do
    case Voice.user_channel(guild_id, user_id) do
      {:ok, ^channel_id} -> :ok
      _ -> {:error, :not_listening}
    end
  end

  defp update_page(guild_id, page), do: {@update, queue_page(guild_id, page)}

  defp queue_page(guild_id, page) do
    case Player.page(guild_id, page) do
      {:ok, found} -> Embeds.queue(found)
      error -> Replies.result(error, "queue")
    end
  end

  defp ephemeral(payload), do: {@reply, ephemeral_data(payload)}

  defp ephemeral_data(payload), do: Map.put(payload, :flags, @ephemeral)

  defp toggle(:paused), do: button("toggle", "▶️", @success)
  defp toggle(_status), do: button("toggle", "⏸️")

  defp loop_button(:off), do: button("loop", "🔁")
  defp loop_button(:track), do: button("loop", "🔂", @primary)
  defp loop_button(:queue), do: button("loop", "🔁", @primary)

  defp row(components), do: %{type: @row, components: components}

  defp button(action, emoji, style \\ @secondary, extra \\ []) do
    %{type: @button, style: style, custom_id: @prefix <> action, emoji: %{name: emoji}}
    |> Map.merge(Map.new(extra))
  end
end
