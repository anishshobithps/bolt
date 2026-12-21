defmodule Bolt.Discord.Replies do
  @moduledoc "Turns player and resolver results into reply payloads."

  alias Bolt.Discord.{Embeds, Format}
  alias Bolt.V1.{ResolveResponse, SeekResponse, Track}

  def play_error({:error, :not_in_voice}), do: Embeds.error("Join a voice channel first.")

  def play_error({:error, {:busy, channel_id}}),
    do: Embeds.error("I'm with other people in <##{channel_id}>. Join them to add songs.")

  def play_error({:error, :full}), do: Embeds.error("The queue is full.")

  def play_error({:ok, %ResolveResponse{tracks: []}}),
    do: Embeds.error("Nothing found for that. Try other words or paste a link.")

  def play_error({:error, %GRPC.RPCError{message: message}}),
    do: Embeds.error("Couldn't load that: #{message}")

  def play_error(_error), do: Embeds.error("Something went wrong. Try again.")

  def result({:error, :no_player}, _name), do: Embeds.error("Nothing is playing.")

  def result({:error, :not_listening}, _name),
    do: Embeds.error("Join the bot's voice channel to control the music.")

  def result({:error, :out_of_range}, _name),
    do: Embeds.error("That position isn't in the queue.")

  def result({:error, %GRPC.RPCError{message: message}}, _name),
    do: Embeds.error("Engine error: #{message}")

  def result({:ok, nil}, "skip"), do: Embeds.notice("⏭️ Skipped. The queue is empty now.")
  def result({:ok, nil}, "back"), do: Embeds.notice("There is no previous track.")

  def result({:ok, %Track{} = track}, "skip"),
    do: Embeds.success("⏭️ Skipped. Up now: #{Format.link(track, 60)}")

  def result({:ok, %Track{} = track}, "back"),
    do: Embeds.success("⏮️ Back to #{Format.link(track, 60)}")

  def result({:ok, %Track{} = track}, "remove"),
    do: Embeds.success("🗑️ Removed #{Format.link(track, 60)}")

  def result({:ok, %SeekResponse{position_ms: ms}}, "seek"),
    do: Embeds.success("⏩ Jumped to `#{Format.clock(ms)}`")

  def result({:ok, settings}, name) when name in ~w(filters crossfade gapless),
    do: Embeds.sound(settings)

  def result({:ok, snapshot}, "nowplaying"), do: Embeds.now_playing(snapshot)
  def result({:ok, page}, "queue"), do: Embeds.queue(page)
  def result({:ok, volume}, "volume") when is_float(volume), do: volume_set(volume)
  def result({:ok, mode}, "loop") when is_atom(mode), do: Embeds.success(loop_set(mode))
  def result({:error, _reason}, _name), do: Embeds.error("Something went wrong. Try again.")
  def result(_ok, name), do: Embeds.success(confirmation(name))

  defp volume_set(+0.0), do: Embeds.success("🔇 Muted. `/sound volume` brings it back.")
  defp volume_set(volume), do: Embeds.success("🔊 Volume set to #{round(volume * 100)}%")

  defp loop_set(:off), do: "➡️ Loop is off."
  defp loop_set(:track), do: "🔂 Looping this track."
  defp loop_set(:queue), do: "🔁 Looping the queue."

  defp confirmation("pause"), do: "⏸️ Paused."
  defp confirmation("resume"), do: "▶️ Resumed."
  defp confirmation("stop"), do: "⏹️ Stopped and cleared the queue."
  defp confirmation("leave"), do: "👋 Left the voice channel."
  defp confirmation("shuffle"), do: "🔀 Shuffled the queue."
  defp confirmation("move"), do: "↕️ Moved."
  defp confirmation(_name), do: "Done."
end
