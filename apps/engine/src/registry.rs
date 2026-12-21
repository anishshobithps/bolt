use dashmap::DashMap;

use crate::bus::EventBus;
use crate::error::EngineError;
use crate::player::Player;

pub struct Registry {
    players: DashMap<u64, Player>,
    bus: EventBus,
}

impl Registry {
    pub fn new(bus: EventBus) -> Self {
        Self {
            players: DashMap::new(),
            bus,
        }
    }

    pub fn with_or_create<T>(&self, guild_id: u64, action: impl FnOnce(&mut Player) -> T) -> T {
        let mut player = self
            .players
            .entry(guild_id)
            .or_insert_with(|| Player::new(guild_id, self.bus.clone()));
        action(&mut player)
    }

    pub fn with<T>(
        &self,
        guild_id: u64,
        action: impl FnOnce(&mut Player) -> T,
    ) -> Result<T, EngineError> {
        let mut player = self
            .players
            .get_mut(&guild_id)
            .ok_or(EngineError::NoPlayer(guild_id))?;
        Ok(action(&mut player))
    }

    pub fn len(&self) -> usize {
        self.players.len()
    }

    pub fn remove(&self, guild_id: u64) -> Option<Player> {
        self.players.remove(&guild_id).map(|(_, player)| player)
    }

    pub fn counts(&self) -> (u32, u32) {
        let playing = self.players.iter().filter(|player| player.is_playing());
        (self.players.len() as u32, playing.count() as u32)
    }
}
