<p align="center">
  <a href="https://bolt.n10nce.dev/docs/gateway">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../../assets/banners/gateway-dark.webp">
      <source media="(prefers-color-scheme: light)" srcset="../../assets/banners/gateway-light.webp">
      <img src="../../assets/banners/gateway-dark.webp" alt="Bolt Gateway" width="100%">
    </picture>
  </a>
</p>

The Elixir service that talks to Discord. It answers slash commands, runs one supervised
player for every server, and drives the engine and the resolver over gRPC.

```bash
mise run dev:gateway
```

```bash
mise run check:gateway
```

[How the gateway works](https://bolt.n10nce.dev/docs/gateway)
