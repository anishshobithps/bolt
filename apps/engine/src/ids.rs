use std::num::NonZeroU64;

use songbird::id::{ChannelId, GuildId, UserId};

use crate::error::EngineError;

fn non_zero(value: u64, name: &'static str) -> Result<NonZeroU64, EngineError> {
    NonZeroU64::new(value).ok_or(EngineError::InvalidId(name))
}

pub fn guild(value: u64) -> Result<GuildId, EngineError> {
    non_zero(value, "guild_id").map(GuildId::from)
}

pub fn channel(value: u64) -> Result<ChannelId, EngineError> {
    non_zero(value, "channel_id").map(ChannelId::from)
}

pub fn user(value: u64) -> Result<UserId, EngineError> {
    non_zero(value, "user_id").map(UserId::from)
}
