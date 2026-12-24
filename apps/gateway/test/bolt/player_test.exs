defmodule Bolt.PlayerTest do
  use ExUnit.Case, async: false

  alias Bolt.{Player, Queue, Store}
  alias Bolt.V1.{Stream, Track}

  @assignments :bolt_engine_assignments
  @a %Track{id: "a", uri: "https://example.com/a", title: "A", duration_ms: 200_000}
  @b %Track{id: "b", uri: "https://example.com/b", title: "B", duration_ms: 200_000}
  @missing {:error, %GRPC.RPCError{status: 5, message: "gone"}}
  @unreachable {:error, %GRPC.RPCError{status: 14, message: "down"}}

  setup do
    :ets.new(@assignments, [:named_table, :public])
    :ok
  end

  defp player(fields) do
    struct(%Player{guild_id: 1, settings: Store.defaults(), queue: queue(:off)}, fields)
  end

  defp queue(loop), do: Queue.restore(@a, [@b], loop)

  defp info(message, state) do
    {:noreply, state} = Player.handle_info(message, state)
    state
  end

  defp cast(message, state) do
    {:noreply, state} = Player.handle_cast(message, state)
    state
  end

  defp current(state), do: state.queue.current && state.queue.current.id

  defp ended(id, reason), do: {:engine, {:track_ended, %{track_id: id, reason: reason}}}

  describe "a track that can't be loaded" do
    test "is dropped even when it loops, so it can't be retried forever" do
      for loop <- [:off, :track, :queue] do
        state = player(status: :loading, queue: queue(loop))
        state = info({:stream, "a", 0, 0, @missing}, state)

        assert current(state) == "b"
        assert Queue.upcoming(state.queue) == []
      end
    end

    test "leaves the player idle when it was the only one" do
      state = player(status: :loading, queue: Queue.restore(@a, [], :queue))
      state = info({:stream, "a", 0, 0, @missing}, state)

      assert {current(state), state.status} == {nil, :idle}
    end

    test "is dropped when the engine reports the failure before it started" do
      state = player(status: :loading, queue: queue(:track))

      assert current(cast(ended("a", :TRACK_END_REASON_FAILED), state)) == "b"
    end

    test "keeps looping when it broke after it had been playing" do
      state = player(status: :playing, queue: queue(:track))

      assert current(cast(ended("a", :TRACK_END_REASON_FAILED), state)) == "a"
    end
  end

  describe "an unreachable service" do
    test "keeps the queue and retries when the resolver is down" do
      state = player(status: :loading, connected: true)
      state = info({:stream, "a", 5_000, 0, @unreachable}, state)

      assert {current(state), state.queue.size} == {"a", 1}
      assert {state.status, state.connected, state.position_ms} == {:pending, true, 0}
      assert info({:retry, "a"}, state).status == :loading
      assert info({:retry, "other"}, state).status == :pending
    end

    test "keeps the queue and reconnects when no engine takes the track" do
      state = player(status: :loading, connected: true)
      state = info({:stream, "a", 0, 0, {:ok, %Stream{url: "x"}}}, state)

      assert {current(state), state.queue.size} == {"a", 1}
      assert {state.status, state.connected} == {:pending, false}
    end
  end

  describe "a paused player" do
    test "stays paused when its engine is replaced" do
      state = cast(:engine_reset, player(status: :paused, connected: true, position_ms: 9_000))

      assert {state.status, state.paused, state.position_ms} == {:pending, true, 9_000}
      assert cast(:engine_reset, state).paused
    end

    test "a playing one resumes instead" do
      refute cast(:engine_reset, player(status: :playing, connected: true)).paused
    end

    test "forgets the pause when another track is chosen" do
      state = player(status: :pending, paused: true)
      {:reply, {:ok, %Track{id: "b"}}, state} = Player.handle_call(:skip, self(), state)

      refute state.paused
    end
  end

  describe "looking up streams ahead of time" do
    test "starts while the voice connection is still being made" do
      state = player(status: :idle, queue: Queue.new())
      {:reply, {:ok, _}, state} = Player.handle_call({:enqueue, [@a], :end}, self(), state)

      assert {state.status, state.connected, state.warmed} == {:pending, false, "a"}
    end

    test "covers a new next track, and skips one that was already looked up" do
      ready = player(status: :playing, warmed: "b")
      {:reply, {:ok, _}, _} = Player.handle_call({:enqueue, [@a], :end}, self(), ready)

      state = player(status: :playing, queue: Queue.restore(@a, [], :off))
      {:reply, {:ok, _}, state} = Player.handle_call({:enqueue, [@b], :end}, self(), state)

      assert_receive :warm_next, 2_000
      refute_received :warm_next
      assert info(:warm_next, state).warmed == "b"
    end

    test "is refreshed when a track starts, in case the last lookup expired" do
      state = cast({:engine, {:track_started, %{position_ms: 0}}}, player(warmed: "stale"))

      assert state.warmed == "b"
    end

    test "waits for the current track when nothing is playing yet" do
      state = player(status: :loading)

      assert info(:warm_next, state) == state
    end
  end

  test "a stream that arrives after the engine was lost waits for the reconnect" do
    state = player(status: :pending)

    assert info({:stream, "a", 0, 0, {:ok, %Stream{url: "x"}}}, state) == state
  end
end
