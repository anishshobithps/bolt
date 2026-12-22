<p align="center">
  <a href="https://bolt.n10nce.dev">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/banners/bolt-dark.webp">
      <source media="(prefers-color-scheme: light)" srcset="assets/banners/bolt-light.webp">
      <img src="assets/banners/bolt-dark.webp" alt="Bolt, the Discord music bot you run yourself" width="100%">
    </picture>
  </a>
</p>

<p align="center">
  <a href="https://bolt.n10nce.dev"><b>Website</b></a> &nbsp;
  <a href="https://bolt.n10nce.dev/docs/getting-started"><b>Get started</b></a> &nbsp;
  <a href="https://bolt.n10nce.dev/docs/docker"><b>Docker</b></a> &nbsp;
  <a href="https://bolt.n10nce.dev/docs/commands"><b>Commands</b></a> &nbsp;
  <a href="https://bolt.n10nce.dev/docs/architecture"><b>How it works</b></a>
</p>

Clone the repo, copy the settings file and put your Discord bot token in it:

```bash
cp .env.example .env
```

Then start everything:

```bash
docker compose up --build -d
```

To work on Bolt itself, [set it up without Docker](https://bolt.n10nce.dev/docs/getting-started).

| App | Built with | Job |
| --- | --- | --- |
| [Gateway](apps/gateway) | Elixir | Listens to Discord and keeps a queue for every server |
| [Engine](apps/engine) | Rust | Plays the music in your voice channel |
| [Resolver](apps/resolver) | Go | Finds the song and a stream that plays |
| [CLI](apps/cli) | Go | Watches over the running services |
| [Website](apps/web) | Next.js | The landing page and the docs |

<p align="center">
  Copyright 2026 <a href="https://github.com/anishshobithps">Anish Shobith P S (n10nce)</a><br>
  Licensed under the <a href="LICENSE">Apache License 2.0</a>
</p>
