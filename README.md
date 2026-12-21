# Bolt

A Discord music bot built from scratch across three services, plus an operator CLI:

- `apps/gateway`: Elixir. Discord gateway, slash commands, a queue per guild.
- `apps/engine`: Rust. Voice with DAVE end-to-end encryption, filters, Opus.
- `apps/resolver`: Go. Search, metadata and playable stream URLs.
- `apps/cli`: Go. A Bubble Tea dashboard and commands for the running services.

Postgres keeps settings and queues across restarts, and Redis shares the resolver's
cache between replicas. Both are optional.

They talk gRPC using the contracts in `proto/bolt/v1`. The design, research and
version choices are in [docs/architecture.md](docs/architecture.md).

## Setup

The full guide, with every setting and the IPv6 tunnel broker walkthrough, is in
[docs/setup.md](docs/setup.md). The short version:

```bash
mise install
```

```bash
mise run setup
```

```bash
cp .env.example .env
```

Put your bot token in `.env`. Set `BOLT_DEV_GUILD_ID` while developing, so
slash commands register in one server immediately instead of globally.

## Run

```bash
mise run dev
```

## Tasks

| Task | What it does |
| --- | --- |
| `mise run proto` | lint the protos and generate Go and Elixir code |
| `mise run build` | build all three services and the CLI |
| `mise run check` | format checks, linters and tests for everything, side by side |
| `mise run check:<service>` | the same for one of `engine`, `resolver`, `cli`, `gateway` or `proto` |
| `mise run bench:engine` | time the audio filters per 20 ms packet |
| `mise run dev` | run engine, resolver and gateway together |
| `mise run cli [status\|search\|routes\|free]` | open the dashboard, or run one CLI command |
| `mise run ipv6:tunnel up\|down\|check` | manage the IPv6 tunnel for IP rotation (Linux, root) |

## Commands

| Group | Commands |
| --- | --- |
| Playback | `/play query [next]`, `/skip`, `/back`, `/pause`, `/resume`, `/stop`, `/leave`, `/nowplaying`, `/seek seconds`, `/loop mode` |
| `/queue` | `show [page]`, `shuffle`, `remove position`, `move from to` |
| `/sound` | `show`, `volume percent`, `filters [eq] [normalize] [compressor]`, `crossfade seconds`, `gapless enabled` |
| `/help` | every command |
| `/owner` | `status`, `routes`, `free [address]`, `refresh`, for the bot's owners only |

While the bot is in a voice channel, only people in that channel can control it. Anyone
can use `/nowplaying`, `/queue show`, `/sound show` and `/help`. `/play` from another
channel moves the bot only when nobody else is in its channel.

The bot needs the `bot` and `applications.commands` scopes, plus Connect and
Speak permissions in voice channels.
