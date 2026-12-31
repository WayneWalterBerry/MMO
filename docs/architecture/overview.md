# Architecture Overview

**Version:** 1.3  
**Last Updated:** 2026-03-22
**Author:** Brockman (Documentation)  
**Purpose:** High-level map of how all systems fit together. Detailed specs are in linked docs.

---

## 🏛️ Core Architecture Principles

The MMO engine is built on **four foundational design patterns**. These are not features bolted on—they are the pillars of engine design:

### 1. **Finite State Machines (FSM)**
Objects declare all possible states and transitions via metadata. Content authors design states (lit/unlit, open/closed, locked/unlocked), and the engine enforces transitions through consumable ticks and verb handlers. No state is hardcoded—everything is declarative in object `.lua` files.

**See:** [Object System (Layer 4)](#layer-4-object-system), [Layer 9: Consumables & Temporal Effects](#layer-9-consumables--temporal-effects)

### 2. **Parser Pipeline (6-Tier Hierarchical Recovery)**
Players type natural language commands. The parser has six tiers: politeness stripping, input normalization and verb dispatch, phrase matching, goal planning, a context window, and fuzzy object-name resolution. No tier calls a language model at runtime.

**See:** [Layer 2: Parser System](#layer-2-parser-system)

### 3. **Engine Hooks (Event-Driven Extensibility)** ⭐ CORE PRINCIPLE
Game mechanics that fire on events are not hardcoded—they're registered handlers that metadata authors wire into their content. Hooks fire at engine integration points (player movement, inventory changes, timers, room arrivals) and apply effects without engine code changes. This is distinct from FSM: hooks are **game-wide event reactions**, FSM is **per-object state management**. Together they enable complex behaviors: `on_traverse` hook fires → checks inventory → triggers FSM transition.

**See:** [Engine Hooks](#layer-35-engine-hooks-event-driven-extensibility) (below), [docs/architecture/engine/event-handlers/](engine/event-handlers/)

### 4. **JIT (Just-In-Time) Web Delivery**
The engine is too large to ship in a single download. Instead, a 3-layer delivery pipeline bootstraps the game: (1) bootstrapper (entry point), (2) compressed core engine, (3) individual metadata files loaded on-demand as player explores the world.

**See:** [docs/architecture/web/jit-loader.md](web/jit-loader.md)

---

### Object System Principles

**See [Core Architecture Principles](meta/core-principles.md) for the nine principles governing object behavior, including:**
1. Code-Derived Mutable Objects
2. Base Objects → Object Instances
3. Objects Have FSM; Instances Know Their State
4. Composite Objects Encapsulate Inner Objects
5. Multiple Instances Per Base Object; Each Instance Has a Unique GUID
6. Objects Exist in Sensory Space; State Determines Perception
7. Objects Exist in Spatial Relationships

---

## The System Stack

### Layer 1: Engine Core

**Runtime:** Lua (5.4)  
**Entry Point:** `src/main.lua`

The engine is a **self-modifying Lua interpreter**. All game state is represented as Lua code/data. When the player acts, the engine rewrites the object definitions to reflect new state.

**Core Files:**
- `src/engine/loop/init.lua` — Main game loop (read command → parse → verb dispatch → tick → render)
- `src/engine/parser/` — Parser modules (see [Layer 2](#layer-2-parser-system))
- `src/engine/verbs/init.lua` — Verb handlers (31 verbs, pluggable)
- `src/engine/registry/init.lua` — Object registry (load, store, query)
- `src/engine/loader/init.lua` — Object template resolution + inheritance
- `src/engine/containment/init.lua` — Containment validation (5-layer checks)
- `src/engine/mutation/init.lua` — Code rewrite engine (object state transitions)

---

### Layer 2: Parser System

Six tiers. The [parser docs](engine/parser/README.md) are the full reference; start with the [pipeline overview](engine/parser/parser-pipeline-overview.md).

| Tier | Job | Code |
|------|-----|------|
| [1](engine/parser/parser-tier-1-politeness.md) | Remove polite and conversational wording | `parser/politeness.lua` |
| [2](engine/parser/parser-tier-2-basic.md) | Normalize input and dispatch a known verb | `parser/preprocess.lua`, `parser/preprocess/`, `loop/init.lua` |
| [3](engine/parser/parser-tier-3-compound.md) | Match unknown verbs against a phrase index (BM25 and word similarity) | `parser/init.lua`, `parser/embedding_matcher.lua` |
| [4](engine/parser/parser-tier-4-goap.md) | Plan prerequisite actions (GOAP) | `parser/goal_planner.lua` |
| [5](engine/parser/parser-tier-5-context.md) | Remember recent context ("it", "go back") | `parser/context.lua` |
| [6](engine/parser/parser-tier-6-fuzzy.md) | Resolve inexact object names | `parser/fuzzy.lua` |

Code paths are under `src/engine/`.

**The numbers name the tiers; they are not the order of execution.** Only Tier 3 is a fallback from Tier 2. Tier 4 runs before the verb handler, Tier 5 is consulted at several points, and Tier 6 runs inside the handler when it looks up an object.

**Example: "light the candle"**
1. Tier 2 preprocesses the line to verb `light`, noun `the candle`.
2. Tier 4 sees that the candle needs a `fire_source` and plans: take a match from the matchbox, strike it.
3. The plan runs through the verb handlers, then the `light` handler runs.

Tier 3 is not involved, because `light` is a known verb.

---

### Layer 2.5: Terminal UI (Split-Screen Display)

**Design:** Classic IF split-screen: output window (scrollable, top), status bar (top line), input line (bottom).

**Components:**
- **Output Window:** Renders all game output (action results, sensory descriptions). Scrollback buffer holds 500 lines. User can scroll up/down with `/up`, `/down`, `/bottom` commands.
- **Status Bar:** Single-line display at screen top. Left-justified (player name, location) / right-justified (light state, health, etc.). Updates per turn.
- **Input Line:** Bottom line where player types commands. Cursor visible. Separate from output — no game output mixes with user input.
- **ANSI Escape Codes:** Pure Lua implementation, no C libraries. Windows-compatible. Uses scroll regions to isolate status bar.

**Implementation:**
- `src/engine/ui/init.lua` — Terminal UI module
- `display.ui` hook intercepts all `print()` calls
- `--no-ui` flag for fallback to simple REPL (test mode, piped input)

**See Also:** Detailed design in (future: `docs/design/terminal-ui.md`)

---

### Layer 2.75: Timed Events & Ambient Output

**Design:** Objects declare embedded timers that emit ambient events to the output window.

**Types:**
- **One-shot timers:** Fire once after N time units (time bomb, timed door unlock)
- **Recurring timers:** Fire repeatedly every N time units (clock chime, dripping water, creaking floorboards)

**Example (Wall Clock in Bedroom):**
```lua
timers = {
  {
    name = "hourly_chime",
    interval = 3600,  -- 1 in-game hour in seconds
    recurring = true,
    message = function(self, now)
      local hour = math.floor((now % 86400) / 3600)
      local chime_count = (hour == 0) and 12 or (hour % 12)
      return ("The clock chimed %d time%s."):format(chime_count, chime_count == 1 and "" or "s")
    end
  }
}
```

**Output:** Emitted regardless of player action. Creates sense of world simulation.

---

### Layer 3: Verb Dispatch

**Count:** 31 verbs across 4 categories

#### Navigation & Perception (7)
LOOK, EXAMINE, FEEL, SMELL, TASTE, LISTEN, READ

#### Inventory (6)
TAKE, DROP, INVENTORY, WEAR, PUT, OPEN, CLOSE

#### Object Interaction (8)
LIGHT, STRIKE, EXTINGUISH, BREAK, TEAR, WRITE, CUT, SEW, PRICK

#### Movement (6+)
NORTH, SOUTH, EAST, WEST, UP, DOWN, GO, ENTER, EXIT, DESCEND, CLIMB (all route through unified `handle_movement`)

#### Meta (2)
HELP, QUIT

**Architecture: Generic Handlers + Object-Owned FSM**

Verb handlers in `src/engine/verbs/init.lua` are generic infrastructure — they dispatch commands but contain NO object-specific logic. 

Example: The OPEN handler doesn't have special cases for "wooden doors," "drawers," "cursed gates," or "time-locked safes." Instead, each object declares its own transitions and prerequisites in its FSM metadata:

```lua
-- In src/meta/rooms/bedroom-door.lua
mutations = {
    open = {
        requires_tool = "key",       -- Only object knows it needs a key
        requires_skill = nil,
        becomes = "bedroom-door-open",
        message = "The door swings inward.",
        timed_revert = 30            -- Door auto-closes after 30 ticks
    }
}
```

When the OPEN handler runs:
1. Engine finds the target object (bedroom-door)
2. Looks up the object's transition rules (mutations.open)
3. Checks prerequisites from the **object's FSM**, not engine code
4. Executes the mutation (replaces object definition)
5. Returns the object's message

**Result:** The engine is truly generic. Objects own their state machines. This enables:
- Cursed interactions (object FSM returns nonsense messages)
- Room-specific verb behavior (via object-specific mutations)
- Dynamic verb adaptation (object mutations change based on universe state)
- No engine changes needed for new object types

**Movement Handler Unification:**
- All movement verbs route through `handle_movement(ctx, direction)`
- Handles: direction alias resolution, keyword search, exit accessibility checks (locked doors)
- Room transition: updates `ctx.current_room`, loads room contents, resets view

**Verb Handler Pattern:**
```lua
verb.LIGHT = function(ctx, target, tool)
    -- 1. Resolve target object
    -- 2. Check for requires_tool capability
    -- 3. Check for success conditions (light source present, object lightable)
    -- 4. Execute mutation (swap object definition)
    -- 5. Print message
    -- 6. Return success/fail
end
```

**Tool Resolution:** Verbs can request capabilities (`requires_tool`). Engine searches player inventory for matching `provides_tool`. First match wins.

---

### Layer 3.5: Engine Hooks (Event-Driven Extensibility)

**Design:** Game mechanics that react to events are not hardcoded into verb handlers. Instead, they're **registered handlers that fire at engine integration points**, allowing metadata authors to wire them into content without writing engine code.

**Key Distinctions:**
- **FSM** (Layer 4): Per-object state machines. Objects declare states and transitions. Content authors define what states exist and prerequisites for transitions.
- **Engine Hooks** (Layer 3.5): Game-wide event reactions. Engine developers build handlers. Content authors wire them via metadata. Hooks can *trigger* FSM transitions but don't *own* object state.

**How It Works:**

1. **Engine registers handlers at startup:**
   ```lua
   hooks.register("on_traverse", "wind_effect", wind_effect_handler)
   ```

2. **Metadata declares which hook to invoke + parameters:**
   ```lua
   -- In room metadata
   exits = {
       down = {
           target = "cellar",
           on_traverse = {
               type = "wind_effect",
               extinguishes = { "candle" },
               message = "A chill updraft snuffs your candle!"
           }
       }
   }
   ```

3. **Engine dispatches at the right moment:**
   - Player types "go down" → `handle_movement()` validates exit
   - Engine calls `hooks.dispatch("on_traverse", exit.on_traverse, ctx)`
   - Wind handler runs → checks inventory → FSM transitions candle lit→extinguished
   - Player moves to new room

**Currently Implemented Hooks:**
- `on_traverse` — Fires when player moves through an exit. Existing: `wind_effect` (extinguishes unprotected items).

**Proposed Hook Types** (12 planned):
- `on_enter_room` — Room arrival effects (ambiance, traps, discoveries)
- `on_leave_room` — Room departure effects (locks, collapses)
- `on_pickup` — Item acquisition (curses, stat changes)
- `on_drop` — Item drop (fragile breaks, spills)
- `on_examine` — Examination discovery (secret compartments, knowledge)
- `on_combine` — Item combination (crafting, reactions)
- `on_use` — Item usage on target
- `on_timer` — Threshold-based effects
- `on_first_visit` — First visit to room
- `on_death` — Player health reaches zero
- `on_npc_react` — NPC observes player action

**Architecture:**
- **Registry:** `src/engine/hooks/init.lua` — Central registry + dispatch logic
- **Handlers:** Separate modules in `src/engine/hooks/` (e.g., `on_traverse.lua`, future: `on_pickup.lua`)
- **Integration Points:** Single call to `hooks.dispatch()` at each engine event location

**Why This Matters:**
Hooks enable puzzle designers to create complex behaviors without touching engine code. All future game mechanics that fire on events should be hooks, not hardcoded verb extensions. This keeps the engine simple, extensible, and content-driven.

**See:** [docs/architecture/engine/event-handlers/](engine/event-handlers/) for detailed hook specifications and [puzzle-designer-guide.md](engine/event-handlers/puzzle-designer-guide.md) for authoring guide.

---

### Layer 2.5.5: Multi-Room System

**Design:** World is multi-room. All rooms load at startup. Objects persist across room boundaries.

**Architecture:**
- **Room Registry:** `context.rooms = { bedroom = {...}, cellar = {...}, ... }`
- **Object Registry:** Single shared registry across all rooms
- **Room Contents:** Each room has `room.contents` array (which objects are in this room)
- **Player Location:** `ctx.current_room` tracks current room ID (see [player/player-movement.md](player/player-movement.md))

**Loading:**
- Startup: Load all `.lua` files from `src/meta/rooms/`
- Each room returns: `{ id, name, description, contents, ...}`
- Rooms instantiated into `context.rooms` table

**Movement:**
- See [player/player-movement.md](player/player-movement.md) for complete movement mechanics
- Summary: Player types "go north" → `handle_movement` looks up exit → checks accessibility → transitions `ctx.current_room` → resets view

**Object Persistence:**
- Drop item in bedroom → item stays in registry with `location = "bedroom"`
- Move to cellar → return to bedroom → item still there
- Objects tick only in current room + player hands (prevents resource burn in other rooms)

---

### Layer 4: Object System

**Architecture:** Single Lua file per logical object (including all states/parts).

#### Object Definition Structure
```lua
{
    id = "candle",
    name = "A tapered candle",
    size = 1,
    weight = 0.1,
    template = "small-item",           -- Inherit defaults from template
    provides_tool = "fire_source",      -- Optional: what capability does this provide?
    casts_light = true,                 -- Optional: does this emit light?
    on_look = function(self) return "..." end,
    on_feel = "Smooth wax.",
    on_smell = "Pleasant vanilla scent.",
    mutations = {
        extinguish = {
            becomes = "candle",         -- Return to unlit state
            message = "The flame goes out.",
        }
    }
}
```

#### Object States via Mutations
- **Match:** unlit → lit (30 ticks) → spent
- **Candle:** unlit → lit (100 ticks) → stub (20 ticks) → spent
- **Nightstand:** closed → open (reversible, container access gate)
- **Paper:** blank → paper-with-writing (one-way, text embedded in definition)

**Code Rewrite Model:** When a mutation triggers, the entire object definition is replaced. Old definition removed from registry, new one inserted. No separate state flags.

#### Composite Objects
- **Single file:** nightstand.lua contains nightstand + drawer definitions
- **Detachable parts:** drawer has factory function; can detach to become independent
- **FSM state names:** `closed_with_drawer`, `closed_without_drawer` (reflect component presence)
- **Part reversibility:** Design choice per part (drawer reversible, cork irreversible)

#### Object Templates
**Single-level inheritance** (no deep chains):
- `sheet.lua` — fabric/cloth family
- `furniture.lua` — heavy immovable objects
- `container.lua` — bags, boxes, chests
- `small-item.lua` — tiny portable items

Instance properties override template properties. Loader uses deep merge.

---

### Layer 5: Containment System

**5-Layer Validation Chain:**

1. **Layer 1:** Is target a container? (has `container` field)
2. **Layer 2:** Does item fit physically? (size tier ≤ max_item_size)
3. **Layer 3:** Is there room left? (total_weight ≤ weight_capacity)
4. **Layer 4:** Category accept/reject? (is item in allowed categories?)
5. **Layer 5:** Weight limit? (item weight + contents < capacity)

**Multi-Surface Support:**
```lua
container = {
    surfaces = {
        top = { capacity = 3, weight_capacity = 20, max_item_size = 3 },
        inside = { capacity = 5, weight_capacity = 15, max_item_size = 2, accessible = false }
    }
}
```

**Key Properties:**
- `weight` (number) — object's own weight
- `weight_capacity` (number) — how much stuff can it hold?
- `size` (1-6) — how large is this object physically?
- `max_item_size` (1-6) — what's the biggest item that fits through opening?
- `categories` (table) — what types does this belong to? (e.g., "book", "clothing", "tool")

---

### Layer 6: Player Model

**See:** [player/](player/) directory for complete player system documentation:
- `player-model.md` — Inventory, hands, worn items, skills structure
- `player-movement.md` — Movement verbs, exit system, location tracking
- `player-sensory.md` — Light/dark system, vision blocking, sensory gating

Player entity contains hands (2 slots), worn items (body slots), and learned skills. See player/ folder for full details.

---

### Layer 7: World State & Time

**Game Clock:**
- Real-time OS time × 24 = game seconds
- Always accurate, even between commands
- 24-hour cycle: 6 AM (dawn) to 6 PM (dusk) to 2 AM (night)
- Used for light/dark calculations

**Game State:**
- Collection of all object definitions (mutable Lua code)
- Player state (inventory, worn, skills, location)
- Exit state (locks, open/closed doors)
- Room visibility (light/dark, what's visible)

**Persistence (Cloud):**
- Mutated state persists to cloud storage
- Enables cross-device play
- Supports analytics on universe evolution

---

### Layer 8: Light & Dark System

**See:** [player/player-sensory.md](player/player-sensory.md) for complete sensory system documentation.

Summary: Objects with `casts_light` emit light. Darkness gates LOOK/EXAMINE verbs. FEEL/SMELL/LISTEN work in darkness. Vision-blocking wearables override light state, creating puzzle elements.

---

### Layer 9: Consumables & Temporal Effects

**Event-Driven Ticks:**
- 1 tick = 1 player command
- Ticks happen after the commands on a line have run
- Each object tracks remaining ticks in current state

**Match Lifecycle:**
1. Unlit (any number of ticks)
2. Strike on matchbox → mutates to `match-lit`
3. Lit (30 ticks, warning at 5 ticks)
4. Auto-transition to `match-spent` (terminal)
5. Spent (can't be relit)

**Candle Lifecycle:**
1. Unlit (any number of ticks)
2. Light with fire source → mutates to `candle-lit`
3. Lit (100 ticks, warning at 10 ticks)
4. Auto-transition to `candle-stub` (medium burn)
5. Stub (20 ticks, warning at 5 ticks — urgent)
6. Auto-transition to `candle-spent` (terminal)
7. Spent (no light, can't be relit)

**Terminal States:**
- Once spent, object cannot transition back to any active state
- "Spent" means destroyed/unusable for puzzle purposes
- Prevents infinite resource loops

---

### Layer 10: Game Loop

**Each Turn:**

```
1. [Input] Read a line from the player and split it into commands
2. [Parse] For each command: preprocess to verb + noun
3. [Plan] Run any prerequisite steps the goal planner returns
4. [Dispatch] Call the verb handler; unknown verbs go to phrase matching
5. [Execute] Verb mutates objects, checks conditions, prints output
6. [Tick] After all commands, advance timers and state machines
7. [Check] If ctx.game_over, break loop and prompt "Play again?"
8. [Repeat]
```

**Context Object (passed to all verbs):**
```lua
ctx = {
    player = { ... },           -- Current player state
    registry = { ... },         -- All object definitions
    current_room = "bedroom",   -- Player location
    game_over = false,          -- Exit flag
}
```

---

## Data Flow: Command → Verb → Object → FSM → Response

The player is holding the matchbox and types `light candle`:

```
"light candle"
    ↓
Tier 2: verb = "light", noun = "candle"
    ↓
Tier 4: candle needs fire_source, none lit
        Plan: take match from matchbox → strike match on matchbox
    ↓
Planner runs each step through its verb handler
    ↓
light handler: finds the candle, uses the lit match, changes the candle's state
    ↓
Loop ticks timers and state machines
```

Game output:

```
You'll need to prepare first...

You look for match from matchbox...
You take a wooden match from a small matchbox.
You drag the match head across the striker strip. It sputters once, twice --
then catches with a sharp hiss and a curl of sulphur smoke. A tiny
flame dances at the tip.

The wick catches the flame and curls to life, throwing a warm amber glow
across the room. Shadows retreat to the corners like startled cats.
The match flame reaches your fingers and dies. You drop the blackened stub.
```

---

## Integration Points

### Verb + Object
- Verbs declare requirements: `requires_tool`, `requires_skill`
- Objects declare capabilities: `provides_tool`, `provides_skill`
- Engine matches requirements to capabilities

### Parser + Verb
- Parser yields a verb and a noun string
- The loop splits "with Y" and similar phrases off the noun and stores them on the context
- Verb handlers are called as `handler(context, noun)` and resolve objects themselves

### FSM + Mutation
- FSM state names match file naming: `candle`, `candle-lit`, `candle-spent`
- Mutation triggers code swap (old definition → new definition)
- Auto-transitions happen after verb execution

### Container + Inventory
- Player inventory is a container (special: no gravity, tied to player body)
- Worn items are tracked separately (don't consume hand slots)
- Hand slots limited (0/1/2 hands required per object)

### Light + Rendering
- Room renders based on light state (bright/dark)
- Sensory descriptions gated by light/dark
- Wearables can override light state (vision blocking)

### Skills + Verbs
- Verbs gate on `required_skill`
- Player learns skills through gameplay
- Skills unlock tool combinations and new mutations

---

## Design Principles

1. **Code IS State** — No separate flag system. Object definitions are mutable and definitive.
2. **Capability Matching** — Tools provide capabilities; verbs require them. Extensible beyond specific items.
3. **5-Layer Containment** — Systematic validation prevents "put desk in elephant" nonsense.
4. **Event-Driven Time** — Time advances with player commands; matches burn urgently.
5. **Sensory Over Visual** — Darkness forces FEEL/SMELL/LISTEN; creates puzzle depth.
6. **Single-File Composites** — All parts of an object live in one file; FSM names reflect states.
7. **Six-Tier Parser** — Deterministic parsing with no runtime language model; unmatched input gets a visible failure.
8. **Cloud Persistence** — Universe state lives in cloud; players resume cross-device.
9. **Player-Per-Universe** — Each player has their own world; opt-in multi-player.
10. **LLM at Build Time** — Content generated once at build time; procedurally varied per player; no per-interaction tokens.

---

## Cross-References

- **Player System:** [player/](player/)
  - [player-model.md](player/player-model.md) — Inventory, hands, worn items, skills
  - [player-movement.md](player/player-movement.md) — Movement, exits, location tracking
  - [player-sensory.md](player/player-sensory.md) — Light/dark, vision blocking, sensory gating
- **Parser:** [parser docs](engine/parser/README.md), [command-variation-matrix.md](../design/command-variation-matrix.md)
- **Object Details:** [fsm-object-lifecycle.md](../design/fsm-object-lifecycle.md), [composite-objects.md](../design/composite-objects.md)
- **Container Details:** [containment-constraints.md](engine/containment-constraints.md)
- **Wearable Details:** [wearable-system.md](../design/wearable-system.md)
- **Verb Reference:** [verb-system.md](../design/verb-system.md)
- **Tool Patterns:** [tool-objects.md](../design/tool-objects.md)
- **Skills Design:** [player-skills.md](../design/player-skills.md)
- **Room Design:** [dynamic-room-descriptions.md](rooms/dynamic-room-descriptions.md), [room-exits.md](rooms/room-exits.md), [spatial-system.md](../design/spatial-system.md)
- **Terminal UI:** `docs/design/terminal-ui.md` (planned)
- **Timed Events:** `docs/design/timed-events.md` (planned)
- **Architecture Decisions:** [architecture-decisions.md](engine/architecture-decisions.md)

---

## Future Expansion Points

- **Procedural Variation:** Seeded universe templates for replay differentiation
- **Multiverse Merging:** Double-opt-in player universe merges (post-MVP)
- **NPC AI:** Static → Reactive → Proactive (Phase 2+)
- **Combat System:** Turn-based verb system (Phase 2+)
- **Magic System:** High-level verbs triggering LLM effects (Phase 3+)
- **More Verbs:** Start with 31; extensible for custom puzzles
- **ONNX Runtime:** Real vector embeddings in browser (Phase 2)
- **App Store:** Capacitor wrapping for iOS/Android (Phase 3+)

