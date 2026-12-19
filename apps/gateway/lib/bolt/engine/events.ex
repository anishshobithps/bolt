defmodule Bolt.Engine.Events do
  @moduledoc """
  Keeps one event subscription open to a single engine node. Events only reach a
  player while that node still owns the guild, so a node a guild just moved away from
  can't skip its track. A dropped stream marks the node down and moves its guilds, and a
  stream that comes back marks it up again.
  """

  use GenServer, restart: :transient

  require Logger

  alias Bolt.Engine
  alias Bolt.Engine.Nodes
  alias Bolt.V1.SubscribeResponse

  @retry_ms 2_000

  def child_spec(address),
    do: %{
      id: {__MODULE__, address},
      start: {__MODULE__, :start_link, [address]},
      restart: :transient
    }

  def start_link(address), do: GenServer.start_link(__MODULE__, address)

  @impl true
  def init(address) do
    {:ok, %{address: address, reader: nil}, {:continue, :subscribe}}
  end

  @impl true
  def handle_continue(:subscribe, state), do: {:noreply, start_reader(state)}

  @impl true
  def handle_info(:subscribe, state), do: {:noreply, start_reader(state)}

  def handle_info({:subscribed, reader}, %{reader: {reader, _}} = state) do
    Nodes.up(state.address)
    {:noreply, state}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %{reader: {_, ref}} = state) do
    Logger.warning("engine #{state.address} event stream closed: #{inspect(reason)}")
    Nodes.down(state.address, reason)
    Process.send_after(self(), :subscribe, @retry_ms)
    {:noreply, %{state | reader: nil}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp start_reader(state) do
    parent = self()
    address = state.address
    {pid, ref} = spawn_monitor(fn -> read(parent, address) end)
    %{state | reader: {pid, ref}}
  end

  defp read(parent, address) do
    case Engine.subscribe(address) do
      {:ok, stream} ->
        send(parent, {:subscribed, self()})
        Enum.each(stream, &dispatch(&1, address))

      {:error, reason} ->
        exit({:subscribe_failed, reason})
    end
  end

  defp dispatch({:ok, %SubscribeResponse{guild_id: 0, event: {:engine_stats, stats}}}, address) do
    Logger.debug("engine #{address} stats #{inspect(stats)}")
    Nodes.stats(address, stats)
  end

  defp dispatch({:ok, %SubscribeResponse{guild_id: guild_id, event: event}}, address)
       when event != nil do
    if Nodes.owner?(guild_id, address), do: Bolt.Player.engine_event(guild_id, event)
  end

  defp dispatch({:error, reason}, _address), do: exit({:stream_error, reason})
  defp dispatch(_response, _address), do: :ok
end
