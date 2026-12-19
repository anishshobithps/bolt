defmodule Bolt.Discord.Owner do
  @moduledoc """
  `/owner`: service status, IP rotation and freeing banned addresses. Hidden from members
  without Administrator, and refused for anyone who isn't one of `Bolt.Discord.Owners`.
  """

  alias Bolt.{Resolver, Store}
  alias Bolt.Discord.{Commands, Embeds, Owners}
  alias Bolt.Engine.Nodes

  @subcommand 1
  @string 3
  @administrators_only "0"
  @guilds 0

  def definition do
    %{
      name: "owner",
      description: "Tools for the bot's owner",
      default_member_permissions: @administrators_only,
      contexts: [@guilds],
      options: [
        choice("status", "Players, database and engine nodes"),
        choice("routes", "IP rotation and banned addresses"),
        choice("free", "Free banned addresses", [
          %{
            type: @string,
            name: "address",
            description: "One address. Leave it empty to free all"
          }
        ]),
        choice("refresh", "Register the slash commands with Discord again")
      ]
    }
  end

  def precheck(%{member: %{user_id: user_id}}) do
    if Owners.owner?(user_id),
      do: :ok,
      else: {:error, Embeds.error("Only the bot's owner can use this.")}
  end

  def run("status", _options), do: Embeds.status(status())
  def run("routes", _options), do: reply(Resolver.route_planner(), &Embeds.routes/1)

  def run("free", options),
    do:
      options
      |> Map.get("address")
      |> List.wrap()
      |> Resolver.free_addresses()
      |> reply(&Embeds.freed/1)

  def run("refresh", _options) do
    case Commands.register() do
      {:ok, registered} -> Embeds.refreshed(length(registered), scope())
      {:error, reason} -> Embeds.error("Discord refused the commands: #{inspect(reason)}")
    end
  end

  defp scope do
    case Application.get_env(:bolt, :dev_guild_id) do
      nil -> "everywhere"
      guild -> "in the dev server #{guild}"
    end
  end

  defp status do
    %{players: Registry.count(Bolt.PlayerRegistry), database: database(), nodes: Nodes.list()}
  end

  defp database do
    cond do
      not Store.enabled?() -> "Off"
      Store.ready?() -> "Connected"
      true -> "Waiting for Postgres"
    end
  end

  defp reply({:ok, response}, render), do: render.(response)

  defp reply({:error, %GRPC.RPCError{message: message}}, _render),
    do: Embeds.error("Resolver error: #{message}")

  defp reply(_error, _render), do: Embeds.error("The resolver isn't reachable.")

  defp choice(name, description, options \\ []),
    do: %{type: @subcommand, name: name, description: description, options: options}
end
