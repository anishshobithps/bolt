use std::f32::consts::FRAC_PI_2;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::time::Duration;

use songbird::driver::{Bitrate, Connect, Driver};
use songbird::events::{CoreEvent, Event};
use songbird::input::Input;
use songbird::tracks::{Track, TrackHandle};
use songbird::{Config, ConnectionInfo};

use crate::bus::EventBus;
use crate::dsp::{Filters, SharedFilters};
use crate::handlers::{self, Context, TrackMeta, VoiceHandler};

const DEFAULT_BITRATE: i32 = 128_000;
const FADE_STEP: Duration = Duration::from_millis(40);
const READY_TIMEOUT: Duration = Duration::from_secs(10);

struct Level {
    volume: AtomicU32,
    fading: AtomicBool,
}

impl Level {
    fn new(volume: f32, fading: bool) -> Arc<Self> {
        Arc::new(Self {
            volume: AtomicU32::new(volume.to_bits()),
            fading: AtomicBool::new(fading),
        })
    }

    fn volume(&self) -> f32 {
        f32::from_bits(self.volume.load(Ordering::SeqCst))
    }

    fn set_volume(&self, volume: f32) {
        self.volume.store(volume.to_bits(), Ordering::SeqCst);
    }

    fn is_fading(&self) -> bool {
        self.fading.load(Ordering::SeqCst)
    }

    fn end_fade(&self) {
        self.fading.store(false, Ordering::SeqCst);
    }
}

pub struct Player {
    driver: Driver,
    current: Option<TrackHandle>,
    current_dsp: bool,
    fading_out: Option<TrackHandle>,
    level: Arc<Level>,
    filters: SharedFilters,
    ctx: Context,
}

pub struct PlayOptions {
    pub volume: f32,
    pub paused: bool,
    pub crossfade: Duration,
    pub dsp: bool,
}

impl Player {
    pub fn new(guild_id: u64, bus: EventBus) -> Self {
        let ctx = Context {
            guild_id,
            bus,
            connected: Arc::new(AtomicBool::new(false)),
        };
        let mut driver = Driver::new(Config::default().use_softclip(true));
        driver.set_bitrate(Bitrate::Bits(DEFAULT_BITRATE));
        register_voice_events(&mut driver, &ctx);
        Self {
            driver,
            current: None,
            current_dsp: false,
            fading_out: None,
            level: Level::new(1.0, false),
            filters: SharedFilters::default(),
            ctx,
        }
    }

    pub fn connect(&mut self, info: ConnectionInfo) -> Connect {
        self.driver.connect(info)
    }

    pub fn play(
        &mut self,
        input: Input,
        meta: Arc<TrackMeta>,
        options: &PlayOptions,
    ) -> songbird::error::TrackResult<TrackHandle> {
        let fading_out = self
            .current
            .clone()
            .filter(|_| !options.crossfade.is_zero() && !options.paused);
        self.mark_current_replaced();
        self.end_fade();
        self.level = Level::new(options.volume, fading_out.is_some());
        self.fading_out = fading_out.clone();
        let track_id = meta.id.clone();
        let start_volume = if fading_out.is_some() {
            0.0
        } else {
            options.volume
        };
        let track = Track::new_with_data(input, meta).volume(start_volume);
        let track = if options.paused { track.pause() } else { track };
        let handle = match fading_out {
            Some(old) => {
                let handle = self.driver.play(track);
                crossfade(old, handle.clone(), self.level.clone(), options.crossfade);
                handle
            }
            None => self.driver.play_only(track),
        };
        tracing::debug!(
            guild_id = self.ctx.guild_id,
            track = %handle.uuid(),
            %track_id,
            paused = options.paused,
            "track handed to driver"
        );
        handlers::attach(&handle, &self.ctx)?;
        self.current = Some(handle.clone());
        self.current_dsp = options.dsp;
        tracing::debug!(guild_id = self.ctx.guild_id, track = %handle.uuid(), "track is current");
        Ok(handle)
    }

    pub fn current(&self) -> Option<TrackHandle> {
        self.current.clone()
    }

    pub fn current_meta(&self) -> Option<Arc<TrackMeta>> {
        self.current.as_ref().map(TrackHandle::data::<TrackMeta>)
    }

    pub fn filters(&self) -> SharedFilters {
        self.filters.clone()
    }

    pub fn set_filters(&mut self, filters: Filters) -> bool {
        self.filters.set(filters);
        filters.active() && !self.current_dsp && self.current.is_some()
    }

    pub fn is_connected(&self) -> bool {
        self.ctx.connected.load(Ordering::Acquire)
    }

    pub fn is_playing(&self) -> bool {
        self.is_connected() && self.current_meta().is_some_and(|meta| meta.is_playing())
    }

    pub fn set_volume(&mut self, volume: f32) {
        self.level.set_volume(volume);
        if self.level.is_fading() {
            return;
        }
        if let Some(handle) = &self.current {
            let _ = handle.set_volume(volume);
        }
    }

    pub fn volume(&self) -> f32 {
        self.level.volume()
    }

    pub fn end_fade(&mut self) {
        self.level.end_fade();
        if let Some(old) = self.fading_out.take() {
            let _ = old.stop();
        }
    }

    pub fn set_bitrate(&mut self, bits: i32) {
        self.driver.set_bitrate(Bitrate::Bits(bits));
    }

    pub fn stop(&mut self) {
        self.end_fade();
        self.driver.stop();
        self.current = None;
    }

    fn mark_current_replaced(&self) {
        if let Some(meta) = self.current_meta() {
            meta.mark_replaced();
        }
    }
}

fn crossfade(old: TrackHandle, new: TrackHandle, level: Arc<Level>, length: Duration) {
    tokio::spawn(async move {
        let _ = tokio::time::timeout(READY_TIMEOUT, new.make_playable_async()).await;
        let steps = (length.as_millis() / FADE_STEP.as_millis()).max(1) as u32;
        let mut ticker = tokio::time::interval(FADE_STEP);
        for step in 1..=steps {
            ticker.tick().await;
            if !level.is_fading() {
                break;
            }
            let volume = level.volume();
            let (fade_in, fade_out) = equal_power(step as f32 / steps as f32);
            let _ = new.set_volume(volume * fade_in);
            let _ = old.set_volume(volume * fade_out);
        }
        level.end_fade();
        let _ = new.set_volume(level.volume());
        let _ = old.stop();
    });
}

fn equal_power(progress: f32) -> (f32, f32) {
    let angle = progress.clamp(0.0, 1.0) * FRAC_PI_2;
    (angle.sin(), angle.cos())
}

fn register_voice_events(driver: &mut Driver, ctx: &Context) {
    for event in [
        CoreEvent::DriverConnect,
        CoreEvent::DriverReconnect,
        CoreEvent::DriverDisconnect,
    ] {
        driver.add_global_event(Event::Core(event), VoiceHandler::new(ctx.clone()));
    }
}

#[cfg(test)]
mod tests {
    use songbird::input::HttpRequest;

    use super::*;

    fn player_mid_crossfade() -> Player {
        let mut player = Player::new(1, EventBus::new());
        for (id, crossfade) in [("a", 0), ("b", 6)] {
            let options = PlayOptions {
                volume: 1.0,
                paused: false,
                crossfade: Duration::from_secs(crossfade),
                dsp: false,
            };
            let input = HttpRequest::new(reqwest::Client::new(), String::new()).into();
            player
                .play(input, TrackMeta::new(id.into()), &options)
                .unwrap();
        }
        player
    }

    #[tokio::test(start_paused = true)]
    async fn a_volume_set_during_a_crossfade_survives_it() {
        let mut player = player_mid_crossfade();
        assert!(player.level.is_fading());
        player.set_volume(0.3);
        assert!(player.level.is_fading());
        tokio::time::sleep(READY_TIMEOUT + Duration::from_secs(7)).await;
        assert!(!player.level.is_fading());
        assert_eq!(player.volume(), 0.3);
    }

    #[tokio::test]
    async fn ending_a_fade_early_lets_go_of_the_old_track() {
        let mut player = player_mid_crossfade();
        assert!(player.fading_out.is_some());
        player.end_fade();
        assert!(!player.level.is_fading());
        assert!(player.fading_out.is_none());
        assert_eq!(player.current_meta().unwrap().id, "b");
    }

    #[tokio::test]
    async fn a_stopped_player_has_no_current_track() {
        let mut player = player_mid_crossfade();
        player.stop();
        assert!(player.current().is_none());
        assert!(!player.is_playing());
    }

    #[test]
    fn equal_power_keeps_the_combined_power_constant() {
        for step in 0..=10 {
            let (fade_in, fade_out) = equal_power(step as f32 / 10.0);
            assert!((fade_in * fade_in + fade_out * fade_out - 1.0).abs() < 1e-5);
        }
        assert_eq!(equal_power(0.0), (0.0, 1.0));
        let (end_in, end_out) = equal_power(1.0);
        assert!((end_in - 1.0).abs() < 1e-6 && end_out.abs() < 1e-6);
    }
}
