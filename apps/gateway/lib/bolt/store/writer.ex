defmodule Bolt.Store.Writer do
  @moduledoc """
  Coalesces store writes and applies them off the player processes. Only the newest
  pending write per guild and kind is kept, and failed writes stay pending for the
  next flush.
  """

  use GenServer

  require Logger

  import Ecto.Query, only: [from: 2]

  alias Bolt.Repo
  alias Bolt.Store.{GuildSetting, SavedQueue}

  @flush_ms 500
  @retry_ms 5_000

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  def submit(operation), do: GenServer.cast(__MODULE__, {:submit, operation})

  def flush, do: GenServer.call(__MODULE__, :flush)

  @impl true
  def init(:ok) do
    Process.flag(:trap_exit, true)
    {:ok, %{pending: %{}, timer: nil}}
  end

  @impl true
  def handle_cast({:submit, operation}, state) do
    pending = Map.put(state.pending, key(operation), operation)
    {:noreply, schedule(%{state | pending: pending}, @flush_ms)}
  end

  @impl true
  def handle_call(:flush, _from, state), do: {:reply, :ok, write_all(state)}

  @impl true
  def handle_info(:flush, state), do: {:noreply, write_all(%{state | timer: nil})}

  @impl true
  def terminate(_reason, state), do: write_all(state)

  defp write_all(state) do
    failed = Map.reject(state.pending, fn {_key, operation} -> apply_operation(operation) end)
    state = %{state | pending: failed}
    if map_size(failed) > 0, do: schedule(state, @retry_ms), else: state
  end

  defp apply_operation(operation) do
    run(operation)
    true
  rescue
    error ->
      Logger.warning("store write failed: #{Exception.message(error)}")
      false
  end

  defp run({:volume, guild_id, volume}) do
    Repo.insert!(%GuildSetting{guild_id: guild_id, volume: volume},
      on_conflict: {:replace, [:volume, :updated_at]},
      conflict_target: :guild_id
    )
  end

  defp run({:queue, _guild_id, row}) do
    Repo.insert!(struct(SavedQueue, row),
      on_conflict: {:replace_all_except, [:guild_id, :inserted_at]},
      conflict_target: :guild_id
    )
  end

  defp run({:forget, guild_id}) do
    Repo.delete_all(from(queue in SavedQueue, where: queue.guild_id == ^guild_id))
  end

  defp key({:volume, guild_id, _}), do: {:volume, guild_id}
  defp key({:queue, guild_id, _}), do: {:queue, guild_id}
  defp key({:forget, guild_id}), do: {:queue, guild_id}

  defp schedule(%{timer: nil} = state, delay),
    do: %{state | timer: Process.send_after(self(), :flush, delay)}

  defp schedule(state, _delay), do: state
end
