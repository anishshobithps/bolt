# Bolt

A Discord music bot built from scratch across three services:

- `apps/gateway`: Elixir. Discord gateway, slash commands, a queue per guild.
- `apps/engine`: Rust. Voice with DAVE end-to-end encryption, decoding, Opus.
- `apps/resolver`: Go. Search, metadata and playable stream URLs.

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
| `mise run build` | build all three services |
| `mise run check` | format checks, linters and tests for everything |
| `mise run dev` | run engine, resolver and gateway together |
| `mise run ipv6:tunnel up\|down\|check` | manage the IPv6 tunnel for IP rotation (Linux, root) |

## Commands

`/play query [next]`, `/skip`, `/back`, `/pause`, `/resume`, `/stop`, `/leave`,
`/nowplaying`, `/queue`, `/shuffle`, `/volume percent`, `/seek seconds`,
`/loop off|track|queue`, `/remove position`, `/move from to`.

The bot needs the `bot` and `applications.commands` scopes, plus Connect and
Speak permissions in voice channels.
