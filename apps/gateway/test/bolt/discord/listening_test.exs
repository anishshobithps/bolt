defmodule Bolt.Discord.ListeningTest do
  use ExUnit.Case, async: false

  alias Bolt.Discord.{Commands, Controls, Replies}
  alias Bolt.Player
  alias Nostrum.Cache.{GuildCache, Me}
  alias Nostrum.Struct.{Guild, User}

  @guild 1
  @bot 10
  @user 20
  @looking ["queue", "sound", "nowplaying", "help"]
  @starting ["play"]

  setup do
    start_supervised!({Me, []})
    start_supervised!({GuildCache.ETS, []})
    Me.put(%User{id: @bot})
    :ok
  end

  defp in_voice(channels) do
    states = for {user, channel} <- channels, do: %{user_id: user, channel_id: channel}
    :ets.insert(GuildCache.ETS.tabname(), {@guild, %Guild{id: @guild, voice_states: states}})
  end

  defp precheck(name),
    do: Commands.precheck(name, %{guild_id: @guild, member: %{user_id: @user}})

  defp names do
    for command <- Commands.definitions(),
        command.name != "owner",
        options <- invocations(command) do
      {name, _} = Commands.invocation(%{data: %{name: command.name, options: options}})
      name
    end
  end

  defp invocations(command) do
    case Enum.filter(command.options, &(&1.type == 1)) do
      [] -> [nil]
      subcommands -> Enum.map(subcommands, &[%{type: 1, name: &1.name, options: nil}])
    end
  end

  test "every command that changes the music is refused from outside the bot's channel" do
    for channels <- [[{@bot, 5}], [{@bot, 5}, {@user, 6}]] do
      in_voice(channels)

      for name <- names() -- (@looking ++ @starting) do
        assert {:error, %{embeds: [_ | _]}} = precheck(name)
      end
    end
  end

  test "every command is allowed from the bot's channel" do
    in_voice([{@bot, 5}, {@user, 5}])
    for name <- names(), do: assert(precheck(name) == :ok)
  end

  test "looking is allowed from anywhere" do
    in_voice([{@bot, 5}])
    for name <- @looking, do: assert(precheck(name) == :ok)
  end

  test "nothing is refused while the bot is not in a voice channel" do
    in_voice([])
    for name <- names() -- @starting, do: assert(precheck(name) == :ok)
  end

  test "/play can't take the bot from people who are listening" do
    in_voice([{@bot, 5}, {30, 5}, {@user, 6}])
    assert {:error, %{embeds: [_ | _]} = refused} = precheck("play")
    assert refused == Replies.play_error({:error, {:busy, 5}})
    assert inspect(refused) =~ "<#5>"
  end

  test "/play can call the bot over when it is alone or not in voice" do
    in_voice([{@bot, 5}, {30, 7}, {@user, 6}])
    assert precheck("play") == :ok

    in_voice([{30, 5}, {@user, 6}])
    assert precheck("play") == :ok
  end

  test "/play still needs a voice channel" do
    in_voice([{@bot, 5}])
    assert precheck("play") == {:error, Replies.play_error({:error, :not_in_voice})}
  end

  test "the player's buttons follow the same rule" do
    {:ok, player} = Player.ensure(@guild)
    on_exit(fn -> Process.exit(player, :kill) end)
    press = %{guild_id: @guild, member: %{user_id: @user}, data: %{custom_id: "bolt:shuffle"}}

    in_voice([{@bot, 5}])
    refused = Replies.result({:error, :not_listening}, "shuffle")
    assert Controls.press(press) == {4, Map.put(refused, :flags, 64)}

    in_voice([{@bot, 5}, {@user, 5}])
    assert {7, _updated} = Controls.press(press)
  end
end
