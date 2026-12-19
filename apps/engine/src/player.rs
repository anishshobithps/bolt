use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use songbird::driver::{Bitrate, Connect, Driver};
use songbird::events::{CoreEvent, Event};
use songbird::input::Input;
use songbird::tracks::{Track, TrackHandle};
use songbird::{Config, ConnectionInfo};

use crate::bus::EventBus;
use crate::handlers::{self, Context, TrackMeta, VoiceHandler};

const DEFAULT_BITRATE: i32 = 128_000;

pub struct Player {
    driver: Driver,
    current: Option<TrackHandle>,
    volume: f32,
    ctx: Context,
}

pub struct PlayOptions {
    pub volume: f32,
    pub paused: bool,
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
            volume: 1.0,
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
        self.mark_current_replaced();
        self.volume = options.volume;
        let track_id = meta.id.clone();
        let track = Track::new_with_data(input, meta).volume(options.volume);
        let track = if options.paused { track.pause() } else { track };
        let handle = self.driver.play_only(track);
        tracing::debug!(
            guild_id = self.ctx.guild_id,
            track = %handle.uuid(),
            %track_id,
            paused = options.paused,
            "track handed to driver"
        );
        handlers::attach(&handle, &self.ctx)?;
        self.current = Some(handle.clone());
        tracing::debug!(guild_id = self.ctx.guild_id, track = %handle.uuid(), "track is current");
        Ok(handle)
    }

    pub fn current(&self) -> Option<TrackHandle> {
        self.current.clone()
    }

    pub fn current_meta(&self) -> Option<Arc<TrackMeta>> {
        self.current.as_ref().map(TrackHandle::data::<TrackMeta>)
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

fn register_voice_events(driver: &mut Driver, ctx: &Context) {
    for event in [
        CoreEvent::DriverConnect,
        CoreEvent::DriverReconnect,
        CoreEvent::DriverDisconnect,
    ] {
        driver.add_global_event(Event::Core(event), VoiceHandler::new(ctx.clone()));
    }
}
