# In-Game Bug Reporting

Typing `report bug` opens a GitHub issue form already filled in with where the player is and what just happened, leaving only the description to write. Reporting takes no server, account integration or token: the game only builds a URL, and the player reviews the issue on GitHub before submitting it.

## Flow

```
"report bug" / "report a bug" / "bug report"
    ↓  parser/preprocess/compound_actions.lua
verb report_bug
    ↓  verbs/meta.lua: gathers level, room, build and transcript; builds the URL
context.open_url present?
    ├─ yes (web):      open the form in a new browser tab
    └─ no (terminal):  print the URL for the player to copy
```

## Transcript

The game loop (`src/engine/loop/init.lua`) captures what each command prints and stores it with the input the player typed:

```lua
context.transcript[n] = { input = "look", output = "..." }
```

The last 100 exchanges are kept. Recording both sides gives a developer the sequence needed to reproduce a problem.

## Issue Format

The URL is `https://github.com/WayneWalterBerry/MMO/issues/new` with two URL-encoded parameters.

**`title`:** `[Bug Report] {room name} - {YYYY-MM-DD HH:MM}`

**`body`:**

````markdown
## Bug Report

**Level:** Level {number}: {name}
**Room:** {room name}
**Build:** {build timestamp}

### What happened?
_[Please describe the bug here]_

### Session Transcript (last {n} exchanges)

```
> {input}
{output}
```
````

- **Level** and **Room** come from the current room, or `Unknown`.
- **Build** is read from `src/.build-timestamp`, or `dev` when that file cannot be read.

## Length Limits

- GitHub caps an issue body at 65,535 characters. A longer transcript loses its oldest text first and is marked `...(truncated)`.
- A very long URL does not survive the trip to GitHub, so the web build cuts the transcript to the **last three exchanges**. It rebuilds them from its own output buffer, which holds complete multi-line responses.

## Delivery

| Platform | Mechanism |
|----------|-----------|
| Web | `web/game-adapter.lua` provides `context.open_url`, which calls `window._openUrl()` in `web/bootstrapper.js`, which calls `window.open()` |
| Terminal | The URL is printed to stdout |

The engine only tests whether `context.open_url` exists, so it needs no platform detection.

## Privacy and Security

- No tokens or keys are shipped in the client.
- The issue is public. It contains game text and what the player typed, and the player can edit it before submitting.
- GitHub handles authentication and abuse filtering.
