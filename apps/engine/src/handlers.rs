use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::time::Duration;

use async_trait::async_trait;
use songbird::events::context_data::{
    ConnectData, DisconnectData, DisconnectKind, DisconnectReason,
};
use songbird::events::{Event, EventContext, EventHandler, TrackEvent};
use songbird::tracks::{PlayMode, TrackHandle, TrackState};

use crate::bus::{EventBus, millis};
use crate::proto::subscribe_response::Event as Out;
use crate::proto::{
    DisconnectPhase, PlaybackStatus, PlayerState, TrackEndReason, TrackEnded, TrackFailed,
    TrackLoading, TrackPaused, TrackResumed, TrackStarted, TrackStuck, VoiceConnected,
    VoiceDisconnected, VoiceReconnected,
};

pub const UPDATE_INTERVAL: Duration = Duration::from_secs(5);
const STALL_TICKS: u32 = 2;

pub struct TrackMeta {
    pub id: String,
    started: AtomicBool,
    ended: AtomicBool,
    replaced: AtomicBool,
    playing: AtomicBool,
    last_position_ms: AtomicU64,
    stalled_ticks: AtomicU32,
}

impl TrackMeta {
    pub fn new(id: String) -> Arc<Self> {
        Arc::new(Self {
            id,
            started: AtomicBool::new(false),
            ended: AtomicBool::new(false),
            replaced: AtomicBool::new(false),
            playing: AtomicBool::new(false),
            last_position_ms: AtomicU64::new(0),
            stalled_ticks: AtomicU32::new(0),
        })
    }

    pub fn mark_replaced(&self) {
        self.replaced.store(true, Ordering::Release);
    }

    pub fn finish(&self) -> bool {
        !self.ended.swap(true, Ordering::AcqRel)
    }

    pub fn is_playing(&self) -> bool {
        self.playing.load(Ordering::Acquire)
    }

    fn record(&self, kind: TrackKind, mode: &PlayMode) {
        let playing = match kind {
            TrackKind::Loading => return,
            TrackKind::End | TrackKind::Error => false,
            _ => *mode == PlayMode::Play,
        };
        self.playing.store(playing, Ordering::Release);
    }

    fn end_reason(&self, mode: &PlayMode) -> TrackEndReason {
        match mode {
            PlayMode::Errored(_) => TrackEndReason::Failed,
            _ if self.replaced.load(Ordering::Acquire) => TrackEndReason::Replaced,
            PlayMode::Stop => TrackEndReason::Stopped,
            _ => TrackEndReason::Finished,
        }
    }

    fn observe(&self, position_ms: u64) -> Option<u64> {
        let previous = self.last_position_ms.swap(position_ms, Ordering::AcqRel);
        if previous != position_ms {
            self.stalled_ticks.store(0, Ordering::Release);
            return None;
        }
        let ticks = self.stalled_ticks.fetch_add(1, Ordering::AcqRel) + 1;
        (ticks == STALL_TICKS).then(|| u64::from(ticks) * millis(UPDATE_INTERVAL))
    }
}

pub fn ended_event(meta: &TrackMeta, reason: TrackEndReason, position_ms: u64) -> Out {
    Out::TrackEnded(TrackEnded {
        track_id: meta.id.clone(),
        reason: reason.into(),
        position_ms,
    })
}

pub fn status_of(mode: &PlayMode) -> PlaybackStatus {
    match mode {
        PlayMode::Play => PlaybackStatus::Playing,
        PlayMode::Pause => PlaybackStatus::Paused,
        _ => PlaybackStatus::Idle,
    }
}

pub fn player_state(id: &str, state: &TrackState, connected: bool) -> PlayerState {
    PlayerState {
        track_id: id.to_owned(),
        status: status_of(&state.playing).into(),
        position_ms: millis(state.position),
        volume: state.volume,
        connected,
    }
}

#[derive(Clone)]
pub struct Context {
    pub guild_id: u64,
    pub bus: EventBus,
    pub connected: Arc<AtomicBool>,
}

impl Context {
    fn emit(&self, event: Out) {
        self.bus.publish(self.guild_id, event);
    }
}

pub struct TrackHandler {
    ctx: Context,
    kind: TrackKind,
}

#[derive(Clone, Copy, Debug)]
enum TrackKind {
    Loading,
    Playable,
    Play,
    Pause,
    End,
    Error,
    Tick,
}

pub fn attach(handle: &TrackHandle, ctx: &Context) -> songbird::error::TrackResult<()> {
    let bindings = [
        (Event::Track(TrackEvent::Preparing), TrackKind::Loading),
        (Event::Track(TrackEvent::Playable), TrackKind::Playable),
        (Event::Track(TrackEvent::Play), TrackKind::Play),
        (Event::Track(TrackEvent::Pause), TrackKind::Pause),
        (Event::Track(TrackEvent::End), TrackKind::End),
        (Event::Track(TrackEvent::Error), TrackKind::Error),
        (Event::Periodic(UPDATE_INTERVAL, None), TrackKind::Tick),
    ];
    for (event, kind) in bindings {
        let attached = handle.add_event(
            event,
            TrackHandler {
                ctx: ctx.clone(),
                kind,
            },
        );
        tracing::debug!(
            guild_id = ctx.guild_id,
            track = %handle.uuid(),
            ?kind,
            ok = attached.is_ok(),
            "track listener attached"
        );
        attached?;
    }
    Ok(())
}

#[async_trait]
impl EventHandler for TrackHandler {
    async fn act(&self, ctx: &EventContext<'_>) -> Option<Event> {
        if let EventContext::Track(tracks) = ctx {
            for (state, handle) in *tracks {
                self.on_track(state, handle, &handle.data::<TrackMeta>());
            }
        }
        None
    }
}

impl TrackHandler {
    fn on_track(&self, state: &TrackState, handle: &TrackHandle, meta: &TrackMeta) {
        meta.record(self.kind, &state.playing);
        let event = match self.kind {
            TrackKind::Loading => Some(loading(meta)),
            TrackKind::Playable => playable(state, meta),
            TrackKind::Play => Some(played(state, meta)),
            TrackKind::Pause => Some(paused(state, meta)),
            TrackKind::End => meta.finish().then(|| {
                ended_event(
                    meta,
                    meta.end_reason(&state.playing),
                    millis(state.position),
                )
            }),
            TrackKind::Error => self.failed(state, meta),
            TrackKind::Tick => self.tick(state, meta),
        };
        self.trace(state, handle, meta, event.as_ref());
        if let Some(event) = event {
            self.ctx.emit(event);
        }
    }

    fn trace(
        &self,
        state: &TrackState,
        handle: &TrackHandle,
        meta: &TrackMeta,
        event: Option<&Out>,
    ) {
        tracing::debug!(
            guild_id = self.ctx.guild_id,
            track = %handle.uuid(),
            kind = ?self.kind,
            mode = ?state.playing,
            ready = ?state.ready,
            started = meta.started.load(Ordering::Acquire),
            emitted = ?event,
            "track event"
        );
    }

    fn failed(&self, state: &TrackState, meta: &TrackMeta) -> Option<Out> {
        self.ctx.emit(Out::TrackFailed(TrackFailed {
            track_id: meta.id.clone(),
            message: format!("{:?}", state.playing),
        }));
        meta.finish()
            .then(|| ended_event(meta, TrackEndReason::Failed, millis(state.position)))
    }

    fn tick(&self, state: &TrackState, meta: &TrackMeta) -> Option<Out> {
        let position_ms = millis(state.position);
        let connected = self.ctx.connected.load(Ordering::Acquire);
        self.ctx
            .emit(Out::PlayerUpdate(player_state(&meta.id, state, connected)));
        if state.playing != PlayMode::Play {
            return None;
        }
        meta.observe(position_ms).map(|stalled_ms| {
            Out::TrackStuck(TrackStuck {
                track_id: meta.id.clone(),
                position_ms,
                stalled_ms,
            })
        })
    }
}

fn loading(meta: &TrackMeta) -> Out {
    Out::TrackLoading(TrackLoading {
        track_id: meta.id.clone(),
    })
}

fn playable(state: &TrackState, meta: &TrackMeta) -> Option<Out> {
    let first_start = state.playing == PlayMode::Play && !meta.started.load(Ordering::Acquire);
    first_start.then(|| played(state, meta))
}

fn played(state: &TrackState, meta: &TrackMeta) -> Out {
    let track_id = meta.id.clone();
    let position_ms = millis(state.position);
    if meta.started.swap(true, Ordering::AcqRel) {
        Out::TrackResumed(TrackResumed {
            track_id,
            position_ms,
        })
    } else {
        Out::TrackStarted(TrackStarted {
            track_id,
            position_ms,
        })
    }
}

fn paused(state: &TrackState, meta: &TrackMeta) -> Out {
    Out::TrackPaused(TrackPaused {
        track_id: meta.id.clone(),
        position_ms: millis(state.position),
    })
}

pub struct VoiceHandler {
    ctx: Context,
}

impl VoiceHandler {
    pub fn new(ctx: Context) -> Self {
        Self { ctx }
    }
}

#[async_trait]
impl EventHandler for VoiceHandler {
    async fn act(&self, ctx: &EventContext<'_>) -> Option<Event> {
        let event = match ctx {
            EventContext::DriverConnect(data) => Some(self.connected(data, false)),
            EventContext::DriverReconnect(data) => Some(self.connected(data, true)),
            EventContext::DriverDisconnect(data) => Some(self.disconnected(data)),
            _ => None,
        };
        if let Some(event) = event {
            self.ctx.emit(event);
        }
        None
    }
}

impl VoiceHandler {
    fn connected(&self, data: &ConnectData<'_>, reconnect: bool) -> Out {
        self.ctx.connected.store(true, Ordering::Release);
        let channel_id = data.channel_id.0.get();
        if reconnect {
            return Out::VoiceReconnected(VoiceReconnected {
                channel_id,
                ssrc: data.ssrc,
            });
        }
        Out::VoiceConnected(VoiceConnected {
            channel_id,
            ssrc: data.ssrc,
            server: data.server.to_owned(),
        })
    }

    fn disconnected(&self, data: &DisconnectData<'_>) -> Out {
        self.ctx.connected.store(false, Ordering::Release);
        Out::VoiceDisconnected(VoiceDisconnected {
            channel_id: data.channel_id.0.get(),
            phase: phase(data.kind).into(),
            reason: data
                .reason
                .map(|reason| format!("{reason:?}"))
                .unwrap_or_default(),
            close_code: data.reason.and_then(close_code).unwrap_or_default(),
        })
    }
}

fn phase(kind: DisconnectKind) -> DisconnectPhase {
    match kind {
        DisconnectKind::Connect => DisconnectPhase::Connect,
        DisconnectKind::Reconnect => DisconnectPhase::Reconnect,
        _ => DisconnectPhase::Runtime,
    }
}

fn close_code(reason: DisconnectReason) -> Option<u32> {
    match reason {
        DisconnectReason::WsClosed(Some(code)) => Some(code as u32),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finish_reports_only_the_first_end() {
        let meta = TrackMeta::new("a".into());
        assert!(meta.finish());
        assert!(!meta.finish());
    }

    #[test]
    fn end_reason_prefers_replaced_over_stopped() {
        let meta = TrackMeta::new("a".into());
        assert_eq!(meta.end_reason(&PlayMode::Stop), TrackEndReason::Stopped);
        assert_eq!(meta.end_reason(&PlayMode::End), TrackEndReason::Finished);
        meta.mark_replaced();
        assert_eq!(meta.end_reason(&PlayMode::Stop), TrackEndReason::Replaced);
    }

    #[test]
    fn observe_flags_a_stall_once_after_two_frozen_ticks() {
        let meta = TrackMeta::new("a".into());
        assert_eq!(meta.observe(1_000), None);
        assert_eq!(meta.observe(1_000), None);
        assert_eq!(meta.observe(1_000), Some(10_000));
        assert_eq!(meta.observe(1_000), None);
        assert_eq!(meta.observe(2_000), None);
    }

    #[test]
    fn a_track_counts_as_playing_from_its_start_until_it_pauses_or_ends() {
        let meta = TrackMeta::new("a".into());
        meta.record(TrackKind::Loading, &PlayMode::Play);
        assert!(!meta.is_playing());
        meta.record(TrackKind::Playable, &PlayMode::Play);
        assert!(meta.is_playing());
        meta.record(TrackKind::Pause, &PlayMode::Pause);
        assert!(!meta.is_playing());
        meta.record(TrackKind::Tick, &PlayMode::Pause);
        assert!(!meta.is_playing());
        meta.record(TrackKind::Play, &PlayMode::Play);
        assert!(meta.is_playing());
        meta.record(TrackKind::End, &PlayMode::End);
        assert!(!meta.is_playing());
    }

    #[test]
    fn a_paused_track_that_becomes_ready_is_not_playing() {
        let meta = TrackMeta::new("a".into());
        meta.record(TrackKind::Playable, &PlayMode::Pause);
        assert!(!meta.is_playing());
    }

    fn state_in(mode: PlayMode) -> TrackState {
        TrackState {
            playing: mode,
            ..TrackState::default()
        }
    }

    #[test]
    fn playable_announces_the_first_start_once() {
        let meta = TrackMeta::new("a".into());
        let state = state_in(PlayMode::Play);
        assert!(matches!(
            playable(&state, &meta),
            Some(Out::TrackStarted(_))
        ));
        assert!(playable(&state, &meta).is_none());
        assert!(meta.started.load(Ordering::Acquire));
    }

    #[test]
    fn playable_leaves_a_paused_track_for_its_resume() {
        let meta = TrackMeta::new("a".into());
        assert!(playable(&state_in(PlayMode::Pause), &meta).is_none());
        assert!(!meta.started.load(Ordering::Acquire));
        assert!(matches!(
            played(&state_in(PlayMode::Play), &meta),
            Out::TrackStarted(_)
        ));
    }

    #[test]
    fn playable_after_a_resume_is_not_a_second_start() {
        let meta = TrackMeta::new("a".into());
        let state = state_in(PlayMode::Play);
        assert!(matches!(played(&state, &meta), Out::TrackStarted(_)));
        assert!(playable(&state, &meta).is_none());
        assert!(matches!(played(&state, &meta), Out::TrackResumed(_)));
    }
}
