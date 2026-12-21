defmodule Bolt.FaultTest do
  use ExUnit.Case, async: true

  alias Bolt.Fault

  defp error(status), do: %GRPC.RPCError{status: status, message: "x"}

  test "a rejected, missing or too slow track is the track's fault" do
    assert Fault.track?(error(GRPC.Status.invalid_argument()))
    assert Fault.track?(error(GRPC.Status.not_found()))
    assert Fault.track?(error(GRPC.Status.deadline_exceeded()))
  end

  test "an unreachable or exhausted service is not" do
    refute Fault.track?(error(GRPC.Status.unavailable()))
    refute Fault.track?(error(GRPC.Status.unknown()))
    refute Fault.track?(error(GRPC.Status.internal()))
    refute Fault.track?(error(GRPC.Status.resource_exhausted()))
    refute Fault.track?(:no_engine)
    refute Fault.track?(:not_started)
  end
end
