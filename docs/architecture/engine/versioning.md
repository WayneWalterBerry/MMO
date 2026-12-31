# Engine and Game Versioning

**Principle: the build is the version.** There is no version file or hand-maintained number. A build captures its own timestamp and stamps it into what it ships, so there is nothing to bump and nothing to forget.

## Why a Timestamp

- **No maintenance:** building is the only step.
- **Naturally ordered:** the compact form (`yyyyMMddHHmmss`) sorts and compares as a number.
- **One code base:** terminal and browser run the same engine, so the build identifies both.

## Where It Applies

Versioning is a property of the web build. `web/build-engine.ps1` writes `_G.ENGINE_BUILD_TIMESTAMP` into the bundled engine and stamps the bootstrapper with the timestamp and git commit hash, which also serve as cache-busting keys. See [web versioning](../web/versioning.md).

Running from source (`lua src/main.lua`) involves no build and therefore has no version stamp. The in-game bug report includes a build line taken from `src/.build-timestamp` if that file exists, and `dev` otherwise.
