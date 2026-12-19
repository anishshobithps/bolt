defmodule Bolt.Engine.Nodes do
  @moduledoc """
  Tracks the engine nodes, places guilds on them and moves guilds off nodes that fail
  or drain.

  Nodes come from `BOLT_ENGINE_NODES` (a static list) and `BOLT_ENGINE_DNS` (a name
  re-resolved every few seconds, such as a Kubernetes headless Service or a Compose
  service). Assignments live in a public ETS table, so lookups never queue behind this
  process. Only this process writes to it.
  """

  use GenServer

  require Logger

  alias Bolt.Engine.Events
  alias Bolt.{Engine, Player}
  alias GRPC.Client.Connection

  @table :bolt_engine_assignments
  @discover_ms 5_000

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def node_for(guild_id) do
    case :ets.lookup(@table, guild_id) do
      [{^guild_id, address}] -> {:ok, address}
      [] -> GenServer.call(__MODULE__, {:assign, guild_id})
    end
  end

  def assigned(guild_id) do
    case :ets.lookup(@table, guild_id) do
      [{^guild_id, address}] -> {:ok, address}
      [] -> :error
    end
  end

  def owner?(guild_id, address), do: :ets.lookup(@table, guild_id) == [{guild_id, address}]

  def release(guild_id), do: GenServer.cast(__MODULE__, {:release, guild_id})
  def stats(address, stats), do: GenServer.cast(__MODULE__, {:stats, address, stats})
  def up(address), do: GenServer.cast(__MODULE__, {:up, address})
  def down(address, reason), do: GenServer.cast(__MODULE__, {:down, address, reason})
  def list, do: GenServer.call(__MODULE__, :list)

  def channel(address), do: Connection.get_channel(connection_name(address))

  def pick(nodes, counts) do
    nodes
    |> Enum.filter(fn {_address, node} -> node.status == :up end)
    |> Enum.min_by(
      fn {address, node} -> {Map.get(counts, address, 0), playing(node), address} end,
      fn -> nil end
    )
    |> case do
      {address, _node} -> {:ok, address}
      nil -> {:error, :no_engine}
    end
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :protected, read_concurrency: true])
    send(self(), :discover)

    {:ok,
     %{
       nodes: %{},
       counts: %{},
       static: Application.get_env(:bolt, :engine_nodes, []),
       dns: Application.get_env(:bolt, :engine_dns)
     }}
  end

  @impl true
  def handle_call({:assign, guild_id}, _from, state) do
    case pick(state.nodes, state.counts) do
      {:ok, address} -> {:reply, {:ok, address}, assign(state, guild_id, address)}
      error -> {:reply, error, state}
    end
  end

  def handle_call(:list, _from, state) do
    nodes =
      Map.new(state.nodes, fn {address, node} ->
        {address, Map.put(node, :guilds, Map.get(state.counts, address, 0))}
      end)

    {:reply, nodes, state}
  end

  @impl true
  def handle_cast({:release, guild_id}, state), do: {:noreply, unassign(state, guild_id)}

  def handle_cast({:stats, address, stats}, state) do
    case state.nodes do
      %{^address => node} ->
        state = put_in(state.nodes[address], %{node | stats: stats})
        {:noreply, if(stats.draining, do: drain(state, address), else: state)}

      _ ->
        {:noreply, state}
    end
  end

  def handle_cast({:up, address}, state) do
    case state.nodes do
      %{^address => %{status: :down} = node} ->
        Logger.info("engine node #{address} is up")
        {:noreply, put_in(state.nodes[address], %{node | status: :up})}

      _ ->
        {:noreply, state}
    end
  end

  def handle_cast({:down, address, reason}, state) do
    case state.nodes do
      %{^address => %{status: :up} = node} ->
        Logger.warning("engine node #{address} is down: #{inspect(reason)}")
        state = put_in(state.nodes[address], %{node | status: :down})
        {:noreply, fail_over(state, address)}

      %{^address => _node} ->
        {:noreply, fail_over(state, address)}

      _ ->
        {:noreply, state}
    end
  end

  @impl true
  def handle_info(:discover, state) do
    Process.send_after(self(), :discover, @discover_ms)
    {:noreply, reconcile(state, discovered(state))}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp reconcile(state, found) do
    known = Map.keys(state.nodes)
    state = Enum.reduce(found -- known, state, &add/2)
    Enum.reduce(known -- found, state, &remove/2)
  end

  defp add(address, state) do
    Logger.info("engine node #{address} discovered")
    {:ok, _} = DynamicSupervisor.start_child(Bolt.EngineSupervisor, connection_spec(address))
    {:ok, events} = DynamicSupervisor.start_child(Bolt.EngineSupervisor, {Events, address})
    put_in(state.nodes[address], %{status: :up, stats: nil, events: events})
  end

  defp remove(address, state) do
    Logger.info("engine node #{address} left discovery, moving its guilds")
    state = drain(state, address)
    %{events: events} = state.nodes[address]
    DynamicSupervisor.terminate_child(Bolt.EngineSupervisor, events)
    Connection.disconnect(connection_name(address))
    %{state | nodes: Map.delete(state.nodes, address)}
  end

  defp drain(state, address) do
    guilds = guilds_on(address)
    if guilds != [], do: Logger.info("draining #{length(guilds)} guilds from #{address}")
    state = put_in(state.nodes[address].status, :draining)
    Task.Supervisor.start_child(Bolt.TaskSupervisor, fn -> move(guilds, address) end)
    Enum.reduce(guilds, state, &unassign(&2, &1))
  end

  defp fail_over(state, address) do
    guilds = guilds_on(address)
    if guilds != [], do: Logger.warning("moving #{length(guilds)} guilds off #{address}")
    Enum.each(guilds, &Player.reset/1)
    Enum.reduce(guilds, state, &unassign(&2, &1))
  end

  defp move(guilds, address) do
    Enum.each(guilds, fn guild_id ->
      Engine.disconnect_on(address, guild_id)
      Player.reset(guild_id)
    end)
  end

  defp guilds_on(address), do: :ets.match(@table, {:"$1", address}) |> List.flatten()

  defp assign(state, guild_id, address) do
    :ets.insert(@table, {guild_id, address})
    %{state | counts: Map.update(state.counts, address, 1, &(&1 + 1))}
  end

  defp unassign(state, guild_id) do
    case :ets.lookup(@table, guild_id) do
      [{^guild_id, address}] ->
        :ets.delete(@table, guild_id)
        %{state | counts: Map.update(state.counts, address, 0, &max(&1 - 1, 0))}

      [] ->
        state
    end
  end

  defp playing(%{stats: %{playing_players: playing}}), do: playing
  defp playing(_node), do: 0

  defp discovered(state), do: Enum.uniq(state.static ++ resolve(state.dns))

  defp resolve(nil), do: []
  defp resolve(""), do: []

  defp resolve(name) do
    with [host, port] <- String.split(name, ":", parts: 2),
         {:ok, ips} <- lookup(host) do
      Enum.map(ips, &address_of(&1, port))
    else
      _ -> []
    end
  end

  defp lookup(host) do
    charlist = String.to_charlist(host)

    case :inet.getaddrs(charlist, :inet) do
      {:ok, ips} -> {:ok, ips}
      {:error, _} -> :inet.getaddrs(charlist, :inet6)
    end
  end

  defp address_of({_, _, _, _} = ip, port), do: "#{:inet.ntoa(ip)}:#{port}"
  defp address_of(ip, port), do: "[#{:inet.ntoa(ip)}]:#{port}"

  defp connection_spec(address),
    do: {Connection, name: connection_name(address), target: Bolt.GrpcTarget.of(address)}

  defp connection_name(address), do: {:bolt_engine, address}
end
