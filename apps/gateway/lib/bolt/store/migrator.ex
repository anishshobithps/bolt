defmodule Bolt.Store.Migrator do
  @moduledoc """
  Runs the Postgres migrations, retrying with backoff while the database is unreachable,
  so the gateway boots and plays without it. The store reads and writes only once the
  migrations have run; `await/1` blocks until then.
  """

  use GenServer

  require Logger

  @max_retry_ms 30_000

  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  def ready?(name \\ __MODULE__), do: :persistent_term.get({__MODULE__, name}, false)

  def await(timeout \\ :infinity, name \\ __MODULE__) do
    ready?(name) or GenServer.call(name, :await, timeout)
  end

  @impl true
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    :persistent_term.put({__MODULE__, name}, false)

    state = %{
      name: name,
      migrate: Keyword.get(opts, :migrate, &migrate/0),
      retry_ms: Keyword.get(opts, :retry_ms, 1_000),
      waiters: []
    }

    {:ok, state, {:continue, :migrate}}
  end

  @impl true
  def handle_continue(:migrate, state), do: attempt(state)

  @impl true
  def handle_info(:migrate, state), do: attempt(state)

  @impl true
  def handle_call(:await, _from, %{waiters: :done} = state), do: {:reply, true, state}
  def handle_call(:await, from, state), do: {:noreply, %{state | waiters: [from | state.waiters]}}

  defp attempt(state) do
    case run(state.migrate) do
      :ok -> {:noreply, ready(state)}
      {:error, message} -> {:noreply, retry(state, message)}
    end
  end

  defp run(migrate) do
    migrate.()
    :ok
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp ready(state) do
    :persistent_term.put({__MODULE__, state.name}, true)
    Enum.each(state.waiters, &GenServer.reply(&1, true))
    %{state | waiters: :done}
  end

  defp retry(state, message) do
    Logger.warning("database migrations failed, retrying in #{state.retry_ms} ms: #{message}")
    Process.send_after(self(), :migrate, state.retry_ms)
    %{state | retry_ms: min(state.retry_ms * 2, @max_retry_ms)}
  end

  defp migrate, do: Ecto.Migrator.run(Bolt.Repo, :up, all: true)
end
