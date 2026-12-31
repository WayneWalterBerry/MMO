# UI Architecture Overview

The UI layer takes a line of player text to a verb handler and presents the result, in a terminal or in a browser.

## Principles

The layer follows the [Core Principles](../meta/core-principles.md), in particular Principle 6 (state determines what is perceived) and Principle 8 (the engine executes metadata, so display code has no object-specific logic).

1. **Natural language first.** Players type plain English.
2. **Zero-token path.** The parser never calls a language model at runtime.
3. **Graceful degradation.** Unknown verbs fall back to phrase matching; inexact object names fall back to fuzzy resolution.
4. **Sensory-aware.** Output adapts to light, blocked vision and worn items.
5. **Explain the constraint.** A refusal says what stands in the way.
6. **Diagnostics on demand.** `--debug` shows what the parser matched.

## Layers

```
┌──────────────────────────────────────────────────────┐
│ Input: read a line, handle scrolling, split commands │
└──────────────────────────────────────────────────────┘
                          ↓
┌──────────────────────────────────────────────────────┐
│ Parser: verb and noun, context, planning, fallbacks  │
└──────────────────────────────────────────────────────┘
                          ↓
┌──────────────────────────────────────────────────────┐
│ Output: verb handler text, word wrap, status bar     │
└──────────────────────────────────────────────────────┘
```

| Code | Role |
|------|------|
| `src/main.lua` | Terminal entry point and wiring |
| `web/game-adapter.lua` | Browser entry point and wiring |
| `src/engine/loop/init.lua` | Read, parse, dispatch, tick |
| `src/engine/parser/` | Command interpretation |
| `src/engine/verbs/` | Verb handlers |
| `src/engine/display.lua` | Word wrapping and the `print` override |
| `src/engine/ui/init.lua` | Split-screen terminal UI |
| `src/engine/ui/status.lua` | Status bar content |
| `src/engine/ui/presentation.lua` | Game time, light level, carried items |

## Game loop

Each pass of the loop:

1. Refreshes the status bar.
2. Reads a line, handling scroll commands and `options` number picks.
3. Strips a trailing `?` and splits the line into commands (`take key and open door` is two).
4. For each command: preprocesses it, fills pronouns or a missing noun from context, runs any prerequisite steps, and calls the verb handler or the phrase-matching fallback.
5. Ticks state machines, timers and other per-turn systems.
6. Ends the game when `context.game_over` is set.

The six parser tiers, from politeness stripping to fuzzy nouns, are described in the [parser documents](../engine/parser/README.md).

## Terminal UI

`src/engine/ui/init.lua` draws a split screen with ANSI escape codes, in pure Lua:

```
status bar      (reverse video)
output          (scrolling region, 500 lines of scrollback)
--------------
> input
```

`/up` or `/pgup`, `/down` or `/pgdn`, and `/bottom` scroll. `ui.prompt` asks follow-up questions.

The UI starts unless `--no-ui` or `--headless` is given, or the window is smaller than 20 columns by 8 rows. Without it, input and output use standard I/O. `--headless` also prints no prompts and ends each response with `---END---` for automated play.

## Game context

The context table passed to the loop and verb handlers includes:

```lua
context = {
    registry        = registry,       -- live objects
    current_room    = room,
    player          = player,         -- hands, worn, skills, visited rooms
    verbs           = verb_handlers,  -- dispatch table
    parser          = parser,         -- phrase matcher
    game_start_time = os.time(),
    update_status   = updater,        -- status bar callback
    ui              = ui_or_nil,
}
```

## Related

- [Text presentation](text-presentation.md)
- [Web presentation](web-presentation.md)
- [Bug reporting](../bug-reporting.md)
- [Player sensory rules](../player/player-sensory.md)
- [Verb system](../../design/verb-system.md)
