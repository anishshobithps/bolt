use std::time::{SystemTime, UNIX_EPOCH};

use tokio::sync::broadcast;

use crate::proto::{SubscribeResponse, subscribe_response::Event};

const CAPACITY: usize = 4096;

#[derive(Clone)]
pub struct EventBus {
    tx: broadcast::Sender<SubscribeResponse>,
}

impl EventBus {
    pub fn new() -> Self {
        let (tx, _) = broadcast::channel(CAPACITY);
        Self { tx }
    }

    pub fn publish(&self, guild_id: u64, event: Event) {
        let _ = self.tx.send(SubscribeResponse {
            guild_id,
            timestamp_ms: now_ms(),
            event: Some(event),
        });
    }

    pub fn subscribe(&self) -> broadcast::Receiver<SubscribeResponse> {
        self.tx.subscribe()
    }
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| elapsed.as_millis() as u64)
}

pub fn millis(duration: std::time::Duration) -> u64 {
    duration.as_millis() as u64
}
