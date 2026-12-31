# UI Architecture Overview

**Version:** 1.0  
**Author:** Smithers (UI Engineer)  
**Last Updated:** 2026-03-22  
**Purpose:** Complete specification of the user interface layer, text presentation, and parser pipeline.

---

## Overview

The MMO UI layer handles all player interaction: input capture, command parsing, text formatting, sensory output, and feedback presentation. It is the translation layer between natural language player commands and engine-level verb dispatch.

**Key Components:**
1. **REPL Loop** — Read-Eval-Print Loop for command input/output
2. **Parser Pipeline** — 6-tier system for interpreting player commands
3. **Display System** — Text formatting, word-wrapping, sensory presentation
4. **Terminal UI** — Split-screen interface (optional) with status bar
5. **Feedback Layer** — Success/failure messages, error reporting, disambiguation

---

## Core Principles

The UI layer is governed by these design principles from the [Core Principles](../meta/core-principles.md):

- **Principle 6: Objects Exist in Sensory Space** — State determines perception. Dark room ≠ lit room.
- **Principle 8: The Engine Executes Metadata; Objects Declare Behavior** — UI layer interprets object metadata (sensory descriptions, on_look callbacks) without hard-coding object-specific display logic.

**UI-Specific Principles:**
1. **Natural Language First** — Players type commands in plain English, not code
2. **Zero-Token Path** — The parser never calls a language model at runtime
3. **Graceful Degradation** — Unknown verbs fall back to phrase matching; inexact object names fall back to fuzzy resolution
4. **Sensory-Aware** — All output adapts to light/dark, player vision state, worn items
5. **Diagnostic Transparency** — Failed commands show what the parser tried (in debug mode)

---

## Architecture: The Three Layers

```
┌──────────────────────────────────────────────────────────┐
│  LAYER 1: INPUT CAPTURE & LINE HANDLING                  │
│  - Read player command from terminal/UI                   │
│  - Strip trailing "?", split into separate commands       │
└──────────────────────────────────────────────────────────┘
                         ↓
┌──────────────────────────────────────────────────────────┐
│  LAYER 2: PARSER PIPELINE (Tier 1-6)                     │
│  - Tier 1: Politeness stripping                           │
│  - Tier 2: Preprocessing and verb dispatch                │
│  - Tier 3: Phrase matching for unknown verbs              │
│  - Tier 4: GOAP prerequisite planning                     │
│  - Tier 5: Context window                                 │
│  - Tier 6: Fuzzy object-name resolution                   │
└──────────────────────────────────────────────────────────┘
                         ↓
┌──────────────────────────────────────────────────────────┐
│  LAYER 3: OUTPUT FORMATTING & FEEDBACK                   │
│  - Room descriptions (dynamic composition)                │
│  - Object descriptions (state-aware, sensory)             │
│  - Action feedback (success/failure messages)             │
│  - Error messages (helpful, constraint-explaining)        │
│  - Word-wrapping (78-char terminal width)                 │
└──────────────────────────────────────────────────────────┘
```

---

## File Structure

```
src/
  main.lua                   — Entry point, wires everything together
  engine/
    loop/
      init.lua               — REPL loop: read input → parse → dispatch → tick
    parser/
      preprocess.lua         — Input normalization (Tier 2), with preprocess/
      init.lua               — Tier 3 wrapper
      embedding_matcher.lua  — Phrase matching (Tier 3)
      goal_planner.lua       — GOAP backward-chaining (Tier 4)
      context.lua            — Context window (Tier 5)
      fuzzy.lua              — Fuzzy noun resolution (Tier 6)
      json.lua               — JSON parser for the phrase index
    verbs/
      init.lua               — Verb handler registration
    display.lua              — Word-wrapping, print() override
    ui/
      init.lua               — Split-screen terminal UI
      status.lua             — Status bar
      presentation.lua       — Text formatting, time constants
docs/
  architecture/
    ui/                      — THIS DIRECTORY
      README.md              — This file
      text-presentation.md   — Output formatting, sensory descriptions
    engine/
      parser/                — Parser docs (see its README.md)
```

---

## The REPL Loop

**Location:** `src/engine/loop/init.lua`

The Read-Eval-Print Loop (REPL) is the heartbeat of the UI. Each pass:

1. Refreshes the status bar, if the terminal UI is active.
2. Reads a line. Scroll commands and `options` number picks are handled here.
3. Strips trailing `?` and splits the line into commands.
4. For each command:
   - preprocesses it into a verb and a noun,
   - asks what to do if it is only an object name,
   - resolves pronouns or a missing noun from context,
   - runs any prerequisite steps from the goal planner,
   - calls the verb handler, or falls back to phrase matching if the verb is unknown.
5. Ticks state machines, timers and other per-turn systems.
6. Ends the game if `context.game_over` is set.

**Key Features:**
- **Compound Commands:** "take key and unlock door" splits into two commands. "and" splits only when the next word is a verb.
- **Question Handling:** "what's inside?" → "examine it"
- **Scroll Support:** `/up`, `/down`, `/bottom` (if terminal UI active)
- **Tick System:** Each line of input = 1 tick (360 game seconds for timers)

---

## The Parser Pipeline

| Tier | Job |
|------|-----|
| 1 | Remove polite and conversational wording |
| 2 | Normalize input and dispatch a known verb |
| 3 | Match unknown verbs against a phrase index (BM25 and word similarity) |
| 4 | Plan prerequisite actions (GOAP) |
| 5 | Remember recent context ("it", "go back") |
| 6 | Resolve inexact object names |

The numbers name the tiers; they are not the order of execution. Only Tier 3 is a fallback from Tier 2.

See the [parser docs](../engine/parser/README.md) for complete details.

---

## Text Presentation

See [text-presentation.md](text-presentation.md) for complete details.

**Key Systems:**
- **Dynamic Room Descriptions** — Composed from three sources: room description, object presences, visible exits
- **Sensory Output** — Objects return different descriptions based on light state, player vision
- **Word-Wrapping** — All text wrapped at 78 characters (configurable) to prevent terminal line-splitting
- **Error Messages** — Failures explain *why* (constraint blocking action, not just "command failed")

**Example Output:**

```
> look
A Small Bedroom

Stone walls surround you, bare and cold. A single window admits faint 
starlight. The air smells faintly of tallow and dust.

A four-poster bed dominates the room, its linen sheets rumpled. A small 
nightstand sits beside it. A heavy wardrobe stands against the far wall.

Exits:
  north: A wooden door (locked)
```

---

## Terminal UI (Optional)

**Module:** `src/engine/ui/init.lua`, a split-screen interface in pure Lua and ANSI escape codes.

- **Split-screen layout** — Status bar (top) + output window + delimiter + input line
- **Status bar** — Level + room name, game time, matches remaining, candle state (see `engine/ui/status.lua`)
- **Scrollback buffer** — 500 lines; scroll with `/up`, `/down`, `/bottom`
- **Word-wrapping integration** — UI window width syncs with `display.WIDTH`

**Activation:**
```lua
-- In main.lua, unless --no-ui or --headless:
ui_active = ui.init()
if ui_active then
  display.ui = ui
  display.WIDTH = ui.get_width()
end
```

**Fallback:**
When UI is not active, REPL uses standard `io.read()` and `print()` (with word-wrapping).

---

## Sensory System Integration

The UI layer is **sensory-aware**. Output adapts based on:
1. **Light State** — Room is lit/dim/dark
2. **Player Vision** — Wearing blindfold/sack blocks LOOK
3. **Object State** — Candle lit vs unlit, door open vs closed

**Examples:**

```
# Bright room, candle lit:
> look
A Small Bedroom
Dawn light pours through the window. A lit candle on the nightstand casts 
a warm glow.

# Dark room, no light:
> look
You can't see anything. The darkness is absolute.

# Wearing sack on head (vision blocked):
> look
Your sight is blocked. Perhaps you could remove what's covering your eyes?

# Dark room, using FEEL instead:
> feel
You run your hands over rough linen sheets. The bed is soft beneath your 
fingers. The air feels cool.
```

**Verb Gating:**
- `LOOK`, `EXAMINE`, `READ` — Require light AND unblocked vision
- `FEEL`, `SMELL`, `TASTE`, `LISTEN` — Work in darkness, bypass vision blocking

See [player-sensory.md](../player/player-sensory.md) for complete sensory rules.

---

## Error Messages & Feedback

**Design Philosophy:** Errors should explain the *constraint* blocking the action, not just fail silently.

**Bad Error (Old):**
```
> take rug
TAKE FAILED.
```

**Good Error (Current):**
```
> take rug
The rug is too heavy for you to lift. Perhaps it could be moved aside 
instead?
```

**Constraint Categories:**
- **Physical:** Too heavy, too large, immovable
- **State:** Container closed, door locked, object broken
- **Capability:** Need tool (fire_source to light candle), need skill (sewing to sew)
- **Sensory:** Too dark to see, vision blocked
- **Inventory:** Hands full, backpack at capacity

**Diagnostic Mode:**
When `--debug` is active, phrase-matching results are shown:
```
[Parser] Tier 3 match: "retrieve the candle" → get candle (score: 8.79, phrase: "get a tallow candle")
[Parser] No match found. Input: "frobnicate the candle" | No candidates.
```

Without `--debug`, a failed match prints "I'm not sure what you mean..." with a suggestion to type `help`.

---

## Verb Handlers

**Location:** `src/engine/verbs/init.lua`

Each verb is a Lua function that receives `(context, noun)`:

```lua
verbs["look"] = function(ctx, noun)
  local room = ctx.current_room
  -- Check light state
  if not has_light(room, ctx) then
    print("You can't see anything. The darkness is absolute.")
    return
  end
  -- Check player vision
  if player_vision_blocked(ctx.player) then
    print("Your sight is blocked.")
    return
  end
  -- Compose room description
  print(room.name)
  print(compose_room_description(room, ctx.registry))
end
```

**Verb Categories:**
1. **Navigation & Perception** (8 verbs): LOOK, EXAMINE, READ, SEARCH, FEEL, SMELL, TASTE, LISTEN
2. **Inventory Management** (7 verbs): TAKE, DROP, INVENTORY, WEAR, REMOVE, PUT, OPEN, CLOSE
3. **Object Interaction** (9 verbs): LIGHT, STRIKE, EXTINGUISH, BREAK, TEAR, WRITE, CUT, SEW, PRICK
4. **Movement** (4 verbs): GO, NORTH, SOUTH, EAST, WEST, UP, DOWN
5. **Meta & Help** (3 verbs): HELP, QUIT, TIME

**Total:** 31 verbs (as of 2026-03-22)

See [docs/design/verb-system.md](../../design/verb-system.md) for complete verb reference.

---

## Context Tracking

The game context passed to the loop and verb handlers includes:

```lua
context = {
  registry       = reg,           -- Live object registry
  current_room   = room,          -- Player location
  player         = player,        -- Player state (hands, worn, skills)
  verbs          = verb_handlers, -- Verb dispatch table
  parser         = parser_instance, -- Tier 3 phrase matcher
  game_start_time = os.time(),    -- Real-world start time
  game_start_hour = presentation.GAME_START_HOUR, -- 2 AM
  on_tick        = tick_callback, -- Post-command tick
  ui             = ui_or_nil,     -- Terminal UI, if active
}
```

**Context Usage:**
- **Command parsing** — The loop sets `last_noun`, `tool_noun` and similar fields while processing a command
- **Tier 5** — `parser/context.lua` keeps recent objects, discoveries and the previous room
- **Game Clock** — UI status bar shows game time (24x real-time speed)
- **FSM Tick** — Post-command phase triggers timer countdowns (match burns, candle depletes)

---

## Natural Language Preprocessing

**Location:** `src/engine/parser/preprocess.lua` (function `preprocess.natural_language`)

Before dispatch, questions and phrases are rewritten into verb+noun:

```lua
"what is around?"       → "look" ""
"what's in the box?"    → "examine" "box"
"what time is it?"      → "time" ""
"what am I carrying?"   → "inventory" ""
"take out match"        → "pull" "match"
"roll up rug"           → "move" "rug"
"put out candle"        → "extinguish" "candle"
"put on gloves"         → "wear" "gloves"
"take off gloves"       → "remove" "gloves"
"go to bed"             → "sleep" ""
"use needle on cloth"   → "sew" "cloth with needle"
```

See [Tier 2](../engine/parser/parser-tier-2-basic.md) for the full pipeline.

---

## Related Systems

- **Parser Pipeline:** [parser docs](../engine/parser/README.md)
- **Text Presentation:** [text-presentation.md](text-presentation.md)
- **Verb System:** [../../design/verb-system.md](../../design/verb-system.md)
- **Player Sensory:** [../player/player-sensory.md](../player/player-sensory.md)
- **Core Principles:** [../meta/core-principles.md](../meta/core-principles.md)

---

## Open Improvement Areas

1. **Error Message Coverage** — Some verbs have helpful errors, others don't. Need systematic audit:
   - All verbs should explain failures
   - Standard constraint categories (physical, state, capability, sensory, inventory)
   - Template-based error generation?

2. **Mobile UI Adaptation** — On mobile, the UI needs:
   - Touch-friendly input (virtual keyboard, autocomplete?)
   - Swipe gestures for scrollback?
   - Smaller text width (40-60 chars)?
   - Status bar persistence (always visible)?

---

**END OF OVERVIEW**  
*See individual UI architecture docs for implementation details.*
