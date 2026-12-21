defmodule Bolt.Fault do
  @moduledoc """
  Tells a track that can't be played from a service that can't be reached. Only the
  first is worth skipping: skipping on an outage would burn through the whole queue.
  """

  @track_statuses [
    GRPC.Status.invalid_argument(),
    GRPC.Status.deadline_exceeded(),
    GRPC.Status.not_found()
  ]

  def track?(%GRPC.RPCError{status: status}), do: status in @track_statuses
  def track?(_reason), do: false
end
