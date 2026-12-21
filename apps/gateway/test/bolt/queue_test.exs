defmodule Bolt.QueueTest do
  use ExUnit.Case, async: true

  alias Bolt.Queue
  alias Bolt.V1.Track

  defp tracks(ids), do: Enum.map(ids, &%Track{id: &1})
  defp ids(tracks), do: Enum.map(tracks, & &1.id)

  defp queue_of(ids) do
    {:ok, queue} = Queue.push(Queue.new(), tracks(ids))
    queue
  end

  test "advances through tracks in order and records history" do
    {a, queue} = Queue.advance(queue_of(~w(a b)))
    {b, queue} = Queue.advance(queue)
    {done, queue} = Queue.advance(queue)

    assert {a.id, b.id, done} == {"a", "b", nil}
    assert ids(queue.history) == ~w(b a)
    assert queue.size == 0
  end

  test "push_next puts tracks ahead of the queue in their given order" do
    {:ok, queue} = Queue.push_next(queue_of(~w(c)), tracks(~w(a b)))
    assert ids(Queue.upcoming(queue)) == ~w(a b c)
    assert queue.size == 3
  end

  test "track loop repeats the current track but skip moves on" do
    {_, queue} = queue_of(~w(a b)) |> Queue.set_loop(:track) |> Queue.advance()

    assert {%Track{id: "a"}, queue} = Queue.advance(queue)
    assert {%Track{id: "b"}, _} = Queue.skip(queue)
  end

  test "queue loop rotates finished tracks to the back" do
    {_, queue} = queue_of(~w(a b)) |> Queue.set_loop(:queue) |> Queue.advance()
    {b, queue} = Queue.advance(queue)
    {a, _} = Queue.advance(queue)

    assert {b.id, a.id} == {"b", "a"}
  end

  test "a discarded track is gone in every loop mode" do
    for mode <- [:off, :track, :queue] do
      {_, queue} = queue_of(~w(a b)) |> Queue.set_loop(mode) |> Queue.advance()
      {next, queue} = Queue.discard(queue)

      assert next.id == "b"
      assert {queue.size, queue.history} == {0, []}
      assert {nil, %Queue{current: nil, size: 0}} = Queue.discard(queue)
    end
  end

  test "back returns the previous track and requeues the current one" do
    {_, queue} = Queue.advance(queue_of(~w(a b c)))
    {_, queue} = Queue.advance(queue)
    {previous, queue} = Queue.back(queue)

    assert previous.id == "a"
    assert ids(Queue.upcoming(queue)) == ~w(b c)
  end

  test "remove and move edit positions and keep the size in sync" do
    {:ok, removed, queue} = Queue.remove(queue_of(~w(a b c d)), 2)
    {:ok, queue} = Queue.move(queue, 3, 1)

    assert removed.id == "b"
    assert ids(Queue.upcoming(queue)) == ~w(d a c)
    assert queue.size == 3
    assert Queue.remove(queue, 4) == {:error, :out_of_range}
  end

  test "rejects pushes beyond the size cap" do
    many = Enum.map(1..Queue.max_size(), &%Track{id: Integer.to_string(&1)})
    {:ok, queue} = Queue.push(Queue.new(), many)

    assert Queue.push(queue, tracks(~w(x))) == {:error, :full}
  end
end
