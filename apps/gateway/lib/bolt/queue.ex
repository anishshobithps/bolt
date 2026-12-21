defmodule Bolt.Queue do
  @moduledoc """
  Persistent playback queue.

  A zipper over an Okasaki double-ended queue: `history` holds what already played
  (newest first, capped), `current` is the playing track and `upcoming` is a
  `:queue` with amortised O(1) push at both ends and pop at the front. Positional
  edits (remove, move) are O(n) and bounded by `@max_size`.
  """

  @max_size 5_000
  @history_limit 100

  @type track :: Bolt.V1.Track.t()
  @type loop :: :off | :track | :queue

  @type t :: %__MODULE__{
          current: track() | nil,
          upcoming: :queue.queue(track()),
          history: [track()],
          size: non_neg_integer(),
          loop: loop()
        }

  defstruct current: nil, upcoming: :queue.new(), history: [], size: 0, loop: :off

  @spec new() :: t()
  def new, do: %__MODULE__{}

  @spec max_size() :: pos_integer()
  def max_size, do: @max_size

  @spec restore(track() | nil, [track()], loop()) :: t()
  def restore(current, upcoming, loop) do
    upcoming = Enum.take(upcoming, @max_size)

    %__MODULE__{
      current: current,
      upcoming: :queue.from_list(upcoming),
      size: length(upcoming),
      loop: loop
    }
  end

  @spec push(t(), [track()]) :: {:ok, t()} | {:error, :full}
  def push(queue, tracks), do: insert(queue, tracks, &:queue.in/2)

  @spec push_next(t(), [track()]) :: {:ok, t()} | {:error, :full}
  def push_next(queue, tracks), do: insert(queue, Enum.reverse(tracks), &:queue.in_r/2)

  @spec advance(t()) :: {track() | nil, t()}
  def advance(%__MODULE__{loop: :track, current: current} = queue) when current != nil,
    do: {current, queue}

  def advance(queue), do: skip(queue)

  @spec skip(t()) :: {track() | nil, t()}
  def skip(%__MODULE__{loop: :queue, current: current} = queue) when current != nil do
    queue
    |> Map.merge(%{
      upcoming: :queue.in(current, queue.upcoming),
      current: nil,
      size: queue.size + 1
    })
    |> take_next()
  end

  def skip(queue), do: queue |> retire_current() |> take_next()

  @spec discard(t()) :: {track() | nil, t()}
  def discard(queue), do: take_next(%{queue | current: nil})

  @spec back(t()) :: {track() | nil, t()}
  def back(%__MODULE__{history: []} = queue), do: {nil, queue}

  def back(%__MODULE__{history: [previous | rest]} = queue) do
    queue = %{queue | history: rest} |> requeue_current()
    {previous, %{queue | current: previous}}
  end

  @spec remove(t(), pos_integer()) :: {:ok, track(), t()} | {:error, :out_of_range}
  def remove(queue, position) when position in 1..queue.size//1 do
    {removed, rest} = List.pop_at(upcoming(queue), position - 1)
    {:ok, removed, replace_upcoming(queue, rest)}
  end

  def remove(_queue, _position), do: {:error, :out_of_range}

  @spec move(t(), pos_integer(), pos_integer()) :: {:ok, t()} | {:error, :out_of_range}
  def move(queue, from, to) when from in 1..queue.size//1 and to in 1..queue.size//1 do
    {track, rest} = List.pop_at(upcoming(queue), from - 1)
    {:ok, replace_upcoming(queue, List.insert_at(rest, to - 1, track))}
  end

  def move(_queue, _from, _to), do: {:error, :out_of_range}

  @spec shuffle(t()) :: t()
  def shuffle(queue), do: replace_upcoming(queue, Enum.shuffle(upcoming(queue)))

  @spec clear(t()) :: t()
  def clear(queue), do: %{queue | upcoming: :queue.new(), size: 0}

  @spec reset(t()) :: t()
  def reset(queue), do: %{clear(queue) | current: nil, history: []}

  @spec set_loop(t(), loop()) :: t()
  def set_loop(queue, mode) when mode in [:off, :track, :queue], do: %{queue | loop: mode}

  @spec peek(t()) :: track() | nil
  def peek(queue) do
    case :queue.peek(queue.upcoming) do
      {:value, track} -> track
      :empty -> nil
    end
  end

  @spec upcoming(t()) :: [track()]
  def upcoming(queue), do: :queue.to_list(queue.upcoming)

  @spec take(t(), non_neg_integer()) :: [track()]
  def take(queue, count), do: queue.upcoming |> :queue.to_list() |> Enum.take(count)

  defp insert(queue, tracks, put) do
    count = length(tracks)

    if queue.size + count > @max_size do
      {:error, :full}
    else
      upcoming = Enum.reduce(tracks, queue.upcoming, put)
      {:ok, %{queue | upcoming: upcoming, size: queue.size + count}}
    end
  end

  defp take_next(queue) do
    case :queue.out(queue.upcoming) do
      {{:value, track}, rest} ->
        {track, %{queue | current: track, upcoming: rest, size: queue.size - 1}}

      {:empty, _} ->
        {nil, %{queue | current: nil}}
    end
  end

  defp retire_current(%__MODULE__{current: nil} = queue), do: queue

  defp retire_current(queue) do
    history = Enum.take([queue.current | queue.history], @history_limit)
    %{queue | history: history, current: nil}
  end

  defp requeue_current(%__MODULE__{current: nil} = queue), do: queue

  defp requeue_current(queue) do
    %{queue | upcoming: :queue.in_r(queue.current, queue.upcoming), size: queue.size + 1}
  end

  defp replace_upcoming(queue, tracks) do
    %{queue | upcoming: :queue.from_list(tracks), size: length(tracks)}
  end
end
