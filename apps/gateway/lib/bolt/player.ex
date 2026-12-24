defmodule Bolt.Player do
  @moduledoc """
  One process per guild. Owns the queue, the voice handshake state, the now-playing
  message and the link between Discord's gateway events and the audio engine.
  """

  use GenServer, restart: :transient

  require Logger

  alias Bolt.{Engine, Fault, Queue, Resolver, Store, Transition}
  alias Bolt.Discord.{Embeds, Format, Notify, Voice}
  alias Bolt.V1.Filters

  @kicked_codes [4014, 4022]
  @page_size 10
  @position_save_ms 30_000
  @reconnect_ms 3_000
  @warm_after_ms 1_000
  @filter_keys [:eq, :normalize, :compressor]

  defstruct [
    :guild_id,
    :channel_id,
    :text_channel_id,
    :session_id,
    :voice_server,
    :idle_timer,
    :now_playing,
    :transition_timer,
    :warmed,
    connected: false,
    paused: false,
    stalled: false,
    queue: Queue.new(),
    status: :idle,
    settings: %{},
    position_ms: 0,
    position_at: 0,
    saved_at: 0
  ]

  def start_link(guild_id), do: GenServer.start_link(__MODULE__, guild_id, name: via(guild_id))

  def ensure(guild_id) do
    case lookup(guild_id) do
      nil -> start(guild_id)
      pid -> {:ok, pid}
    end
  end

  def join(guild_id, channel_id, text_channel_id) do
    with {:ok, _pid} <- ensure(guild_id) do
      GenServer.call(via(guild_id), {:join, channel_id, text_channel_id})
    end
  end

  def restore(%{guild_id: guild_id} = saved) do
    with {:ok, pid} <- ensure(guild_id), do: GenServer.cast(pid, {:restore, saved})
  end

  def enqueue(guild_id, tracks, position), do: call(guild_id, {:enqueue, tracks, position})
  def skip(guild_id), do: call(guild_id, :skip)
  def back(guild_id), do: call(guild_id, :back)
  def pause(guild_id), do: call(guild_id, :pause)
  def resume(guild_id), do: call(guild_id, :resume)
  def stop(guild_id), do: call(guild_id, :stop)
  def leave(guild_id), do: call(guild_id, :leave)
  def seek(guild_id, position_ms), do: call(guild_id, {:seek, position_ms})
  def volume(guild_id, volume), do: call(guild_id, {:volume, volume})
  def loop(guild_id, mode), do: call(guild_id, {:loop, mode})
  def shuffle(guild_id), do: call(guild_id, :shuffle)
  def remove(guild_id, position), do: call(guild_id, {:remove, position})
  def move(guild_id, from, to), do: call(guild_id, {:move, from, to})
  def snapshot(guild_id), do: call(guild_id, :snapshot)

  def settings(guild_id, changes) do
    case lookup(guild_id) do
      nil -> {:ok, save_detached(guild_id, changes)}
      pid -> GenServer.call(pid, {:settings, changes})
    end
  end

  def page(guild_id, page), do: call(guild_id, {:page, page})

  def voice_state(guild_id, session_id, channel_id),
    do: cast(guild_id, {:voice_state, session_id, channel_id})

  def voice_server(guild_id, token, endpoint),
    do: cast(guild_id, {:voice_server, token, endpoint})

  def engine_event(guild_id, event), do: cast(guild_id, {:engine, event})
  def reset(guild_id), do: cast(guild_id, :engine_reset)

  defp start(guild_id) do
    supervisor = {:via, PartitionSupervisor, {Bolt.PlayerSupervisor, guild_id}}

    case DynamicSupervisor.start_child(supervisor, {__MODULE__, guild_id}) do
      {:error, {:already_started, pid}} -> {:ok, pid}
      result -> result
    end
  end

  defp call(guild_id, message) do
    case lookup(guild_id) do
      nil -> {:error, :no_player}
      pid -> GenServer.call(pid, message)
    end
  end

  defp cast(guild_id, message) do
    case lookup(guild_id) do
      nil -> :ok
      pid -> GenServer.cast(pid, message)
    end
  end

  defp lookup(guild_id) do
    case Registry.lookup(Bolt.PlayerRegistry, guild_id) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  defp via(guild_id), do: {:via, Registry, {Bolt.PlayerRegistry, guild_id}}

  @impl true
  def init(guild_id) do
    Logger.metadata(guild_id: guild_id)
    {:ok, %__MODULE__{guild_id: guild_id, settings: Store.settings(guild_id)}}
  end

  @impl true
  def handle_call({:join, channel_id, text_channel_id}, _from, state) do
    if state.channel_id != channel_id, do: Voice.join(state.guild_id, channel_id)
    {:reply, :ok, %{state | channel_id: channel_id, text_channel_id: text_channel_id}}
  end

  def handle_call({:enqueue, tracks, position}, _from, state) do
    case push(state.queue, tracks, position) do
      {:ok, queue} ->
        placement = placement(state, queue, position, length(tracks))
        {:reply, {:ok, placement}, %{state | queue: queue} |> maybe_start() |> changed()}

      error ->
        {:reply, error, state}
    end
  end

  def handle_call(:skip, _from, state), do: reply_track(Queue.skip(state.queue), state)
  def handle_call(:back, _from, state), do: reply_track(Queue.back(state.queue), state)

  def handle_call(:pause, _from, state) do
    with_engine(Engine.pause(state.guild_id), state, &mark(&1, :paused))
  end

  def handle_call(:resume, _from, state) do
    with_engine(Engine.resume(state.guild_id), state, &mark(%{&1 | paused: false}, :playing))
  end

  def handle_call(:stop, _from, state) do
    Engine.stop(state.guild_id)
    {:reply, :ok, %{state | queue: Queue.reset(state.queue)} |> idle() |> persist()}
  end

  def handle_call(:leave, _from, state) do
    Store.forget_queue(state.guild_id)
    {:stop, :normal, :ok, disconnect(state)}
  end

  def handle_call({:seek, position_ms}, _from, state) do
    with_engine(Engine.seek(state.guild_id, position_ms), state, fn state ->
      refresh(at_position(state, position_ms))
    end)
  end

  def handle_call({:volume, volume}, _from, state) do
    with_engine(Engine.set_volume(state.guild_id, volume), state, fn state ->
      Store.save_settings(state.guild_id, %{volume: volume})
      refresh(%{state | settings: %{state.settings | volume: volume}})
    end)
  end

  def handle_call({:settings, changes}, _from, state) do
    settings = Map.merge(state.settings, changes)
    Store.save_settings(state.guild_id, changes)
    state = %{state | settings: settings}
    state = if Map.take(changes, @filter_keys) == %{}, do: state, else: apply_filters(state)
    {:reply, {:ok, settings}, state |> schedule_transition() |> refresh()}
  end

  def handle_call({:loop, mode}, _from, state),
    do: {:reply, :ok, changed(%{state | queue: Queue.set_loop(state.queue, mode)})}

  def handle_call(:shuffle, _from, state),
    do: {:reply, :ok, changed(%{state | queue: Queue.shuffle(state.queue)})}

  def handle_call({:remove, position}, _from, state) do
    case Queue.remove(state.queue, position) do
      {:ok, track, queue} -> {:reply, {:ok, track}, changed(%{state | queue: queue})}
      error -> {:reply, error, state}
    end
  end

  def handle_call({:move, from, to}, _from, state) do
    case Queue.move(state.queue, from, to) do
      {:ok, queue} -> {:reply, :ok, changed(%{state | queue: queue})}
      error -> {:reply, error, state}
    end
  end

  def handle_call(:snapshot, _from, state), do: {:reply, {:ok, snapshot_of(state)}, state}
  def handle_call({:page, page}, _from, state), do: {:reply, {:ok, page_of(state, page)}, state}

  @impl true
  def handle_cast({:voice_state, _session_id, nil}, state) do
    Store.forget_queue(state.guild_id)
    {:stop, :normal, disconnect(state)}
  end

  def handle_cast({:voice_state, session_id, channel_id}, state) do
    {:noreply, maybe_connect(%{state | session_id: session_id, channel_id: channel_id})}
  end

  def handle_cast({:voice_server, _token, nil}, state),
    do: {:noreply, %{state | connected: false}}

  def handle_cast({:voice_server, token, endpoint}, state) do
    server = %{token: token, endpoint: endpoint}
    {:noreply, maybe_connect(%{state | voice_server: server, connected: false})}
  end

  def handle_cast(:engine_reset, state) do
    state = %{
      state
      | connected: false,
        paused: state.paused or state.status == :paused,
        status: resume_status(state),
        position_ms: live_position(state)
    }

    {:noreply, maybe_connect(state)}
  end

  def handle_cast({:restore, saved}, state) do
    queue = Queue.restore(saved.current, saved.upcoming, saved.loop)

    state =
      %{
        state
        | queue: queue,
          channel_id: saved.voice_channel_id,
          text_channel_id: saved.text_channel_id,
          position_ms: saved.position_ms
      }
      |> restore_start()

    if state.channel_id, do: Voice.join(state.guild_id, state.channel_id)
    {:noreply, state}
  end

  def handle_cast({:engine, event}, state), do: on_engine(event, state)

  @impl true
  def handle_info({:connected, :ok}, state) do
    bitrate = Voice.channel_bitrate(state.guild_id, state.channel_id)
    Engine.set_bitrate(state.guild_id, bitrate)
    Engine.set_filters(state.guild_id, filters_of(state.settings))
    {:noreply, resume_pending(%{state | connected: true})}
  end

  def handle_info({:connected, {:error, reason}}, state) do
    Logger.warning("voice connect failed, retrying: #{inspect(reason)}")
    Process.send_after(self(), :reconnect, @reconnect_ms)
    {:noreply, state}
  end

  def handle_info(:reconnect, %{connected: false} = state), do: {:noreply, maybe_connect(state)}

  def handle_info({:retry, track_id}, %{status: :pending, connected: true} = state) do
    if current_id(state) == track_id,
      do: {:noreply, resume_pending(state)},
      else: {:noreply, state}
  end

  def handle_info({:stream, _, _, _, _}, %{status: :pending} = state), do: {:noreply, state}

  def handle_info({:stream, track_id, start_ms, crossfade_ms, {:ok, stream}}, state) do
    if current_id(state) == track_id,
      do: {:noreply, play(state, stream, start_ms, crossfade_ms)},
      else: {:noreply, state}
  end

  def handle_info({:stream, track_id, _start_ms, _crossfade_ms, {:error, reason}}, state) do
    if current_id(state) == track_id do
      Logger.warning("stream resolve failed: #{inspect(reason)}")
      {:noreply, resolve_failed(state, reason)}
    else
      {:noreply, state}
    end
  end

  def handle_info({:now_playing_posted, track_id, ref}, state) do
    if current_id(state) == track_id and state.now_playing == nil do
      {:noreply, %{state | now_playing: ref}}
    else
      Notify.delete(ref)
      {:noreply, state}
    end
  end

  def handle_info({:transition, track_id}, %{status: :playing} = state) do
    with ^track_id <- current_id(state),
         {next, queue} when next != nil <- Queue.advance(state.queue) do
      state = %{state | queue: queue, transition_timer: nil}
      {:noreply, state |> load(next, 0, crossfade_ms: overlap_ms(state)) |> changed()}
    else
      _ -> {:noreply, state}
    end
  end

  def handle_info(:warm_next, %{status: status} = state) when status in [:playing, :paused],
    do: {:noreply, warm(state, Queue.peek(state.queue))}

  def handle_info(:idle_timeout, %{status: :idle} = state) do
    Store.forget_queue(state.guild_id)
    {:stop, :normal, disconnect(state)}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp on_engine({:track_started, %{position_ms: position_ms}}, state) do
    state =
      %{cancel_idle(state) | status: :playing, stalled: false, warmed: nil}
      |> warm(Queue.peek(state.queue))
      |> at_position(position_ms)
      |> post_now_playing()

    {:noreply, state}
  end

  defp on_engine({:track_paused, %{position_ms: position_ms}}, state),
    do: {:noreply, %{state | status: :paused} |> at_position(position_ms) |> refresh()}

  defp on_engine({:track_resumed, %{position_ms: position_ms}}, state),
    do: {:noreply, %{state | status: :playing} |> at_position(position_ms) |> refresh()}

  defp on_engine({:track_seeked, %{position_ms: position_ms}}, state),
    do: {:noreply, at_position(state, position_ms)}

  defp on_engine({:track_ended, %{track_id: id, reason: :TRACK_END_REASON_FINISHED}}, state),
    do: {:noreply, finished(state, id)}

  defp on_engine({:track_ended, %{track_id: id, reason: :TRACK_END_REASON_FAILED}}, state),
    do: {:noreply, failed(state, id)}

  defp on_engine({:track_stuck, %{track_id: id}}, state),
    do: {:noreply, failed(state, id)}

  defp on_engine({:track_failed, %{message: message}}, state) do
    Logger.warning("track failed: #{message}")
    {:noreply, state}
  end

  defp on_engine({:player_update, %{track_id: track_id, position_ms: position_ms}}, state) do
    if current_id(state) == track_id,
      do: {:noreply, state |> at_position(position_ms) |> save_position()},
      else: {:noreply, state}
  end

  defp on_engine({:voice_disconnected, %{close_code: code}}, state) when code in @kicked_codes,
    do: {:noreply, %{state | connected: false}}

  defp on_engine({event, _}, state) when event in [:voice_connected, :voice_reconnected],
    do: {:noreply, %{state | connected: true}}

  defp on_engine(_event, state), do: {:noreply, state}

  defp push(queue, tracks, :next), do: Queue.push_next(queue, tracks)
  defp push(queue, tracks, _end), do: Queue.push(queue, tracks)

  defp placement(%{queue: %Queue{current: nil}, status: :idle}, _queue, _position, _count),
    do: %{position: 0, starts_in_ms: 0}

  defp placement(state, _queue, :next, _count),
    do: %{position: 1, starts_in_ms: remaining_ms(state)}

  defp placement(state, queue, _end, count) do
    ahead = Queue.take(queue, queue.size - count)
    %{position: queue.size - count + 1, starts_in_ms: ahead_ms(state, ahead)}
  end

  defp ahead_ms(state, ahead) do
    remaining = remaining_ms(state)

    if remaining == nil or Enum.any?(ahead, & &1.is_live),
      do: nil,
      else: remaining + Format.total_ms(ahead)
  end

  defp remaining_ms(%{queue: %Queue{current: nil}}), do: 0
  defp remaining_ms(%{queue: %Queue{current: %{is_live: true}}}), do: nil

  defp remaining_ms(%{queue: %Queue{current: track}} = state),
    do: max(track.duration_ms - live_position(state), 0)

  defp with_engine({:ok, _} = result, state, update), do: {:reply, result, update.(state)}
  defp with_engine(error, state, _update), do: {:reply, error, state}

  defp reply_track({nil, queue}, state),
    do: {:reply, {:ok, nil}, %{state | queue: queue} |> stop_engine() |> persist()}

  defp reply_track({track, queue}, state),
    do: {:reply, {:ok, track}, %{state | queue: queue} |> load(track, 0) |> changed()}

  defp finished(state, track_id) do
    if current_id(state) == track_id,
      do: state |> advance(&Queue.advance/1) |> changed(),
      else: state
  end

  defp failed(%{status: :loading} = state, track_id) do
    if current_id(state) == track_id, do: discard_current(state), else: state
  end

  defp failed(state, track_id), do: finished(state, track_id)

  defp discard_current(state) do
    title = Format.link(state.queue.current, 60)
    Notify.send(state.text_channel_id, Embeds.error("Couldn't load #{title}, skipping it."))
    state |> advance(&Queue.discard/1) |> changed()
  end

  defp resolve_failed(state, reason) do
    if Fault.track?(reason) do
      discard_current(state)
    else
      Process.send_after(self(), {:retry, current_id(state)}, @reconnect_ms)
      stall(state)
    end
  end

  defp play_failed(state, reason) do
    if Fault.track?(reason) do
      discard_current(state)
    else
      Process.send_after(self(), :reconnect, @reconnect_ms)
      stall(%{state | connected: false})
    end
  end

  defp stall(%{stalled: true} = state), do: %{state | status: :pending}

  defp stall(state) do
    notice = Embeds.error("Playback is interrupted. The queue is safe and I'll keep retrying.")
    Notify.send(state.text_channel_id, notice)
    %{state | status: :pending, stalled: true}
  end

  defp advance(state, step) do
    case step.(state.queue) do
      {nil, queue} -> idle(%{state | queue: queue})
      {track, queue} -> load(%{state | queue: queue}, track, 0)
    end
  end

  defp maybe_start(%{queue: %Queue{current: nil}, status: :idle} = state),
    do: advance(state, &Queue.skip/1)

  defp maybe_start(state), do: state

  defp restore_start(%{queue: %Queue{current: nil}} = state) do
    case Queue.skip(state.queue) do
      {nil, queue} -> %{state | queue: queue, status: :idle}
      {_track, queue} -> %{state | queue: queue, status: :pending, position_ms: 0}
    end
  end

  defp restore_start(state), do: %{state | status: :pending}

  defp load(state, track, start_ms, opts \\ []) do
    state = state |> cancel_idle() |> cancel_transition()
    state = %{state | position_ms: start_ms, paused: Keyword.get(opts, :paused, false)}

    if state.connected,
      do: resolve(state, track, start_ms, Keyword.get(opts, :crossfade_ms, 0)),
      else: warm(%{state | status: :pending}, track)
  end

  defp warm_later(%{status: status} = state) when status in [:playing, :paused] do
    case Queue.peek(state.queue) do
      %{id: id} when id != state.warmed ->
        Process.send_after(self(), :warm_next, @warm_after_ms)
        state

      _ ->
        state
    end
  end

  defp warm_later(state), do: state

  defp warm(state, nil), do: state
  defp warm(%{warmed: id} = state, %{id: id}), do: state

  defp warm(state, track) do
    Resolver.warm(track.uri)
    %{state | warmed: track.id}
  end

  defp resolve(state, track, start_ms, crossfade_ms) do
    parent = self()

    Task.Supervisor.start_child(Bolt.TaskSupervisor, fn ->
      result = Resolver.resolve_stream(track.uri)
      send(parent, {:stream, track.id, start_ms, crossfade_ms, result})
    end)

    %{state | status: :loading}
  end

  defp play(state, stream, start_ms, crossfade_ms) do
    opts = [
      start_ms: start_ms,
      volume: state.settings.volume,
      crossfade_ms: crossfade_ms,
      paused: state.paused
    ]

    case Engine.play(state.guild_id, state.queue.current, stream, opts) do
      {:ok, _} ->
        played(state)

      {:error, reason} ->
        Logger.warning("engine play failed: #{inspect(reason)}")
        play_failed(state, reason)
    end
  end

  defp played(%{paused: true} = state), do: refresh(%{state | status: :paused, paused: false})
  defp played(state), do: state

  defp resume_pending(%{status: :pending, queue: %Queue{current: track}} = state)
       when track != nil,
       do: load(state, track, state.position_ms, paused: state.paused)

  defp resume_pending(state), do: state

  defp resume_status(%{status: status}) when status in [:playing, :paused, :loading],
    do: :pending

  defp resume_status(%{status: status}), do: status

  defp maybe_connect(%{connected: false, session_id: session, voice_server: %{} = server} = state)
       when session != nil do
    parent = self()
    voice = connect_params(state, server)

    Task.Supervisor.start_child(Bolt.TaskSupervisor, fn ->
      send(parent, {:connected, normalize(Engine.connect(state.guild_id, voice))})
    end)

    state
  end

  defp maybe_connect(state), do: state

  defp connect_params(state, server) do
    %{
      channel_id: state.channel_id,
      user_id: Voice.bot_id(),
      session_id: state.session_id,
      endpoint: server.endpoint,
      token: server.token
    }
  end

  defp normalize({:ok, _}), do: :ok
  defp normalize(error), do: error

  defp stop_engine(state) do
    Engine.stop(state.guild_id)
    idle(state)
  end

  defp idle(state) do
    state = state |> cancel_idle() |> finish_now_playing()

    timer =
      Process.send_after(self(), :idle_timeout, Application.fetch_env!(:bolt, :idle_timeout))

    %{state | status: :idle, idle_timer: timer, position_ms: 0}
  end

  defp cancel_idle(%{idle_timer: nil} = state), do: state

  defp cancel_idle(state) do
    Process.cancel_timer(state.idle_timer)
    %{state | idle_timer: nil}
  end

  defp disconnect(state) do
    Engine.disconnect(state.guild_id)
    Voice.leave(state.guild_id)
    %{finish_now_playing(state) | connected: false, status: :idle}
  end

  defp mark(state, status),
    do: refresh(%{at_position(state, live_position(state)) | status: status})

  defp at_position(state, position_ms),
    do: schedule_transition(%{state | position_ms: position_ms, position_at: now()})

  defp schedule_transition(state) do
    state = cancel_transition(state)

    case transition_delay(state) do
      nil ->
        state

      delay ->
        timer = Process.send_after(self(), {:transition, current_id(state)}, delay)
        %{state | transition_timer: timer}
    end
  end

  defp cancel_transition(%{transition_timer: nil} = state), do: state

  defp cancel_transition(state) do
    Process.cancel_timer(state.transition_timer)
    %{state | transition_timer: nil}
  end

  defp transition_delay(state),
    do: Transition.delay(state.status, state.queue, state.settings, live_position(state))

  defp overlap_ms(state), do: Transition.overlap_ms(state.settings)

  defp apply_filters(state) do
    case Engine.set_filters(state.guild_id, filters_of(state.settings)) do
      {:ok, %{restart_required: true}} -> restart_current(state)
      _ -> state
    end
  end

  defp restart_current(%{status: status, queue: %Queue{current: track}} = state)
       when track != nil and status in [:playing, :paused],
       do: load(state, track, live_position(state), paused: status == :paused)

  defp restart_current(state), do: state

  defp filters_of(settings),
    do: %Filters{eq: settings.eq, normalize: settings.normalize, compressor: settings.compressor}

  defp save_detached(guild_id, changes) do
    Store.save_settings(guild_id, changes)
    Map.merge(Store.settings(guild_id), changes)
  end

  defp post_now_playing(state) do
    parent = self()
    old = state.now_playing
    channel_id = state.text_channel_id
    track_id = current_id(state)
    payload = Embeds.now_playing(snapshot_of(state))

    Task.Supervisor.start_child(Bolt.TaskSupervisor, fn ->
      Notify.delete_now(old)

      with {:ok, ref} <- Notify.post(channel_id, payload),
           do: send(parent, {:now_playing_posted, track_id, ref})
    end)

    %{state | now_playing: nil}
  end

  defp refresh(%{now_playing: nil} = state), do: state

  defp refresh(state) do
    Notify.edit(state.now_playing, Embeds.now_playing(snapshot_of(state)))
    state
  end

  defp finish_now_playing(%{now_playing: nil} = state), do: state

  defp finish_now_playing(state) do
    Notify.edit(state.now_playing, Embeds.finished())
    %{state | now_playing: nil}
  end

  defp changed(state), do: state |> warm_later() |> refresh() |> persist()

  defp persist(%{queue: %Queue{current: nil, size: 0}} = state) do
    Store.forget_queue(state.guild_id)
    %{state | saved_at: now()}
  end

  defp persist(state) do
    Store.save_queue(state.guild_id, saved_of(state))
    %{state | saved_at: now()}
  end

  defp save_position(state) do
    if now() - state.saved_at >= @position_save_ms, do: persist_progress(state), else: state
  end

  defp persist_progress(state) do
    Store.save_progress(state.guild_id, progress_of(state))
    %{state | saved_at: now()}
  end

  defp saved_of(state) do
    Map.merge(progress_of(state), %{
      loop: state.queue.loop,
      current: state.queue.current,
      upcoming: Queue.upcoming(state.queue)
    })
  end

  defp progress_of(state) do
    %{
      voice_channel_id: state.channel_id,
      text_channel_id: state.text_channel_id,
      position_ms: live_position(state)
    }
  end

  defp live_position(
         %{status: :playing, queue: %Queue{current: %{is_live: false} = track}} = state
       )
       when track.duration_ms > 0,
       do: min(state.position_ms + now() - state.position_at, track.duration_ms)

  defp live_position(state), do: state.position_ms

  defp ends_at(%{status: :playing, queue: %Queue{current: %{is_live: false} = track}} = state)
       when track.duration_ms > 0,
       do: div(now() + track.duration_ms - live_position(state), 1000)

  defp ends_at(_state), do: nil

  defp current_id(%{queue: %Queue{current: %{id: id}}}), do: id
  defp current_id(_state), do: nil

  defp snapshot_of(state) do
    upcoming = Queue.upcoming(state.queue)

    %{
      guild_id: state.guild_id,
      channel_id: state.channel_id,
      current: state.queue.current,
      next: Queue.peek(state.queue),
      upcoming: Enum.take(upcoming, @page_size),
      size: state.queue.size,
      total_ms: Format.total_ms(upcoming),
      loop: state.queue.loop,
      status: state.status,
      position_ms: live_position(state),
      ends_at: ends_at(state),
      volume: state.settings.volume,
      settings: state.settings
    }
  end

  defp page_of(state, page) do
    upcoming = Queue.upcoming(state.queue)
    pages = max(1, ceil(length(upcoming) / @page_size))
    page = page |> max(1) |> min(pages)

    %{
      current: state.queue.current,
      status: state.status,
      position_ms: live_position(state),
      tracks: upcoming |> Enum.with_index(1) |> Enum.slice((page - 1) * @page_size, @page_size),
      page: page,
      pages: pages,
      size: state.queue.size,
      total_ms: Format.total_ms(upcoming),
      loop: state.queue.loop
    }
  end

  defp now, do: System.system_time(:millisecond)
end
