# Setup

This guide takes you from a fresh clone to a bot playing music in your server. The second
half sets up IP rotation through a free Hurricane Electric tunnel. For how the services
fit together, read [architecture.md](architecture.md).

## What you need

- **mise 2026.7.0 or newer.** It installs every other tool at a pinned version: Erlang,
  Elixir, Rust, Go, protoc, buf, yt-dlp and Deno.
- **A Discord application with a bot user.** Invite it with the `bot` and
  `applications.commands` scopes, and give it Connect and Speak in your voice channels.
- **For IP rotation only:** a Linux server with a public IPv4 address. macOS is fine for
  development, but it has no way to bind a whole address block.

## Install

```bash
mise install
```

```bash
mise run setup
```

`mise run setup` puts Hex, Rebar and the Elixir protobuf plugin under `.mise/` inside
the repo, so your global Elixir setup stays untouched.

## Configure

```bash
cp .env.example .env
```

mise loads `.env` for every task. Set `BOLT_DISCORD_TOKEN` to your bot token. While
developing, set `BOLT_DEV_GUILD_ID` to your test server's ID, so slash commands register
in that one server right away instead of globally.

| Variable | Default | Used by | What it does |
| --- | --- | --- | --- |
| `BOLT_DISCORD_TOKEN` | required | gateway | The bot token |
| `BOLT_DEV_GUILD_ID` | empty | gateway | Registers slash commands in this server only |
| `RUST_LOG` | `info` | engine | Log filter. `.env.example` sets `info,bolt_engine=debug` |
| `BOLT_ENGINE_ADDR` | `127.0.0.1:50051` | engine, gateway | Engine gRPC address, set in `mise.toml` |
| `BOLT_RESOLVER_ADDR` | `127.0.0.1:50052` | resolver, gateway | Resolver gRPC address, set in `mise.toml` |
| `BOLT_SOURCES` | `youtube,ytdlp` | resolver | Enabled sources, in priority order |
| `BOLT_DEFAULT_SEARCH` | `ytsearch` | resolver | The prefix used for plain-text searches |
| `BOLT_YTDLP_BIN` | `yt-dlp` | resolver | Path to the yt-dlp binary |
| `BOLT_DATABASE_URL` | off | gateway | Postgres for guild settings and saved queues. The gateway boots without it reachable and runs the migrations once it answers |
| `BOLT_REDIS_URL` | off | resolver | Redis shared by every resolver replica as a second cache layer, so replicas and restarts reuse lookups. Without it each replica keeps only its own in-memory cache |
| `BOLT_IP_*`, `BOLT_TUNNEL_*` | off | resolver, tunnel script | IP rotation, covered [below](#ip-rotation-with-a-tunnel-broker) |

## Run

```bash
mise run dev
```

This starts the engine, resolver and gateway together. It regenerates the protobuf code
first whenever the protos change. These lines mean everything is up:

- `bolt engine listening addr=127.0.0.1:50051`
- `bolt resolver listening` with `"sources":["youtube","ytdlp"]`
- `ytdlp ready` with the yt-dlp version
- `READY` from the gateway

The gateway usually starts before the engine, so the first second or two often shows
`engine event stream closed: {:subscribe_failed, ... no healthy connection ...}`. It
retries every 2 seconds and connects as soon as the engine listens. Ignore it.

Then join a voice channel and run `/play never gonna give you up`. Searches go to
YouTube by default. `/play scsearch: lofi` searches SoundCloud instead. `/help` lists
every command.

## Owner tools

Bolt reads its owners from Discord on every READY: the user who owns the application, or
for a team-owned application the team owner and its admins. There is nothing to set.
They can run `/owner status`, `/owner routes`, `/owner free [address]` and
`/owner refresh`, which registers the slash commands again. `/owner` is hidden from
members without Administrator and refused for anyone who isn't an owner.

## CLI

```bash
mise run cli
```

This opens a live dashboard of the engine nodes and the resolver. Press `/` to search,
`f` to free banned addresses, `r` to refresh and `q` to quit. The same binary runs one-off
commands:

```bash
mise run cli status
```

```bash
mise run cli search daft punk
```

`routes` shows IP rotation and `free [ADDR...]` frees banned addresses, all of them when
none are given. It reads `BOLT_ENGINE_NODES`, `BOLT_ENGINE_DNS`, `BOLT_ENGINE_ADDR` and
`BOLT_RESOLVER_ADDR`, or `-engines` and `-resolver`. Names expand to every address they
resolve to, so a Kubernetes headless Service shows each engine pod.

## Before you commit

```bash
mise run check
```

This runs side by side: `buf lint`; `cargo fmt`, clippy and the engine tests; gofmt,
`go vet` and the tests for the resolver and the CLI; `mix format` and the gateway tests.
`mise run check:engine` runs one service, and so do `check:resolver`, `check:cli`,
`check:gateway` and `check:proto`.

## IP rotation with a tunnel broker

YouTube rate-limits busy addresses. yt-dlp reports it as `HTTP Error 429` or "Sign in
to confirm you're not a bot". A free Hurricane Electric tunnel gives you a routed IPv6
/48, which is 65,536 /64 networks, and the resolver rotates through it. A bot in a few
servers on a home connection rarely needs this. A busy bot on a datacenter IP needs it
sooner.

All of this runs on the Linux server that hosts bolt. The engine has to run on the same
machine, because it downloads each stream from the address that resolved it.

### 1. Check the server

- Hurricane Electric has to reach your public IPv4 with ping before it creates a tunnel.
  Allow ICMP echo requests.
- The tunnel uses IP protocol 41. Your firewall, cloud security group and router all
  have to pass it. Some providers and home routers block it.
- Behind a home router, the router has to answer that ping and forward protocol 41 to
  the machine, usually through a DMZ host setting. Carrier-grade NAT rules a tunnel out
  completely: if the router's WAN address is in `100.64.0.0/10`, or differs from what
  `curl -4 https://ifconfig.co` prints, the ISP shares your IPv4 with other customers.
- If your hosting provider already routes an IPv6 /64 or larger to the server, skip the
  tunnel and put that block in `BOLT_IP_BLOCKS`. Provider blocks hold up better, because
  some services treat tunnel broker ranges like VPN ranges.

### 2. Create the tunnel

1. Sign up at [tunnelbroker.net](https://tunnelbroker.net). It's free.
2. Choose **Create Regular Tunnel**. Enter the server's public IPv4 as the IPv4
   endpoint, and pick the tunnel server with the lowest ping from your server.
   Hurricane Electric rejects private addresses such as `192.168.x.x` or `10.x.x.x`.
   On the server, `curl -4 https://ifconfig.co` prints the address to use.
3. On the tunnel's **Tunnel Details** page, click **Assign /48**.

Hurricane Electric has no API for creating tunnels, so this part is manual. It takes a
few minutes, and you only do it once.

### 3. Fill in `.env`

Every value except the strategy comes from the **Tunnel Details** page.

| Variable | What to put | Where it comes from |
| --- | --- | --- |
| `BOLT_TUNNEL_SERVER` | Hurricane Electric's tunnel server IPv4 | "Server IPv4 Address" |
| `BOLT_TUNNEL_LOCAL` | Your server's IPv4 | "Client IPv4 Address". Behind NAT, as on most cloud VMs, use the machine's private IPv4 instead |
| `BOLT_TUNNEL_CLIENT` | Your end of the tunnel, with `/64` | "Client IPv6 Address", such as `2001:470:1f0a:1234::2/64` |
| `BOLT_IP_BLOCKS` | The pool to rotate through | "Routed /48", such as `2001:470:abcd::/48`. Not the Client IPv6 /64, which is the tunnel's own link |
| `BOLT_IP_STRATEGY` | `rotating-nano-switch` for a /48, `nano-switch` for a single routed /64 | Your choice |
| `BOLT_IP_EXCLUDED` | Addresses never to use. Leave it empty | |
| `BOLT_IP_BAN_COOLDOWN` | `168h`, a week before a banned address comes back. `0` keeps bans until you free them | |
| `BOLT_IP_RETRY_LIMIT` | `3`, the number of fresh addresses to try after a ban | |
| `BOLT_TUNNEL_NAME` | Leave it unset. The tunnel interface is `he-ipv6` | |

Write the block the way Hurricane Electric shows it, as `prefix::/48`. The check step
builds its test address from that form.

```
BOLT_IP_BLOCKS=2001:470:abcd::/48
BOLT_IP_STRATEGY=rotating-nano-switch
BOLT_IP_EXCLUDED=
BOLT_IP_BAN_COOLDOWN=168h
BOLT_IP_RETRY_LIMIT=3
BOLT_TUNNEL_SERVER=216.66.0.1
BOLT_TUNNEL_LOCAL=203.0.113.10
BOLT_TUNNEL_CLIENT=2001:470:1f0a:1234::2/64
```

Those values are made up. Use your own.

I'd pick `rotating-nano-switch` for a /48. It spreads requests across a whole /64 and
moves to a fresh /64 when one gets banned. The default, `rotate-on-ban`, sends every
request from one address until YouTube blocks it. The [strategy
table](architecture.md#ip-rotation) has all four.

### 4. Bring the tunnel up

```bash
mise run ipv6:tunnel up
```

It asks for your sudo password, then:

1. creates a `sit` tunnel named `he-ipv6` to `BOLT_TUNNEL_SERVER`, with MTU 1480
2. gives it `BOLT_TUNNEL_CLIENT` and sends all IPv6 traffic through it
3. routes every block in `BOLT_IP_BLOCKS` to `lo` as local
4. sets `net.ipv6.ip_nonlocal_bind=1`, so the resolver binds any address in the block
   without assigning each one

Step 2 replaces the server's default IPv6 route. If the server already has IPv6 of its
own, all IPv6 traffic goes through Hurricane Electric afterwards.

### 5. Check it

```bash
mise run ipv6:tunnel check
```

A working tunnel prints something like this:

```
default IPv6 egress: 2001:470:1f0a:1234::2
bound egress from 2001:470:abcd:dead::beef: 2001:470:abcd:dead::beef
youtube from 2001:470:abcd:dead::beef: HTTP 204
```

The second line has to show the same address twice. The third has to say 204.

Restart bolt with `mise run dev`. The resolver now logs `route planner enabled` with
your strategy and block. To see the current address and any bans, run this inside the
repo:

```bash
buf curl --schema proto --protocol grpc --http2-prior-knowledge http://127.0.0.1:50052/bolt.v1.ResolverService/GetRoutePlanner -d '{}'
```

### 6. Keep it across reboots

The tunnel disappears on reboot. A small systemd unit brings it back. This one assumes
the repo lives at `/opt/bolt`, so change the paths to match yours. Save it as
`/etc/systemd/system/bolt-ipv6-tunnel.service`:

```ini
[Unit]
Description=bolt IPv6 tunnel
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
EnvironmentFile=/opt/bolt/.env
ExecStart=/opt/bolt/scripts/ipv6-tunnel.sh up
ExecStop=/opt/bolt/scripts/ipv6-tunnel.sh down

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
```

```bash
sudo systemctl enable --now bolt-ipv6-tunnel
```

If you prefer netplan, [Lavalink's tunnelbroker
guide](https://lavalink.dev/configuration/ipv6/tunnelbroker) has a netplan config. You
still need the `local` route and the sysctl from step 4.

### 7. When the server's IPv4 changes

Hurricane Electric keeps sending tunnel traffic to the old IPv4 until you tell it about
the new one. Change it on the tunnel page, or call their update endpoint with the
Update Key from the tunnel's **Advanced** tab and the tunnel ID from **Tunnel Details**:

```bash
curl -u "your-he-username:your-update-key" "https://ipv4.tunnelbroker.net/nic/update?hostname=your-tunnel-id"
```

Then set the new address in `BOLT_TUNNEL_LOCAL`, and run `mise run ipv6:tunnel down`
followed by `mise run ipv6:tunnel up`.

### Freeing banned addresses

A banned address rests for `BOLT_IP_BAN_COOLDOWN`. When every address is banned,
requests fail with `RESOURCE_EXHAUSTED`, and the resolver logs `every address is banned`.
To free them all at once:

```bash
buf curl --schema proto --protocol grpc --http2-prior-knowledge http://127.0.0.1:50052/bolt.v1.ResolverService/FreeAddresses -d '{"addresses":[]}'
```

To free one, put it in the list: `-d '{"addresses":["2001:470:abcd:1::1"]}'`.

### Troubleshooting

| What you see | Likely cause | Fix |
| --- | --- | --- |
| `default IPv6 egress: unreachable` | Protocol 41 is blocked, `BOLT_TUNNEL_LOCAL` is wrong, or Hurricane Electric has an old IPv4 for the tunnel | Allow protocol 41, use the private IPv4 behind NAT, or update the endpoint as in step 7 |
| `bound egress from …: failed` | The block isn't routed to `lo`, or non-local binding is off | `ip -6 route show table local` should list the block, and `sysctl net.ipv6.ip_nonlocal_bind` should print `1` |
| YouTube answers 403 or 429 from the bound address | The range is flagged | Try `rotating-nano-switch`, or move to a block your provider routes |
| `add tunnel "he-ipv6" failed: File exists` | The tunnel is already up | Run `mise run ipv6:tunnel down` first |
| The resolver exits with `nano-switch needs IPv6 blocks of /64 or larger` | A nano strategy with IPv4 or a block smaller than /64 | Use `rotate-on-ban` or `load-balance`, or a /64 or larger |
| The resolver exits with `mixes IPv4 and IPv6` | `BOLT_IP_BLOCKS` has both families | Keep one family |
