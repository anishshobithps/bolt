defmodule Bolt.Discord.Notify do
  @moduledoc """
  Messages the player sends on its own. `post/2` and `delete_now/1` block and belong
  inside tasks. The rest are fire-and-forget.
  """

  require Logger

  alias Nostrum.Api.Message

  def post(nil, _payload), do: :error

  def post(channel_id, payload) do
    case Message.create(channel_id, payload) do
      {:ok, message} ->
        {:ok, {message.channel_id, message.id}}

      {:error, reason} ->
        Logger.warning("message post failed: #{inspect(reason)}")
        :error
    end
  end

  def send(nil, _payload), do: :ok
  def send(channel_id, payload), do: async(fn -> post(channel_id, payload) end)

  def edit(nil, _payload), do: :ok

  def edit({channel_id, message_id}, payload),
    do: async(fn -> Message.edit(channel_id, message_id, payload) end)

  def delete(ref), do: async(fn -> delete_now(ref) end)

  def delete_now(nil), do: :ok
  def delete_now({channel_id, message_id}), do: Message.delete(channel_id, message_id)

  defp async(fun) do
    Task.Supervisor.start_child(Bolt.TaskSupervisor, fun)
    :ok
  end
end
