# Bolt architecture

Bolt is a Discord music bot written from scratch. It speaks its own wire protocol and is
not Lavalink-compatible. Versions were researched and pinned on 2026-12-19. To install
and run it, see [setup.md](setup.md).

## Services

```
            Discord gateway (WSS)                    Discord voice (WSS + UDP, DAVE)
                    │                                              ▲
                    ▼                                              │
  ┌──────────────────────────────┐   gRPC    ┌──────────────────────────────┐
  │ gateway  (Elixir / OTP)      │ ────────▶ │ engine  (Rust)               │
  │ slash commands, queues,      │ ◀──────── │ voice, DAVE E2EE, decode,    │
  │ one process per guild        │  events   │ mix, Opus encode, RTP        │
  └──────────────────────────────┘           └──────────────────────────────┘
                    │ gRPC                                 ▲ HTTPS range reads
                    ▼                                      │
  ┌──────────────────────────────┐                         │
  │ resolver (Go)                │ ── stream URL + headers ┘
  │ search, metadata, playable   │
  │ URLs, caches, yt-dlp         │
  └──────────────────────────────┘
```

| Service | Language | Owns | Why this language |
| --- | --- | --- | --- |
| `apps/gateway` | Elixir 1.20.5 on OTP 29.2 | State: slash commands, queues, one process per guild | Each guild is a cheap, isolated process, and a crashed player restarts without touching the others. Nostrum handles sharding, rate limits and the cache. |
| `apps/engine` | Rust 1.100.1 | Sound: voice, DAVE, decoding, Opus | Audio runs on a 20 ms clock with no garbage collector pauses. Rust also has the most mature DAVE library outside Discord's own C++. |
| `apps/resolver` | Go 1.27.5 | Sources: search, metadata, stream URLs | The work is network calls, subprocesses and caches. Goroutines and `singleflight` fit that, and it ships as one static binary. |

Only the gateway holds the bot token. For each guild it hands the engine a `session_id`,
`token` and `endpoint`, the same split Lavalink uses.

## Voice encryption (DAVE)

Since March 2026, Discord rejects voice connections that don't speak DAVE, bots
included. DAVE adds MLS group key exchange (RFC 9420), voice gateway opcodes 21 to 31
and per-frame AES-GCM on top of the transport encryption.

The engine uses the `driver` feature of songbird 0.6.1. Songbird added DAVE in 0.6.0
through the pure-Rust `davey` crate, and it handles the rest of voice too: the
WebSocket, UDP hole-punching, RTP, transport encryption and reconnects.

Rejected:

- `discord/libdave`, Discord's C++ reference. It needs FFI and a hand-written voice
  transport.
- Nostrum's own voice. DAVE landed on its master branch in November 2026 but isn't in a
  Hex release, and the BEAM is the wrong place for a 20 ms audio loop.

Songbird pins `davey 0.1.x`, `symphonia 0.5.x` and `reqwest 0.12.x`. The engine stays
on those so its types match songbird's, even though symphonia 0.6.1 and reqwest 0.13.5
are out.

## Audio quality

1. **Opus at the source.** The resolver asks yt-dlp for
   `bestaudio[acodec=opus][asr=48000]`. On YouTube that is format 251: 48 kHz Opus in
   WebM at 130 to 160 kbps.
2. **Pass-through.** Discord voice is 48 kHz stereo Opus. When the input already
   matches and nothing touches the samples, songbird forwards the original packets with
   no decode and no re-encode. Any volume other than 100%, a second track or a filter
   forces a decode, mix and re-encode, so 100% stays the default.
3. **Channel bitrate.** After joining, the gateway reads the channel's bitrate from the
   guild cache (64 kbps by default, 384 kbps at server level 3) and sets the encoder to
   it. Songbird's own default is 128 kbps.
4. **Clean re-encodes.** Mixing happens in `f32`. Sources that aren't 48 kHz go through
   `rubato`'s sinc resampler, and a soft clipper (`use_softclip`) keeps loud output from
   clipping hard.

## Wire protocol

The services talk gRPC, with proto3 contracts in `proto/bolt/v1/`.

- **proto3, not Editions.** `prost` still panics on `edition = "2023"`
  (tokio-rs/prost#1031), and `protoc-gen-elixir` 0.17 only emits proto3. `optional`
  covers field presence where it matters.
- **Checks.** `buf` lints with the STANDARD rules and checks each file for breaking
  changes.
- **Codegen.** Rust generates its code in `build.rs` with `tonic-prost-build` 0.14.11.
  Go and Elixir come from `buf generate` (`protoc-gen-go` 1.36.12,
  `protoc-gen-go-grpc` 1.6.2, `protoc-gen-elixir` 0.17.1). Generated code isn't
  committed, and `mise run dev` regenerates it.
- **Events.** The engine streams events to the gateway over one long-lived `Subscribe`
  call. After an engine restart the gateway resubscribes, and every player rejoins voice
  and resumes from its last reported position.

| Engine event | When |
| --- | --- |
| `TrackLoading` | the HTTP source is opening and being probed |
| `TrackStarted` / `TrackResumed` | first play / play after a pause |
| `TrackPaused`, `TrackSeeked`, `VolumeChanged` | a control call took effect |
| `TrackEnded` | with reason `FINISHED`, `STOPPED`, `REPLACED`, `FAILED` or `DISCONNECTED` |
| `TrackFailed` | a decode or network error, with a message |
| `TrackStuck` | the position hasn't moved for 10 s while playing |
| `PlayerUpdate` | every 5 s: position, status, volume, connected |
| `VoiceConnected` / `VoiceReconnected` / `VoiceDisconnected` | voice session changes, with SSRC, server, phase and close code |
| `EngineStats` | every 30 s on `guild_id = 0`: players, playing players, uptime |

## Data structures

| Where | Structure | Why |
| --- | --- | --- |
| Guild queue (Elixir) | A zipper: a history list (newest first, capped at 100), the current track, an Erlang `:queue` of what's next, and a size counter | Append, play-next, advance and back are amortised O(1). Remove, move and shuffle are O(n), fine under the 5,000-track cap. |
| Player lookup (Elixir) | `Registry`, backed by ETS | O(1) guild-to-process lookup with no single bottleneck process |
| Player supervision (Elixir) | `PartitionSupervisor` over `DynamicSupervisor` | One supervisor per scheduler, so spawns don't queue behind one process |
| Players (Rust) | `DashMap<u64, Player>` | Calls for different guilds never wait on the same lock |
| Event fan-out (Rust) | `tokio::sync::broadcast` ring, 4,096 slots | A slow subscriber skips events instead of stalling audio |
| Per-track state (Rust) | atomics in `TrackMeta` | Event handlers update flags without locks |
| Audio buffers (Rust) | songbird's lock-free ring buffer and pre-allocated mix buffers | No allocation inside the 20 ms tick |
| Search cache (Go) | expirable LRU, 2,048 entries, 10 min | Repeat searches skip YouTube |
| Stream URL cache (Go) | expirable LRU, 4,096 entries, expiring 5 min before the URL does | About 70 ms on a hit against about 7.5 s cold |
| Duplicate work (Go) | `singleflight.Group` | Ten users queueing the same song run yt-dlp once. The shared call has its own 30 s timeout, so one user cancelling doesn't cancel the others. |

When a track starts, the gateway warms the resolver cache for the next one, so the next
track skips the cold lookup.

## Sources

Each source is a Go package under `apps/resolver/internal/source/` that satisfies the
`source.Source` interface, the way Lavalink has source managers.

| Method | Job |
| --- | --- |
| `Name` | the name used in `BOLT_SOURCES` |
| `SearchPrefixes` | the search prefixes it answers, such as `ytsearch` |
| `Matches` | whether it handles a link |
| `Search` / `Load` | turn search terms or a link into tracks or a playlist |
| `Stream` | a playable URL with headers, and an optional expiry |

- `BOLT_SOURCES` sets the order (default `youtube,ytdlp`). A link goes to every source
  that matches it, and a search to every source with that prefix, in that order. The
  first success wins. A failure logs `source failed` and passes the request on, so
  `ytdlp` picks up whatever the native source misses.
- `scsearch: lofi` uses the `scsearch` prefix. Plain text uses `BOLT_DEFAULT_SEARCH`
  (default `ytsearch`). The prefix names match Lavalink's.
- Caching, deduplication and the gRPC API live in `resolver.Service`. A new source is
  one package and one line in `catalog()` in `cmd/resolver/main.go`, with no gateway or
  engine changes.
- Sources are compiled in. Lavalink loads plugin JARs at runtime, but Go's `plugin`
  package breaks across builds. If runtime plugins ever matter, the path is an
  out-of-process source that talks gRPC.

### youtube (native Go)

- Talks to YouTube's InnerTube API (`youtubei/v1/search` and `youtubei/v1/player`) as
  the WEB client, over one pooled HTTP/2 connection.
- Handles `ytsearch` and single-video links: `watch`, `youtu.be`, `shorts`, `live` and
  `embed`, plus the `m.` and `music.` hosts.
- Reads metadata only. `player` returns `videoDetails` even when it marks the video
  unplayable for this client, so this source needs no JavaScript and no PO tokens.
  Streams, playlists, mixes and other sites go to `ytdlp`.
- Measured in December 2026: 0.57 s per search against 1.5 s through yt-dlp, and
  0.19 s per video link against 4.3 s.
- `clientVersion` in `innertube.go` is pinned. If YouTube rejects it, requests fall back
  to `ytdlp` and log `source failed` until someone bumps the constant.

### ytdlp

- Offers `ytsearch` and `scsearch` and accepts any link yt-dlp opens: YouTube,
  SoundCloud, Bandcamp, Twitch, Vimeo and direct files.
- yt-dlp 2026.12.12 and Deno 2.9.9 are pinned by mise. YouTube sends JavaScript
  challenges now, and yt-dlp solves them with Deno.
- Every run is supervised:
  - It gets its own process group, so a timeout, cancel or crash kills the Deno child
    too. Before this, the Deno child outlived a killed yt-dlp.
  - A crash, HTTP 5xx, timeout or connection reset gets one retry after 750 ms.
    Permanent errors such as `Video unavailable` get none.
  - At most 8 run at once.
  - It logs `ytdlp process finished` or `ytdlp process failed` with op, attempt, pid,
    address, duration and the last stderr line.
  - Startup checks `yt-dlp --version` and exits if that fails. Shutdown kills running
    process groups first.
- A stream URL only works from its `available_at` time, about 4 s after extraction, and
  the resolver waits for it. A cold stream lookup takes about 7.5 s in total, which the
  next-track prefetch hides.
- If YouTube starts answering with 403s or SABR-only formats, add the
  `bgutil-ytdlp-pot-provider` plugin for PO tokens. Datacenter IPs get flagged sooner
  than home connections.
- YouTube's terms restrict playback outside its own player. Respect each platform's
  terms.

## IP rotation

This is the resolver's version of Lavalink's route planner. It spreads requests across
an IPv4 or IPv6 block, usually a tunnel broker /48, and stops using an address once
YouTube rate-limits it. It stays off until `BOLT_IP_BLOCKS` is set. The settings and a
tunnel broker walkthrough are in
[setup.md](setup.md#ip-rotation-with-a-tunnel-broker).

| Strategy | Picks | On a ban | Needs |
| --- | --- | --- | --- |
| `rotate-on-ban` (default) | one address until it's banned, starting at `::1` | the next address, or the next /64 for IPv6 pools of two or more /64s | any block |
| `load-balance` | a random address each request | skips that address from then on | a big block |
| `nano-switch` | a new address each request, from the clock's nanoseconds | skips that address from then on | IPv6, /64 or larger |
| `rotating-nano-switch` | like `nano-switch`, inside the current /64 | moves to the next /64 | IPv6, two or more /64s |

- One planner serves both sources, so a ban seen by yt-dlp takes the address away from
  the native source too.
- A ban is an HTTP 429 from InnerTube, or yt-dlp stderr with `HTTP Error 429` or
  "not a bot". The request moves to a fresh address instead of retrying the banned one.
- YouTube signs the requester's IP into each stream URL (the `ip` parameter). The
  resolver returns the address it used in `Stream.source_address`, and the engine
  downloads from that same address.
- When every address is banned, requests fail with gRPC `RESOURCE_EXHAUSTED`.
- `GetRoutePlanner` and `FreeAddresses` mirror Lavalink's `/v4/routeplanner` endpoints.

## Considered and not adopted (December 2026)

| Idea | Why not |
| --- | --- |
| FlatBuffers instead of protobuf | Messages are small control calls and events of a few hundred bytes, and audio never crosses gRPC. FlatBuffers encodes small messages larger than protobuf, Elixir has no mature library (`eflatbuffers` was last released in 2023 and `flatbuf` is alpha), and we'd lose the `buf` checks. |
| QUIC or HTTP/3 between services | Each service keeps one HTTP/2 connection over loopback, where QUIC's gains don't apply. tonic only has the experimental `tonic-h3`, and grpc-go and the Elixir client have no HTTP/3. |
| HTTP/2 or HTTP/3 for stream reads | googlevideo media hosts negotiate no ALPN over TCP, so HTTP/2 changes nothing for YouTube. reqwest's HTTP/3 still needs `--cfg reqwest_unstable`. |
| aria2 for downloads | It fetches ranges out of order, and streaming needs bytes in order from the first second. Extra connections to googlevideo also raise 403 rates. It might fit a future offline disk cache. |

## Pinned versions

| Tool / crate / package | Version |
| --- | --- |
| mise | 2026.7.0+ (2026.12.11 available) |
| Erlang/OTP · Elixir | 29.2 · 1.20.5-otp-29 |
| Rust · Go | 1.100.1 · 1.27.5 |
| protoc · buf | 37.0 · 1.76.0 |
| songbird · davey (via songbird) · symphonia | 0.6.1 · 0.1.x · 0.5.5 |
| tonic · prost · tokio | 0.14.11 · 0.14.6 · 1.54.2 |
| grpc-go · protobuf-go | 1.86.0 · 1.36.12 |
| nostrum · grpc (Elixir) · protobuf (Elixir) | 0.10.4 · 1.1.0 · 0.17.1 |
| yt-dlp · deno | 2026.12.12 · 2.9.9 |

## Open items

- `EngineStats.playing_players` stays at 0 while tracks play. The engine has temporary
  tracing in its track handlers to find out why.
- Live streams come back from yt-dlp as HLS, and the engine reads every stream as a
  progressive download. Live playback needs a protocol field in `Stream` and songbird's
  `HlsRequest` in the engine.
- Mix links: a `list=RD…` mix took 23 s through yt-dlp and returned 611 tracks. Cap the
  playlist length.
- Loudness normalisation (EBU R128 with `ebur128` 0.1.11) and filters: EQ, compression,
  crossfade, gapless pre-roll.
- Spotify, Apple Music and Deezer sources. They expose metadata only, so each would
  match its tracks to a YouTube or SoundCloud stream by ISRC, or by title and duration.
- Several engine nodes, with each guild placed on the least-loaded one using
  `EngineStats`.
- Persistent queues (SQLite or Postgres), so a gateway restart restores them.
