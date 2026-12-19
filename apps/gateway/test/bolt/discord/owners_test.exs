defmodule Bolt.Discord.OwnersTest do
  use ExUnit.Case, async: false

  alias Bolt.Discord.{Owner, Owners}

  setup do
    on_exit(fn -> Owners.put(MapSet.new()) end)
  end

  test "a user-owned application has its owner" do
    assert Owners.of(%{owner: %{id: "172150183260323840"}, team: nil}) ==
             MapSet.new([172_150_183_260_323_840])
  end

  test "a team-owned application has its owner and the admins who accepted" do
    team = %{
      owner_user_id: "1",
      members: [
        %{role: "admin", membership_state: 2, user: %{id: "2"}},
        %{role: "admin", membership_state: 1, user: %{id: "3"}},
        %{role: "developer", membership_state: 2, user: %{id: "4"}},
        %{role: "read_only", membership_state: 2, user: %{id: "5"}}
      ]
    }

    assert Owners.of(%{owner: %{id: "team"}, team: team}) == MapSet.new([1, 2])
  end

  test "an application without an owner has none" do
    assert Owners.of(%{}) == MapSet.new()
  end

  test "only owners pass the /owner check" do
    refute Owners.owner?(7)
    assert {:error, _} = Owner.precheck(%{member: %{user_id: 7}})

    Owners.put(MapSet.new([7]))
    assert Owners.owner?(7)
    assert Owner.precheck(%{member: %{user_id: 7}}) == :ok
    assert {:error, _} = Owner.precheck(%{member: %{user_id: 8}})
  end
end
