<p align="center">
  <a href="https://bolt.n10nce.dev/docs/resolver">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../../assets/banners/resolver-dark.webp">
      <source media="(prefers-color-scheme: light)" srcset="../../assets/banners/resolver-light.webp">
      <img src="../../assets/banners/resolver-dark.webp" alt="Bolt Resolver" width="100%">
    </picture>
  </a>
</p>

The Go service that turns a search or a link into a stream that plays. It caches what it
finds and can spread requests across a block of IP addresses.

```bash
mise run dev:resolver
```

```bash
mise run check:resolver
```

[How the resolver works](https://bolt.n10nce.dev/docs/resolver)
