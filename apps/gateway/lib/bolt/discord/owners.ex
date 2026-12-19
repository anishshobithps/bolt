defmodule Bolt.Discord.Owners do
  @moduledoc """
  The bot's owners, read from Discord's application info on every READY: the user who
  owns the application, or for a team-owned application the team owner and its admins
  who accepted the invite. Nobody is an owner until the first read succeeds.
  """

  require Logger

  alias Nostrum.Api.Self

  @key {__MODULE__, :ids}
  @admin "admin"
  @accepted 2

  def refresh do
    case Self.application_information() do
      {:ok, application} -> application |> of() |> put()
      {:error, reason} -> Logger.warning("could not read the bot's owners: #{inspect(reason)}")
    end
  end

  def owner?(user_id), do: MapSet.member?(:persistent_term.get(@key, MapSet.new()), user_id)

  def put(ids) do
    if ids != :persistent_term.get(@key, nil) do
      :persistent_term.put(@key, ids)
      Logger.info("bot owners: #{Enum.join(ids, ", ")}")
    end

    :ok
  end

  def of(%{team: %{owner_user_id: owner, members: members}}) do
    admins =
      for %{role: @admin, membership_state: @accepted, user: %{id: id}} <- members, do: id

    MapSet.new([owner | admins], &id_of/1)
  end

  def of(%{owner: %{id: id}}), do: MapSet.new([id_of(id)])
  def of(_application), do: MapSet.new()

  defp id_of(id) when is_integer(id), do: id
  defp id_of(id), do: String.to_integer(id)
end
