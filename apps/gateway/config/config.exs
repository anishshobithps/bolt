import Config

config :nostrum,
  gateway_intents: [:guilds, :guild_voice_states],
  voice_auto_connect: false,
  ffmpeg: nil,
  youtubedl: nil,
  streamlink: nil

config :bolt,
  ecto_repos: [Bolt.Repo],
  start_discord: true,
  idle_timeout: :timer.minutes(5)

config :logger, :default_formatter, metadata: [:guild_id]

import_config "#{config_env()}.exs"
