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
  <a href="https://bolt.n10nce.dev/docs/getting-started"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/key-start-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/key-start-light.webp"><img src="assets/readme/key-start-dark.webp" alt="Get started" height="44"></picture></a>
  <a href="https://bolt.n10nce.dev/docs/docker"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/key-docker-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/key-docker-light.webp"><img src="assets/readme/key-docker-dark.webp" alt="Docker" height="44"></picture></a>
  <a href="https://bolt.n10nce.dev/docs/commands"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/key-commands-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/key-commands-light.webp"><img src="assets/readme/key-commands-dark.webp" alt="Commands" height="44"></picture></a>
  <a href="https://bolt.n10nce.dev/docs/architecture"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/key-how-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/key-how-light.webp"><img src="assets/readme/key-how-dark.webp" alt="How it works" height="44"></picture></a>
  <a href="https://bolt.n10nce.dev"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/key-website-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/key-website-light.webp"><img src="assets/readme/key-website-dark.webp" alt="Website" height="44"></picture></a>
</p>

## Start it

```bash
git clone https://github.com/anishshobithps/bolt && cd bolt
cp .env.example .env
docker compose up --build -d
```

Paste your Discord bot token into `.env` before the last line. The
[Docker guide](https://bolt.n10nce.dev/docs/docker) covers the rest, and you can also
[run it without Docker](https://bolt.n10nce.dev/docs/getting-started) to work on Bolt itself.

## What's inside

<p align="center">
  <a href="apps/gateway"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-gateway-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-gateway-light.webp"><img src="assets/readme/card-gateway-dark.webp" alt="Gateway: listens to Discord and keeps every queue" width="49%"></picture></a>
  <a href="apps/engine"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-engine-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-engine-light.webp"><img src="assets/readme/card-engine-dark.webp" alt="Engine: plays the music in your voice channel" width="49%"></picture></a>
  <a href="apps/resolver"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-resolver-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-resolver-light.webp"><img src="assets/readme/card-resolver-dark.webp" alt="Resolver: finds the song you asked for" width="49%"></picture></a>
  <a href="apps/cli"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-cli-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-cli-light.webp"><img src="assets/readme/card-cli-dark.webp" alt="CLI: shows you how everything is running" width="49%"></picture></a>
  <a href="apps/web"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-website-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-website-light.webp"><img src="assets/readme/card-website-dark.webp" alt="Website: the landing page and the guides" width="49%"></picture></a>
  <a href="https://bolt.n10nce.dev/docs"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/card-docs-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/card-docs-light.webp"><img src="assets/readme/card-docs-dark.webp" alt="Docs: set it up, use it and see how it works" width="49%"></picture></a>
</p>

<p align="center">
  <a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/readme/footer-dark.webp"><source media="(prefers-color-scheme: light)" srcset="assets/readme/footer-light.webp"><img src="assets/readme/footer-dark.webp" alt="Copyright 2026 Anish Shobith P S (n10nce), Apache License 2.0" width="100%"></picture></a>
</p>
