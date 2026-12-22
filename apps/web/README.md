<p align="center">
  <a href="https://bolt.n10nce.dev/docs">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../../assets/banners/web-dark.webp">
      <source media="(prefers-color-scheme: light)" srcset="../../assets/banners/web-light.webp">
      <img src="../../assets/banners/web-dark.webp" alt="Bolt Website" width="100%">
    </picture>
  </a>
</p>

The landing page and the docs, built with Next.js and `fumadocs-core`. The docs are the MDX
files in `content/docs`, `pnpm brand` redraws the logo
files and cursors, and `pnpm readme` redraws the artwork in the main README.

```bash
mise run web
```

```bash
mise run check:web
```

```bash
mise run build:web
```

[Read the docs](https://bolt.n10nce.dev/docs)
