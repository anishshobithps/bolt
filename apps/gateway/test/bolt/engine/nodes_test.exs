defmodule Bolt.Engine.NodesTest do
  use ExUnit.Case, async: true

  alias Bolt.Engine.Nodes
  alias Bolt.V1.EngineStats

  defp engine(status, playing \\ 0),
    do: %{status: status, stats: %EngineStats{playing_players: playing}, events: nil}

  test "new guilds go to the up node with the fewest guilds" do
    nodes = %{"a:1" => engine(:up), "b:1" => engine(:up), "c:1" => engine(:up)}

    assert Nodes.pick(nodes, %{"a:1" => 3, "b:1" => 1, "c:1" => 2}) == {:ok, "b:1"}
  end

  test "ties break on the engine's own playing count" do
    nodes = %{"a:1" => engine(:up, 5), "b:1" => engine(:up, 2)}

    assert Nodes.pick(nodes, %{}) == {:ok, "b:1"}
  end

  test "down and draining nodes never get new guilds" do
    nodes = %{"a:1" => engine(:down), "b:1" => engine(:draining), "c:1" => engine(:up)}

    assert Nodes.pick(nodes, %{"c:1" => 50}) == {:ok, "c:1"}
    assert Nodes.pick(Map.delete(nodes, "c:1"), %{}) == {:error, :no_engine}
  end
end
