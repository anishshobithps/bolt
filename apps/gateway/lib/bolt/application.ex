defmodule Bolt.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    Supervisor.start_link(children(), strategy: :one_for_one, name: Bolt.Supervisor)
  end

  defp children do
    core() ++
      store() ++ if(Application.fetch_env!(:bolt, :start_discord), do: discord(), else: [])
  end

  defp store do
    if Bolt.Store.enabled?(),
      do: [Bolt.Repo, {Ecto.Migrator, repos: [Bolt.Repo]}, Bolt.Store.Writer],
      else: []
  end

  defp core do
    [
      {Registry, keys: :unique, name: Bolt.PlayerRegistry},
      {PartitionSupervisor, child_spec: DynamicSupervisor, name: Bolt.PlayerSupervisor},
      {Task.Supervisor, name: Bolt.TaskSupervisor}
    ]
  end

  defp discord do
    [
      {DynamicSupervisor, name: Bolt.EngineSupervisor, strategy: :one_for_one},
      Bolt.Engine.Nodes,
      {GRPC.Client.Connection,
       name: Bolt.Resolver.Connection,
       target: Bolt.GrpcTarget.of(Application.fetch_env!(:bolt, :resolver_target))},
      Bolt.Discord.Consumer
    ]
  end
end
