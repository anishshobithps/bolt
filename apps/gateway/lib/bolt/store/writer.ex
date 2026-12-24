defmodule Bolt.Store.Writer do
  @moduledoc """
  Coalesces store writes and applies them off the player processes. Pending settings
  changes for a guild merge, so a write touches only the fields that changed; for
  queues only the newest pending write is kept, and progress through the current track
  updates its own few columns instead of rewriting the queue. Writes wait until the
  migrations have run, and failed writes stay pending for the next flush.
  """

  use GenServer

  require Logger

  import Ecto.Query, only: [from: 2]

  alias Bolt.{Repo, Store}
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
    pending = Map.update(state.pending, key(operation), operation, &combine(&1, operation))
    {:noreply, schedule(%{state | pending: pending}, @flush_ms)}
  end

  @impl true
  def handle_call(:flush, _from, state), do: {:reply, :ok, write_all(state)}

  @impl true
  def handle_info(:flush, state), do: {:noreply, write_all(%{state | timer: nil})}

  @impl true
  def terminate(_reason, state), do: write_all(state)

  defp write_all(%{pending: pending} = state) when map_size(pending) == 0, do: state

  defp write_all(state) do
    if Store.ready?(), do: write_pending(state), else: schedule(state, @retry_ms)
  end

  defp write_pending(state) do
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

  defp run({:settings, guild_id, settings}) do
    Repo.insert!(struct(GuildSetting, Map.put(settings, :guild_id, guild_id)),
      on_conflict: {:replace, Map.keys(settings) ++ [:updated_at]},
      conflict_target: :guild_id
    )
  end

  defp run({:queue, _guild_id, row}) do
    Repo.insert!(struct(SavedQueue, row),
      on_conflict: {:replace_all_except, [:guild_id, :inserted_at]},
      conflict_target: :guild_id
    )
  end

  defp run({:progress, guild_id, progress}) do
    Repo.update_all(from(queue in SavedQueue, where: queue.guild_id == ^guild_id),
      set: [{:updated_at, DateTime.utc_now()} | Map.to_list(progress)]
    )
  end

  defp run({:forget, guild_id}) do
    Repo.delete_all(from(queue in SavedQueue, where: queue.guild_id == ^guild_id))
  end

  defp combine({:settings, guild_id, older}, {:settings, guild_id, newer}),
    do: {:settings, guild_id, Map.merge(older, newer)}

  defp combine({:queue, guild_id, row}, {:progress, guild_id, progress}),
    do: {:queue, guild_id, Map.merge(row, progress)}

  defp combine({:forget, guild_id}, {:progress, guild_id, _progress}), do: {:forget, guild_id}
  defp combine(_older, newer), do: newer

  defp key({:settings, guild_id, _}), do: {:settings, guild_id}
  defp key({:queue, guild_id, _}), do: {:queue, guild_id}
  defp key({:progress, guild_id, _}), do: {:queue, guild_id}
  defp key({:forget, guild_id}), do: {:queue, guild_id}

  defp schedule(%{timer: nil} = state, delay),
    do: %{state | timer: Process.send_after(self(), :flush, delay)}

  defp schedule(state, _delay), do: state
end
