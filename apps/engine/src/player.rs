use std::f32::consts::FRAC_PI_2;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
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

pub struct Player {
    driver: Driver,
    current: Option<TrackHandle>,
    current_dsp: bool,
    volume: f32,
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
            volume: 1.0,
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
        self.volume = options.volume;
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
                crossfade(old, handle.clone(), options.volume, options.crossfade);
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

    pub fn set_volume(&mut self, volume: f32) {
        self.volume = volume;
    }

    pub fn volume(&self) -> f32 {
        self.volume
    }

    pub fn set_bitrate(&mut self, bits: i32) {
        self.driver.set_bitrate(Bitrate::Bits(bits));
    }

    pub fn stop(&mut self) {
        self.driver.stop();
    }

    fn mark_current_replaced(&self) {
        if let Some(meta) = self.current_meta() {
            meta.mark_replaced();
        }
    }
}

fn crossfade(old: TrackHandle, new: TrackHandle, volume: f32, length: Duration) {
    tokio::spawn(async move {
        let _ = new.make_playable().result_async().await;
        let steps = (length.as_millis() / FADE_STEP.as_millis()).max(1) as u32;
        let mut ticker = tokio::time::interval(FADE_STEP);
        for step in 1..=steps {
            ticker.tick().await;
            let (fade_in, fade_out) = equal_power(step as f32 / steps as f32);
            let _ = new.set_volume(volume * fade_in);
            let _ = old.set_volume(volume * fade_out);
        }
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
    use super::*;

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
