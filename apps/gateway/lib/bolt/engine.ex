defmodule Bolt.Engine do
  @moduledoc """
  Client for the Rust audio engines. Every call goes to the node that owns the guild.
  `connect/2` places the guild on the least-loaded node when it has none yet.
  """

  alias Bolt.Engine.Nodes
  alias Bolt.V1.EngineService.Stub

  alias Bolt.V1.{
    ConnectRequest,
    DisconnectRequest,
    PauseRequest,
    PlayRequest,
    ResumeRequest,
    SeekRequest,
    SetBitrateRequest,
    SetFiltersRequest,
    SetVolumeRequest,
    StopRequest,
    SubscribeRequest
  }

  @connect_timeout 15_000

  def connect(guild_id, voice) do
    request = struct(ConnectRequest, Map.put(voice, :guild_id, guild_id))

    with {:ok, address} <- Nodes.node_for(guild_id) do
      call(address, &Stub.connect/3, request, timeout: @connect_timeout)
    end
  end

  def disconnect(guild_id) do
    result =
      with {:ok, address} <- Nodes.assigned(guild_id) do
        disconnect_on(address, guild_id)
      end

    Nodes.release(guild_id)
    result
  end

  def disconnect_on(address, guild_id),
    do: call(address, &Stub.disconnect/3, %DisconnectRequest{guild_id: guild_id}, [])

  def play(guild_id, track, stream, opts \\ []) do
    request = %PlayRequest{
      guild_id: guild_id,
      track: track,
      stream: stream,
      start_ms: Keyword.get(opts, :start_ms, 0),
      volume: Keyword.get(opts, :volume, 1.0),
      crossfade_ms: Keyword.get(opts, :crossfade_ms, 0),
      paused: Keyword.get(opts, :paused, false)
    }

    owned(guild_id, &Stub.play/3, request)
  end

  def pause(guild_id), do: owned(guild_id, &Stub.pause/3, %PauseRequest{guild_id: guild_id})
  def resume(guild_id), do: owned(guild_id, &Stub.resume/3, %ResumeRequest{guild_id: guild_id})
  def stop(guild_id), do: owned(guild_id, &Stub.stop/3, %StopRequest{guild_id: guild_id})

  def seek(guild_id, position_ms),
    do: owned(guild_id, &Stub.seek/3, %SeekRequest{guild_id: guild_id, position_ms: position_ms})

  def set_volume(guild_id, volume),
    do: owned(guild_id, &Stub.set_volume/3, %SetVolumeRequest{guild_id: guild_id, volume: volume})

  def set_bitrate(guild_id, bitrate_bps) do
    request = %SetBitrateRequest{guild_id: guild_id, bitrate_bps: bitrate_bps}
    owned(guild_id, &Stub.set_bitrate/3, request)
  end

  def set_filters(guild_id, filters) do
    request = %SetFiltersRequest{guild_id: guild_id, filters: filters}
    owned(guild_id, &Stub.set_filters/3, request)
  end

  def subscribe(address) do
    with {:ok, channel} <- Nodes.channel(address) do
      Stub.subscribe(channel, %SubscribeRequest{}, timeout: :infinity)
    end
  end

  defp owned(guild_id, rpc, request) do
    case Nodes.assigned(guild_id) do
      {:ok, address} -> call(address, rpc, request, [])
      :error -> {:error, :no_engine}
    end
  end

  defp call(address, rpc, request, opts) do
    with {:ok, channel} <- Nodes.channel(address) do
      rpc.(channel, request, opts)
    end
  end
end
