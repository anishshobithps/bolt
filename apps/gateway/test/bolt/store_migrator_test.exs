defmodule Bolt.Store.MigratorTest do
  use ExUnit.Case, async: true

  @moduletag :capture_log

  alias Bolt.Store.Migrator

  defp failing_times(count) do
    {:ok, attempts} = Agent.start_link(fn -> 0 end)

    fn ->
      if Agent.get_and_update(attempts, &{&1, &1 + 1}) < count,
        do: raise(DBConnection.ConnectionError, "connection refused")
    end
  end

  test "keeps retrying until the database answers, then releases waiters", %{test: name} do
    start_supervised!({Migrator, name: name, migrate: failing_times(2), retry_ms: 10})

    assert Migrator.await(5_000, name)
    assert Migrator.ready?(name)
  end

  test "is not ready while the database stays away", %{test: name} do
    start_supervised!({Migrator, name: name, migrate: failing_times(1_000), retry_ms: 10})

    catch_exit(Migrator.await(100, name))
    refute Migrator.ready?(name)
  end
end
