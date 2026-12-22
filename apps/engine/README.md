<p align="center">
  <a href="https://bolt.n10nce.dev/docs/engine">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../../assets/banners/engine-dark.webp">
      <source media="(prefers-color-scheme: light)" srcset="../../assets/banners/engine-light.webp">
      <img src="../../assets/banners/engine-dark.webp" alt="Bolt Engine" width="100%">
    </picture>
  </a>
</p>

The Rust service that handles voice. It plays Opus straight through when it can, and
decodes, filters and encodes it again when someone changes the sound.

```bash
mise run dev:engine
```

```bash
mise run check:engine
```

```bash
mise run bench:engine
```

[How the engine works](https://bolt.n10nce.dev/docs/engine)
