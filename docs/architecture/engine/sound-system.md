# Sound System

Sound enriches the text; it never replaces it. Every audible event is also described in words, so the game is complete in silence.

Objects declare their sounds, the engine decides when to play them, and a platform *driver* decides how.

```
object metadata → engine events → sound manager → driver → speakers
```

## Metadata

```lua
sounds = {
    on_verb_break = "glass-shatter.opus",   -- a verb used on this object
    on_state_lit  = "match-strike.opus",    -- entering an FSM state
    on_mutate     = "cloth-tear.opus",      -- being rewritten into something else
},
```

Rooms name a looping background with `ambient_loop` (or `sounds.ambient`).

## Events

| Moment | Effect |
|--------|--------|
| A verb acts on an object | Plays `on_verb_<verb>` |
| FSM transition | Plays `on_state_<state>` |
| [Mutation](architecture-decisions.md) | Stops the old object's sounds, plays `on_mutate`, loads the new object's sounds |
| Entering / leaving a room | Starts / stops its ambient loop |
| A `play_sound` [effect](effects-pipeline.md) | Plays a key or a file |

A key is resolved from the object's own `sounds` entry, then from the generic table in `src/engine/sound/defaults.lua`, and is otherwise silent. The defaults give common actions (open, lock, drop, hit and so on) a sound without any per-object work.

## Manager

`src/engine/sound/init.lua` is platform-independent. `scan_object` collects an object's files and `flush_queue` loads them through the driver. The manager tracks what each owner is playing and caps concurrency (four one-shots, three ambient loops; the oldest gives way). It provides play/stop, room enter/exit, volume, mute and enable controls.

Without a driver, or when muted or disabled, playback calls do nothing. A failing driver never breaks the game.

## Drivers

A driver implements `load`, `play`, `stop`, `stop_all`, `set_master_volume`, `unload` and `fade`.

- **Web** (`web-driver.lua`) bridges Fengari to the Web Audio code in `web/audio-driver.js`. Audio is Opus with an MP3 fallback; a sound with no loaded file plays as a synthesized placeholder.
- **Null** (`null-driver.lua`) does nothing. The terminal and headless builds use it, so tests exercise the same code paths as the browser.

Audio files live in `assets/sounds/`, grouped by kind, and the web build copies them alongside the game.
