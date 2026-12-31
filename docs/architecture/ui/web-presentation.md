# Web Presentation

The browser client runs the same Lua engine (through Fengari) and presents its text in a terminal-style page. Loading and build are covered in the [web architecture documents](../web/).

## Code

| File | Role |
|------|------|
| `web/index.html` | Page layout and styles |
| `web/bootstrapper.js` | Output rendering, input, history, bug report links |
| `web/game-adapter.lua` | Connects the engine to the page |

The adapter routes `print` to the page, keeping the engine's [word wrapping](text-presentation.md), and supplies input by resuming a coroutine that waits in `io.read`. The split-screen terminal UI is replaced by HTML: after each command the adapter calls `context.update_status`, which fills the page's status bar.

## Layout

A fixed status bar with left and right halves, the output area and an input line, in a monospace column 84 characters wide on a dark background. A button copies the whole output to the clipboard.

Loading progress appears as dimmed lines in the output area; `?debug` shows more.

## Room titles

The room title is the first thing a player sees, answering "where am I?" before "what is here?". The engine marks it `**The Bedroom**` and the page renders it bold.

## Short descriptions on revisit

As in classic interactive fiction, the first visit shows the full room and later visits show its short description, so backtracking stays quick. `look` always gives the full view. This is engine behaviour, shared with the terminal; see [text presentation](text-presentation.md).

## Command input

Input must be easy to scan in the transcript, so it differs from output by both colour and symbol, which does not rely on colour vision.

| Element | Style |
|---------|-------|
| Prompt `>` | Gray, bold |
| Echoed command | Cyan (`#00e0e0`) |
| Game output | Light gray (`#c8c8d0`) |
| Errors | Red (`#cc4444`) |

The up and down arrows recall earlier commands.

## Output rendering

Output is HTML-escaped and added to the page in batches with `requestAnimationFrame`. The lines of a `search` or `find` appear one at a time, about a second apart, so searching feels like it takes time. Entering another command shows the rest at once.

## Bug reports

`report bug` opens a prefilled GitHub issue carrying the room, level, build and recent transcript, leaving the player only to describe what happened. In the browser it opens in a new tab, with the transcript cut to the last three exchanges to keep the URL short. See [bug reporting](../bug-reporting.md).
