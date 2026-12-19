defmodule Bolt.GrpcTargetTest do
  use ExUnit.Case, async: true

  alias Bolt.GrpcTarget

  test "ip addresses become direct targets and names go through dns" do
    assert GrpcTarget.of("127.0.0.1:50051") == "ipv4:127.0.0.1:50051"
    assert GrpcTarget.of("[fd00::5]:50051") == "ipv6:[fd00::5]:50051"
    assert GrpcTarget.of("resolver:50052") == "dns:///resolver:50052"
    assert GrpcTarget.of("bolt-engine.bolt.svc:50051") == "dns:///bolt-engine.bolt.svc:50051"
  end
end
