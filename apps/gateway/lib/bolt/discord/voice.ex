defmodule Bolt.Discord.Voice do
  @moduledoc "Discord-side voice helpers: gateway voice state updates and cache lookups."

  alias Nostrum.Api.Self, as: Me
  alias Nostrum.Cache.GuildCache

  @default_bitrate 64_000

  def join(guild_id, channel_id), do: Me.update_voice_state(guild_id, channel_id, false, true)

  def leave(guild_id), do: Me.update_voice_state(guild_id, nil)

  def bot_id, do: Nostrum.Cache.Me.get().id

  def user_channel(guild_id, user_id) do
    with {:ok, guild} <- GuildCache.get(guild_id),
         %{channel_id: channel_id} when channel_id != nil <-
           Enum.find(guild.voice_states || [], &(&1.user_id == user_id)) do
      {:ok, channel_id}
    else
      _ -> {:error, :not_in_voice}
    end
  end

  def channel_bitrate(guild_id, channel_id) do
    with {:ok, guild} <- GuildCache.get(guild_id),
         %{bitrate: bitrate} when is_integer(bitrate) <- Map.get(guild.channels, channel_id) do
      bitrate
    else
      _ -> @default_bitrate
    end
  end
end
