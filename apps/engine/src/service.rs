use std::pin::Pin;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use reqwest::header::{HeaderMap, HeaderName, HeaderValue};
use songbird::ConnectionInfo;
use songbird::input::{HttpRequest, Input};
use songbird::tracks::{TrackHandle, TrackResult};
use tokio_stream::wrappers::BroadcastStream;
use tokio_stream::{Stream as EventStream, StreamExt};
use tonic::{Request, Response, Status};

use crate::bus::{EventBus, millis};
use crate::dsp;
use crate::error::EngineError;
use crate::handlers::{TrackMeta, ended_event, player_state};
use crate::http::HttpClients;
use crate::ids;
use crate::player::PlayOptions;
use crate::proto::engine_service_server::EngineService;
use crate::proto::subscribe_response::Event as Out;
use crate::proto::*;
use crate::registry::Registry;

const STATS_INTERVAL: Duration = Duration::from_secs(30);
const DRAIN_POLL: Duration = Duration::from_millis(500);
const REPLY_TIMEOUT: Duration = Duration::from_secs(4);
const MIN_BITRATE: u32 = 8_000;
const MAX_BITRATE: u32 = 512_000;
const DEFAULT_VOLUME: f32 = 1.0;
const MAX_VOLUME: f32 = 5.0;
const MAX_CROSSFADE_MS: u32 = 12_000;

type Reply<T> = Result<Response<T>, Status>;

#[derive(Clone)]
pub struct Engine {
    registry: Arc<Registry>,
    bus: EventBus,
    http: Arc<HttpClients>,
    started: Instant,
    draining: Arc<AtomicBool>,
}

impl Engine {
    pub fn new() -> Self {
        let bus = EventBus::new();
        Self {
            registry: Arc::new(Registry::new(bus.clone())),
            bus,
            http: Arc::new(HttpClients::new()),
            started: Instant::now(),
            draining: Arc::new(AtomicBool::new(false)),
        }
    }

    pub async fn drain(&self, window: Duration) {
        self.draining.store(true, Ordering::Release);
        self.publish_stats();
        let deadline = tokio::time::Instant::now() + window;
        while tokio::time::Instant::now() < deadline && self.registry.len() > 0 {
            tokio::time::sleep(DRAIN_POLL).await;
        }
        tracing::info!(remaining = self.registry.len(), "drain finished");
    }

    fn is_draining(&self) -> bool {
        self.draining.load(Ordering::Acquire)
    }

    fn publish_stats(&self) {
        self.bus.publish(0, Out::EngineStats(self.stats()));
    }

    pub fn spawn_stats_ticker(&self) {
        let engine = self.clone();
        tokio::spawn(async move {
            let mut interval = tokio::time::interval(STATS_INTERVAL);
            loop {
                interval.tick().await;
                engine.publish_stats();
            }
        });
    }

    fn stats(&self) -> EngineStats {
        let (players, playing_players) = self.registry.counts();
        EngineStats {
            players,
            playing_players,
            uptime_ms: millis(self.started.elapsed()),
            draining: self.is_draining(),
        }
    }

    fn current(&self, guild_id: u64) -> Result<TrackHandle, EngineError> {
        self.registry
            .with(guild_id, |player| player.current())?
            .ok_or(EngineError::NothingPlaying(guild_id))
    }

    fn input(&self, stream: Stream) -> Result<Input, EngineError> {
        let headers = header_map(&stream.headers)?;
        let client = self.http.for_source(&stream.source_address)?;
        Ok(HttpRequest::new_with_headers(client, stream.url, headers).into())
    }
}

async fn answered<T>(reply: impl Future<Output = TrackResult<T>>) -> Result<T, EngineError> {
    tokio::time::timeout(REPLY_TIMEOUT, reply)
        .await
        .map_err(|_| EngineError::Unresponsive)?
        .map_err(EngineError::from)
}

fn header_map(
    headers: &std::collections::HashMap<String, String>,
) -> Result<HeaderMap, EngineError> {
    headers
        .iter()
        .map(|(name, value)| {
            let name = HeaderName::try_from(name.as_str())
                .map_err(|_| EngineError::InvalidHeader(name.clone()))?;
            let value = HeaderValue::try_from(value.as_str())
                .map_err(|_| EngineError::InvalidHeader(name.to_string()))?;
            Ok((name, value))
        })
        .collect()
}

fn connection_info(request: ConnectRequest) -> Result<ConnectionInfo, EngineError> {
    Ok(ConnectionInfo {
        channel_id: ids::channel(request.channel_id)?,
        endpoint: request.endpoint,
        guild_id: ids::guild(request.guild_id)?,
        session_id: request.session_id,
        token: request.token,
        user_id: ids::user(request.user_id)?,
    })
}

fn filters_of(requested: Filters) -> dsp::Filters {
    dsp::Filters {
        eq: dsp::Eq::parse(&requested.eq),
        normalize: requested.normalize,
        compressor: requested.compressor,
    }
}

fn clamp_volume(requested: f32) -> f32 {
    if requested.is_finite() {
        requested.clamp(0.0, MAX_VOLUME)
    } else {
        DEFAULT_VOLUME
    }
}

#[tonic::async_trait]
impl EngineService for Engine {
    type SubscribeStream =
        Pin<Box<dyn EventStream<Item = Result<SubscribeResponse, Status>> + Send>>;

    async fn connect(&self, request: Request<ConnectRequest>) -> Reply<ConnectResponse> {
        if self.is_draining() {
            return Err(Status::unavailable("engine is draining"));
        }
        let request = request.into_inner();
        let guild_id = request.guild_id;
        let info = connection_info(request)?;
        let connecting = self
            .registry
            .with_or_create(guild_id, |player| player.connect(info));
        connecting.await.map_err(EngineError::from)?;
        Ok(Response::new(ConnectResponse {}))
    }

    async fn disconnect(&self, request: Request<DisconnectRequest>) -> Reply<DisconnectResponse> {
        let guild_id = request.into_inner().guild_id;
        let meta = self
            .registry
            .remove(guild_id)
            .and_then(|player| player.current_meta());
        if let Some(meta) = meta.filter(|meta| meta.finish()) {
            self.bus.publish(
                guild_id,
                ended_event(&meta, TrackEndReason::Disconnected, 0),
            );
        }
        Ok(Response::new(DisconnectResponse {}))
    }

    async fn play(&self, request: Request<PlayRequest>) -> Reply<PlayResponse> {
        let request = request.into_inner();
        let guild_id = request.guild_id;
        let track = request.track.ok_or(EngineError::Missing("track"))?;
        let stream = request.stream.ok_or(EngineError::Missing("stream"))?;
        let filters = self.registry.with(guild_id, |player| player.filters())?;
        let dsp = filters.get().active();
        let input = self.input(stream)?;
        let input = if dsp {
            dsp::prepare(input, filters).await?
        } else {
            input
        };
        let options = PlayOptions {
            volume: request.volume.map_or(DEFAULT_VOLUME, clamp_volume),
            paused: request.paused,
            crossfade: Duration::from_millis(request.crossfade_ms.min(MAX_CROSSFADE_MS).into()),
            dsp,
        };
        let meta = TrackMeta::new(track.id);
        let handle = self
            .registry
            .with(guild_id, |player| player.play(input, meta, &options))?
            .map_err(EngineError::from)?;
        if request.start_ms > 0 {
            let _ = handle.seek(Duration::from_millis(request.start_ms));
        }
        Ok(Response::new(PlayResponse {}))
    }

    async fn pause(&self, request: Request<PauseRequest>) -> Reply<PauseResponse> {
        let guild_id = request.into_inner().guild_id;
        self.registry.with(guild_id, |player| player.end_fade())?;
        self.current(guild_id)?.pause().map_err(EngineError::from)?;
        Ok(Response::new(PauseResponse {}))
    }

    async fn resume(&self, request: Request<ResumeRequest>) -> Reply<ResumeResponse> {
        let guild_id = request.into_inner().guild_id;
        self.current(guild_id)?.play().map_err(EngineError::from)?;
        Ok(Response::new(ResumeResponse {}))
    }

    async fn stop(&self, request: Request<StopRequest>) -> Reply<StopResponse> {
        let guild_id = request.into_inner().guild_id;
        self.registry.with(guild_id, |player| player.stop())?;
        Ok(Response::new(StopResponse {}))
    }

    async fn seek(&self, request: Request<SeekRequest>) -> Reply<SeekResponse> {
        let request = request.into_inner();
        let handle = self.current(request.guild_id)?;
        let target = Duration::from_millis(request.position_ms);
        let reached = answered(handle.seek_async(target)).await?;
        let position_ms = millis(reached);
        let track_id = handle.data::<TrackMeta>().id.clone();
        self.bus.publish(
            request.guild_id,
            Out::TrackSeeked(TrackSeeked {
                track_id,
                position_ms,
            }),
        );
        Ok(Response::new(SeekResponse { position_ms }))
    }

    async fn set_volume(&self, request: Request<SetVolumeRequest>) -> Reply<SetVolumeResponse> {
        let request = request.into_inner();
        let volume = clamp_volume(request.volume);
        self.registry
            .with(request.guild_id, |player| player.set_volume(volume))?;
        self.bus.publish(
            request.guild_id,
            Out::VolumeChanged(VolumeChanged { volume }),
        );
        Ok(Response::new(SetVolumeResponse {}))
    }

    async fn set_bitrate(&self, request: Request<SetBitrateRequest>) -> Reply<SetBitrateResponse> {
        let request = request.into_inner();
        let bits = request.bitrate_bps.clamp(MIN_BITRATE, MAX_BITRATE) as i32;
        self.registry
            .with(request.guild_id, |player| player.set_bitrate(bits))?;
        Ok(Response::new(SetBitrateResponse {}))
    }

    async fn set_filters(&self, request: Request<SetFiltersRequest>) -> Reply<SetFiltersResponse> {
        let request = request.into_inner();
        let filters = filters_of(request.filters.unwrap_or_default());
        let restart_required = self
            .registry
            .with(request.guild_id, |player| player.set_filters(filters))?;
        Ok(Response::new(SetFiltersResponse { restart_required }))
    }

    async fn get_player(&self, request: Request<GetPlayerRequest>) -> Reply<GetPlayerResponse> {
        let guild_id = request.into_inner().guild_id;
        let (handle, connected, volume) = self.registry.with(guild_id, |player| {
            (player.current(), player.is_connected(), player.volume())
        })?;
        let state = match handle {
            Some(handle) => {
                let info = answered(handle.get_info()).await.ok();
                let id = handle.data::<TrackMeta>().id.clone();
                info.map(|info| player_state(&id, &info, connected))
            }
            None => None,
        };
        let state = state.unwrap_or(PlayerState {
            status: PlaybackStatus::Idle.into(),
            volume,
            connected,
            ..PlayerState::default()
        });
        Ok(Response::new(GetPlayerResponse { state: Some(state) }))
    }

    async fn get_stats(&self, _: Request<GetStatsRequest>) -> Reply<GetStatsResponse> {
        Ok(Response::new(GetStatsResponse {
            stats: Some(self.stats()),
        }))
    }

    async fn subscribe(&self, _: Request<SubscribeRequest>) -> Reply<Self::SubscribeStream> {
        let events = BroadcastStream::new(self.bus.subscribe())
            .filter_map(Result::ok)
            .map(Ok);
        Ok(Response::new(Box::pin(events)))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn zero_volume_mutes_instead_of_resetting() {
        assert_eq!(clamp_volume(0.0), 0.0);
        assert_eq!(clamp_volume(0.5), 0.5);
        assert_eq!(clamp_volume(9.0), MAX_VOLUME);
        assert_eq!(clamp_volume(-1.0), 0.0);
        assert_eq!(clamp_volume(f32::NAN), DEFAULT_VOLUME);
    }

    #[tokio::test(start_paused = true)]
    async fn a_player_that_never_answers_is_reported_instead_of_waited_for() {
        let silent = std::future::pending::<TrackResult<()>>();
        assert!(matches!(
            answered(silent).await,
            Err(EngineError::Unresponsive)
        ));
        assert!(answered(async { Ok(()) }).await.is_ok());
    }

    #[tokio::test(start_paused = true)]
    async fn a_disconnected_player_never_blocks_stats_or_draining() {
        let engine = Engine::new();
        let input: Input = HttpRequest::new(reqwest::Client::new(), String::new()).into();
        let options = PlayOptions {
            volume: DEFAULT_VOLUME,
            paused: false,
            crossfade: Duration::ZERO,
            dsp: false,
        };
        engine
            .registry
            .with_or_create(1, |player| {
                player.play(input, TrackMeta::new("a".into()), &options)
            })
            .unwrap();
        let stats = engine.stats();
        assert_eq!((stats.players, stats.playing_players), (1, 0));
        let window = Duration::from_secs(2);
        let drained = tokio::time::timeout(window * 3, engine.drain(window)).await;
        assert!(drained.is_ok());
        assert!(engine.stats().draining);
    }

    #[test]
    fn a_missing_play_volume_means_full_volume() {
        assert_eq!(None.map_or(DEFAULT_VOLUME, clamp_volume), DEFAULT_VOLUME);
        assert_eq!(Some(0.0).map_or(DEFAULT_VOLUME, clamp_volume), 0.0);
    }
}
