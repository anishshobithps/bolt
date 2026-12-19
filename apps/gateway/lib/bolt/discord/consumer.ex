defmodule Bolt.Discord.Consumer do
  @moduledoc "Receives Discord gateway events from Nostrum."

  use Nostrum.Consumer

  require Logger

  alias Bolt.{Player, Restore}
  alias Bolt.Discord.{Commands, Controls, Voice}
  alias Nostrum.Api.{ApplicationCommand, Interaction}

  @command 2
  @component 3
  @autocomplete 4
  @reply 4
  @deferred 5
  @autocomplete_result 8
  @ephemeral 64

  @impl true
  def handle_event({:READY, _ready, _ws}) do
    register_commands()
    Restore.once()
  end

  def handle_event({:INTERACTION_CREATE, %{guild_id: guild_id} = interaction, _ws})
      when guild_id != nil,
      do: interact(interaction)

  def handle_event({:VOICE_STATE_UPDATE, %{guild_id: guild_id} = state, _ws}) do
    if state.user_id == Voice.bot_id() do
      Player.voice_state(guild_id, state.session_id, state.channel_id)
    end
  end

  def handle_event({:VOICE_SERVER_UPDATE, %{guild_id: guild_id} = server, _ws}) do
    Player.voice_server(guild_id, server.token, server.endpoint)
  end

  defp interact(%{type: @autocomplete} = interaction) do
    respond(interaction, @autocomplete_result, %{choices: Commands.autocomplete(interaction)})
  end

  defp interact(%{type: @component} = interaction) do
    {type, data} = Controls.press(interaction)
    respond(interaction, type, data)
  end

  defp interact(%{type: @command, data: %{name: name}} = interaction) do
    case Commands.precheck(name, interaction) do
      :ok ->
        Interaction.create_response(interaction, %{type: @deferred})
        payload = Commands.run(name, interaction, options(interaction))
        Interaction.edit_response(interaction, payload)

      {:error, payload} ->
        respond(interaction, @reply, Map.put(payload, :flags, @ephemeral))
    end
  end

  defp interact(_interaction), do: :ok

  defp respond(interaction, type, data) do
    case Interaction.create_response(interaction, %{type: type, data: data}) do
      {:ok} -> :ok
      {:error, reason} -> Logger.warning("interaction response failed: #{inspect(reason)}")
    end
  end

  defp options(%{data: %{options: options}}) when is_list(options),
    do: Map.new(options, &{&1.name, &1.value})

  defp options(_interaction), do: %{}

  defp register_commands do
    result =
      case Application.get_env(:bolt, :dev_guild_id) do
        nil ->
          ApplicationCommand.bulk_overwrite_global_commands(Commands.definitions())

        guild ->
          ApplicationCommand.bulk_overwrite_guild_commands(
            String.to_integer(guild),
            Commands.definitions()
          )
      end

    with {:error, reason} <- result,
         do: Logger.error("command registration failed: #{inspect(reason)}")
  end
end
