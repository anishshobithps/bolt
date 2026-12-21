# Bolt architecture

Bolt is a Discord music bot built from three services that talk gRPC. Setup and every
setting are in [setup.md](setup.md).

## Services

```mermaid
flowchart LR
  discord([Discord gateway]) <-->|WSS| gateway
  subgraph bolt [Bolt]
    gateway["gateway · Elixir<br/>commands, queues, owners"]
    engine["engine · Rust<br/>voice, DAVE, DSP, Opus"]
    resolver["resolver · Go<br/>search, streams, IP rotation"]
  end
  gateway -->|control| engine
  engine -->|events| gateway
  gateway -->|lookups| resolver
  gateway --- postgres[("Postgres<br/>settings, queues")]
  resolver --- redis[("Redis<br/>shared cache")]
  resolver -->|InnerTube, yt-dlp| sites([YouTube and other sites])
  engine -->|HTTPS range reads| cdn([Media CDNs])
  engine <-->|WSS + UDP, DAVE| voice([Discord voice])
  cli[bolt CLI] -.-> engine
  cli -.-> resolver
```

| Service | Owns | Why this language |
| --- | --- | --- |
| `apps/gateway` (Elixir) | Discord, slash commands, one player process per guild, persistence | Each guild is a cheap, supervised process; a crash restarts one player and nothing else |
| `apps/engine` (Rust) | Voice, DAVE, decoding, filters, Opus | Audio runs on a 20 ms clock with no GC pauses |
| `apps/resolver` (Go) | Search, metadata, stream URLs, caches, yt-dlp | Network calls and subprocesses; ships as one static binary |
| `apps/cli` (Go) | Operator dashboard and commands | Bubble Tea and Lip Gloss, reusing the generated gRPC clients |

Only the gateway holds the bot token. Postgres and Redis are optional: without them the
bot runs entirely in memory.

## Playing a track

```mermaid
sequenceDiagram
  actor U as User
  participant G as gateway
  participant R as resolver
  participant E as engine
  participant D as Discord
  U->>G: /play query
  G->>R: Resolve
  R-->>G: tracks
  G->>D: join voice channel
  D-->>G: voice state and server update
  G->>E: Connect(session, token, endpoint)
  G->>R: ResolveStream
  R-->>G: URL, headers, source address
  G->>E: Play(track, stream, volume, crossfade)
  E->>D: Opus over UDP, DAVE encrypted
  E-->>G: TrackStarted, PlayerUpdate, TrackEnded
  G->>R: ResolveStream for the next track
```

The last call warms the cache, so the next track starts without a cold lookup.

## Gateway

- **Players.** One `GenServer` per guild, found through a `Registry` and started under a
  `PartitionSupervisor`, so lookups and spawns never queue behind one process.
- **Queue.** A zipper: capped history, the current track and an Erlang `:queue` of what's
  next. Append, play-next, advance and back are amortised O(1); the queue holds up to
  5,000 tracks.
- **Engine nodes.** Engines come from `BOLT_ENGINE_NODES` or `BOLT_ENGINE_DNS`, re-resolved
  every 5 s. A new guild goes to the node with the fewest guilds, then the fewest playing.
  When a node drains or fails, its guilds move and resume from their last position.
- **Failures.** A track that can't be loaded is dropped, even in a loop, so it can't be
  retried forever. When the resolver or the engine can't be reached, the queue is kept and
  the player retries every 3 s. A paused player stays paused when its guild moves.
- **Persistence.** With `BOLT_DATABASE_URL`, settings and queues are saved to Postgres and
  queues come back after a restart. `Store.Migrator` retries migrations with backoff, so
  the gateway boots while Postgres is down. Writes are coalesced per guild, touch only the
  changed fields, and stay queued until the database answers.
- **Owners.** On every READY the gateway reads the application from Discord. The owner is
  the user who owns the app, or for a team app the team owner and its admins. Only they
  can run `/owner`.

### Commands

| Group | Commands |
| --- | --- |
| Playback | `/play`, `/skip`, `/back`, `/pause`, `/resume`, `/stop`, `/leave`, `/nowplaying`, `/seek`, `/loop` |
| `/queue` | `show`, `shuffle`, `remove`, `move` |
| `/sound` | `show`, `volume`, `filters`, `crossfade`, `gapless` |
| `/help` | every command, generated from the definitions |
| `/owner` | `status`, `routes`, `free`, `refresh` |

Commands register on every READY, globally or in `BOLT_DEV_GUILD_ID`. `/owner refresh`
registers them again on demand. `/help` and `/owner` reply privately, and `/owner` is
hidden from members without Administrator.

While the bot is in a voice channel, only members in that channel can control it, with
commands or with the player's buttons. Anyone can look with `/nowplaying`, `/queue show`
and `/sound show`. `/play` from another channel moves the bot only when nobody else is in
the bot's channel.

## Engine

- **Voice.** songbird 0.6.1 with the `driver` feature handles the voice WebSocket, UDP,
  RTP, transport encryption, DAVE (through `davey`) and reconnects.
- **Pass-through.** The resolver prefers 48 kHz Opus, which on YouTube is format 251.
  When nothing touches the samples, songbird forwards the original packets with no decode
  and no re-encode. Volume other than 100%, a crossfade or a filter switches to decode,
  mix and re-encode.
- **Filters.** A SIMD-friendly chain on `f32` samples: a biquad EQ preset computed in `f64`, a loudness normalizer aiming at
  -14 LUFS, and a soft-knee compressor. Turning filters on restarts the current track at
  its position so it leaves pass-through.
- **Blending.** Crossfade overlaps the end of a track with the next by up to 12 s.
  Gapless starts the next track 250 ms early. Live, looped and short tracks never blend.
  A volume change applies during the blend, and a pause ends it.
- **Bitrate.** The encoder follows the voice channel's bitrate, 64 to 384 kbps.
- **Stats.** Playing players are counted from track events. songbird only answers questions
  about a track while voice is connected, so a query waits at most 4 s for it.
- **Draining.** On `SIGTERM` the engine reports itself draining for
  `BOLT_ENGINE_DRAIN_SECONDS`, the gateway moves its guilds, and then it stops.

## Resolver

```mermaid
flowchart LR
  call[Resolve or ResolveStream] --> lru{in-memory LRU}
  lru -->|hit| done([reply])
  lru -->|miss| flight[singleflight]
  flight --> shared{Redis}
  shared -->|hit| done
  shared -->|miss| sources[youtube, then ytdlp]
  sources --> done
```

| Layer | Holds | Lifetime |
| --- | --- | --- |
| In-memory LRU | 2,048 searches, 4,096 streams per replica | 10 min for searches, until the URL expires for streams |
| `singleflight` | one lookup in flight per key | the call, with its own 30 s timeout |
| Redis (optional) | the same entries, shared by every replica | the same TTLs; a call that takes over 250 ms counts as a miss |

- **Sources.** Each source is a package under `internal/source/` implementing
  `source.Source`. `BOLT_SOURCES` sets the order; the first success wins and a failure
  falls through to the next. A new source is one package and one line in `catalog()`.
- **youtube.** Native InnerTube search and video metadata over pooled HTTP/2: about 0.6 s
  per search and 0.2 s per link.
- **ytdlp.** Streams, playlists (capped by `BOLT_PLAYLIST_LIMIT`) and every other site.
  Each run gets its own process group, one retry on transient errors, and at most 8 run
  at once. Deno solves YouTube's JavaScript challenges.
- **IP rotation.** With `BOLT_IP_BLOCKS` set, requests spread across an IPv4 or IPv6
  block and a rate-limited address is set aside. Strategies: `rotate-on-ban`,
  `load-balance`, `nano-switch`, `rotating-nano-switch`. YouTube signs the requester's IP
  into each URL, so `Stream.source_address` tells the engine which address to download
  from. Respect each platform's terms.

## Wire protocol

- proto3 contracts in `proto/bolt/v1/`, checked by `buf lint` and `buf breaking`.
- Rust generates its code in `build.rs`; Go and Elixir come from `buf generate`.
  Generated code isn't committed.
- The engine streams every event to the gateway over one `Subscribe` call, which the
  gateway reopens after an engine restart.

| Event | When |
| --- | --- |
| `TrackLoading`, `TrackStarted`, `TrackResumed`, `TrackPaused`, `TrackSeeked` | playback changes |
| `TrackEnded` | `FINISHED`, `STOPPED`, `REPLACED`, `FAILED` or `DISCONNECTED` |
| `TrackFailed`, `TrackStuck` | a decode or network error; no progress for 10 s |
| `PlayerUpdate` | every 5 s: position, status, volume, connected |
| `VoiceConnected`, `VoiceReconnected`, `VoiceDisconnected` | voice session changes |
| `EngineStats` | every 30 s: players, playing players, uptime, draining |

## Operations

- **CLI.** `mise run cli` opens a live dashboard of engine nodes and the resolver, with
  search and freeing banned addresses. `bolt status`, `search`, `routes` and `free` run
  once and exit.
- **Discord.** `/owner status`, `/owner routes`, `/owner free` and `/owner refresh` cover
  the same ground from a server.
- **Health.** Engine and resolver serve the gRPC health protocol, which Kubernetes probes.

## Pinned versions

| Tool / crate / package | Version |
| --- | --- |
| Erlang/OTP · Elixir | 29.2 · 1.20.5 |
| Rust · Go | 1.100.1 · 1.27.5 |
| protoc · buf | 37.0 · 1.76.0 |
| songbird · symphonia | 0.6.1 · 0.5.5 |
| tonic · prost · tokio | 0.14.11 · 0.14.6 · 1.54.2 |
| grpc-go · protobuf-go · go-redis | 1.86.0 · 1.36.12 · 9.24.1 |
| bubbletea · lipgloss · bubbles | 1.3.11 · 1.1.1 · 1.0.1 |
| nostrum · ecto_sql · postgrex | 0.10.4 · 3.15 · 0.23 |
| Postgres · Redis | 17 · 8 |
| yt-dlp · deno | 2026.12.12 · 2.9.9 |

## Open items

- `EngineStats.playing_players` now counts from track events. Confirm it on a live voice call.
- Live streams arrive as HLS and need songbird's `HlsRequest` in the engine.
- Spotify, Apple Music and Deezer, matched to playable streams by ISRC or title.
