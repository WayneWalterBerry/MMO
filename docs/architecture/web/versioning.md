# Web Versioning and Cache-Busting

Static hosting and browsers cache aggressively, so a player could run a stale engine. The build therefore stamps each build into the files it ships.

**Principle: the build is the version.** There is no version file or number to maintain.

## Stamps

| Value | Form | Where | Stamped by |
|-------|------|-------|------------|
| `BUILD_TIMESTAMP` | `yyyy-MM-dd HH:mm` | `bootstrapper.js`, `game-adapter.lua` | `build-engine.ps1`, `build-meta.ps1` respectively |
| `BUILD_VERSION` | short git commit hash | `bootstrapper.js`, `game-adapter.lua` | same |
| `CACHE_BUST` | `yyyyMMddHHmmss` | `bootstrapper.js` | `build-engine.ps1` |
| `ENGINE_BUILD_TIMESTAMP` | `yyyy-MM-dd HH:mm` | `engine.lua` | `build-engine.ps1` |
| `bootstrapper.js?v=` | compact timestamp | `index.html` | `build-engine.ps1` |

The scripts rewrite the files in `web/` in place, so a build leaves those tracked files modified.

The bootstrapper prints the timestamp and commit when it starts, which lets a player or a bug report identify the build.

## Cache-Busting

A query string is part of the browser's cache key, so a new value forces a fresh download:

- `index.html` requests `bootstrapper.js?v=…`.
- The bootstrapper requests `engine.lua.gz`, `game-adapter.lua` and `embedding-vectors.json.gz` with `?v=CACHE_BUST`.
- Embedding vectors cached in IndexedDB are keyed by `CACHE_BUST`.

`index.html` also carries `no-cache` meta tags so the new stamps are picked up.

Content files under `meta/` have no query string. They rely on the host's `ETag` and `Last-Modified` headers, which the [JIT loader](jit-loader.md) sends back as conditional requests.

The CLI has no version stamp.
