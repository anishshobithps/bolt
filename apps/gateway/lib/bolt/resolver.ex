defmodule Bolt.Resolver do
  @moduledoc "Client for the Go source resolver."

  alias Bolt.V1.{
    FreeAddressesRequest,
    GetRoutePlannerRequest,
    ResolveRequest,
    ResolveStreamRequest,
    ResolveStreamResponse
  }

  alias Bolt.V1.ResolverService.Stub
  alias GRPC.Client.Connection

  @timeout 30_000

  def resolve(query, limit \\ 1) do
    call(&Stub.resolve/3, %ResolveRequest{query: query, limit: limit})
  end

  def resolve_stream(uri) do
    with {:ok, %ResolveStreamResponse{stream: stream}} <-
           call(&Stub.resolve_stream/3, %ResolveStreamRequest{uri: uri}) do
      {:ok, stream}
    end
  end

  def route_planner, do: call(&Stub.get_route_planner/3, %GetRoutePlannerRequest{})

  def free_addresses(addresses),
    do: call(&Stub.free_addresses/3, %FreeAddressesRequest{addresses: addresses})

  def warm(uri) do
    Task.Supervisor.start_child(Bolt.TaskSupervisor, fn -> resolve_stream(uri) end)
  end

  defp call(rpc, request) do
    with {:ok, channel} <- Connection.get_channel(Bolt.Resolver.Connection) do
      rpc.(channel, request, timeout: @timeout)
    end
  end
end
