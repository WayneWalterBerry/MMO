# Bootstrapper — Layer 1 JavaScript Loader

The bootstrapper (`web/bootstrapper.js`) is the JavaScript that starts the web game and hosts the browser side of the terminal. It contains no game rules; those stay in Lua. It is Layer 1 of the [three-layer delivery system](jit-loader.md).

## Page Load Order

`web/index.html` provides the terminal DOM (status bar, output area, input line, copy button) and loads, in order:

1. A tiny inline script that defines `window.logStatus` and prints `Loading Bootstrapper...`, so the player sees text before any download.
2. Fengari (`fengari-web`) from a CDN.
3. `audio-driver.js`, the Web Audio bridge used by the Lua sound manager.
4. `bootstrapper.js`.

## Boot Sequence

1. Print the build timestamp and commit hash (see [versioning](versioning.md)).
2. Fetch `engine.lua.gz`, retrying once after 2 seconds.
3. Decompress it with the browser's `DecompressionStream('gzip')`.
4. Execute the Lua source in Fengari's shared Lua state. This registers every engine module in `package.preload`.
5. Fetch `game-adapter.lua` (also with one retry) and execute it. The adapter takes over: it loads the world and runs the game loop.
6. Start loading the parser's embedding vectors in the background.

Each step prints a gray status line into the game output itself, so there is no separate splash screen. Failures print a red `Failed to load game: ...` line and log the error to the console. Without Fengari the page reports that the game runtime is unavailable.

**Why fetch a pre-compressed bundle?** It gives explicit control over compression instead of depending on the static host, keeps the page to a small script, and lets the player see progress immediately.

## Browser Bridge

After boot the bootstrapper stays resident as the interface between the DOM and Lua:

| Global | Direction | Purpose |
|--------|-----------|---------|
| `_appendOutput`, `_logStatus` | Lua → JS | Write game text and status lines (`**bold**` is rendered) |
| `_updateStatusBar(left, right)` | Lua → JS | Status bar |
| `_cachedFetch(url, etag, lastModified)` | Lua → JS | Synchronous XHR with conditional headers, used by the JIT loader |
| `_openUrl(url)` | Lua → JS | Open the `report bug` issue page |
| `_gameProcessCommand(text)` | JS → Lua | Defined by the adapter; resumes the game coroutine with the player's input |
| `_debugMode`, `_startRoom`, `_selectedWorld` | JS → Lua | From the `?debug`, `?room=` and `?world=` URL parameters |

The bootstrapper also owns purely presentational behavior:

- **Command history** on the up and down arrows.
- **Search pacing:** output of `search`, `find` and `look for` commands is revealed one line at a time.
- **Copy button:** copies the visible output.
- **Bug report transcript:** it keeps its own buffer of command and response pairs and, when opening the issue page, keeps only the last three in the URL so the link stays within length limits.

## Embedding Vectors

The vectors are optional and large, so they load after the game is already playable. The bootstrapper checks IndexedDB first (keyed by build), otherwise fetches `embedding-vectors.json.gz`, decompresses it, stores it and exposes it as `window._slmVectors`. A failure is reported only in debug mode and the console.
