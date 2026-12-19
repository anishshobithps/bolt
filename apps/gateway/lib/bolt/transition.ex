defmodule Bolt.Transition do
  @moduledoc """
  When to start the next track early: by the crossfade length, or by a short overlap
  for gapless playback. Live tracks, looped tracks, short tracks and an empty queue
  never blend.
  """

  alias Bolt.Queue

  @gapless_ms 250
  @min_track_ms 5_000

  def overlap_ms(%{crossfade_ms: ms}) when ms > 0, do: ms
  def overlap_ms(%{gapless: true}), do: @gapless_ms
  def overlap_ms(_settings), do: 0

  def delay(
        :playing,
        %Queue{loop: loop, current: %{is_live: false} = track} = queue,
        settings,
        position_ms
      )
      when loop != :track do
    overlap = overlap_ms(settings)

    if overlap > 0 and track.duration_ms > overlap + @min_track_ms and Queue.peek(queue) != nil,
      do: max(track.duration_ms - position_ms - overlap, 0),
      else: nil
  end

  def delay(_status, _queue, _settings, _position_ms), do: nil
end
