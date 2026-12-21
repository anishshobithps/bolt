defmodule Bolt.Discord.Voice do
  @moduledoc "Discord-side voice helpers: gateway voice state updates and cache lookups."

  alias Nostrum.Api.Self, as: Me
  alias Nostrum.Cache.GuildCache

  @default_bitrate 64_000

  def join(guild_id, channel_id), do: Me.update_voice_state(guild_id, channel_id, false, true)

  def leave(guild_id), do: Me.update_voice_state(guild_id, nil)

  def bot_id, do: Nostrum.Cache.Me.get().id

  def user_channel(guild_id, user_id) do
    with %{channel_id: channel_id} when channel_id != nil <-
           Enum.find(voice_states(guild_id), &(&1.user_id == user_id)) do
      {:ok, channel_id}
    else
      _ -> {:error, :not_in_voice}
    end
  end

  def listening(guild_id, user_id) do
    with {:ok, channel} <- user_channel(guild_id, bot_id()),
         false <- user_channel(guild_id, user_id) == {:ok, channel} do
      {:error, :not_listening}
    else
      _ -> :ok
    end
  end

  def available(guild_id, user_id) do
    with {:error, :not_listening} <- listening(guild_id, user_id),
         {:ok, channel} <- user_channel(guild_id, bot_id()),
         true <- audience?(guild_id, channel) do
      {:error, {:busy, channel}}
    else
      _ -> :ok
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

  defp audience?(guild_id, channel_id) do
    bot = bot_id()
    Enum.any?(voice_states(guild_id), &(&1.channel_id == channel_id and &1.user_id != bot))
  end

  defp voice_states(guild_id) do
    case GuildCache.get(guild_id) do
      {:ok, guild} -> guild.voice_states || []
      _ -> []
    end
  end
end
