# Bolt gateway

The Elixir service that talks to Discord: slash commands, one supervised player process
per guild, queues and settings. It drives the engine and the resolver over gRPC.

```bash
mise run dev:gateway
```

```bash
mise run check:gateway
```

The design is in [docs/architecture.md](../../docs/architecture.md#gateway) and the settings
are in [docs/setup.md](../../docs/setup.md).
