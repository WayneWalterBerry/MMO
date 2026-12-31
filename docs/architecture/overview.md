# Architecture Overview

A high-level map of how the systems fit together. Detailed specifications are in the linked docs.

---

## Core Architecture Principles

The engine rests on four design patterns.

### 1. Finite State Machines (FSM)
Objects declare their states and transitions as metadata. Content authors design the states (lit/unlit, open/closed, locked/unlocked) and the engine enforces the transitions through verb handlers and timers. No object state is hardcoded in the engine.

**See:** [Object System (Layer 4)](#layer-4-object-system), [Layer 9: Consumables & Temporal Effects](#layer-9-consumables--temporal-effects)

### 2. Parser Pipeline (6-Tier Hierarchical Recovery)
Players type natural language commands. The parser has six tiers: politeness stripping, input normalization and verb dispatch, phrase matching, goal planning, a context window, and fuzzy object-name resolution. No tier calls a language model at runtime.

**See:** [Layer 2: Parser System](#layer-2-parser-system)

### 3. Engine Hooks (Event-Driven Extensibility)
Behaviour that reacts to game events (moving, taking, wearing) is declared by object and room metadata, not written into verb handlers. Hooks are about **what else happens when an event occurs**; an FSM is about **how one object changes state**. A hook can trigger a transition: passing through a draughty doorway can move a carried candle out of `lit`.

**See:** [Engine Hooks](#layer-35-engine-hooks-event-driven-extensibility), [event handler docs](engine/event-handlers/README.md)

### 4. JIT (Just-In-Time) Web Delivery
The browser build is delivered in three layers: (1) a bootstrapper, (2) the compressed engine, (3) individual metadata files fetched on demand as the player explores.

**See:** [JIT loader](web/jit-loader.md)

---

## Object System Principles

[Core Architecture Principles](meta/core-principles.md) defines the rules governing object behaviour:

| # | Principle |
|---|-----------|
| 0 | Objects are inanimate |
| 0.5 | Room `.lua` files use deep nesting |
| 1 | Code-derived mutable objects |
| 2 | Base objects → object instances |
| 3 | Objects have FSMs; instances know their state |
| 4 | Composite objects encapsulate inner objects |
| 5 | Multiple instances per base object, each with a unique identity |
| 6 | Objects exist in sensory space; state determines perception |
| 7 | Objects exist in spatial relationships |
| 8 | The engine executes metadata; objects declare behavior |
| 9 | Material consistency |

---

## The System Stack

### Layer 1: Engine Core

**Runtime:** Pure Lua with no external dependencies. It runs natively and, through Fengari, in the browser.
**Entry Point:** `src/main.lua`

Game state is held as Lua tables built from Lua source. Objects change either by FSM transition or by having their definition rewritten and hot-swapped.

**Core Files:**
- `src/engine/loop/init.lua`: main game loop (read line → parse → verb dispatch → tick)
- `src/engine/parser/`: parser modules (see [Layer 2](#layer-2-parser-system))
- `src/engine/verbs/`: verb handlers, grouped into modules by theme
- `src/engine/registry/init.lua`: object registry
- `src/engine/loader/init.lua`: sandboxed loading and template resolution
- `src/engine/containment/init.lua`: containment validation
- `src/engine/fsm/init.lua`: state transitions and timers
- `src/engine/mutation/init.lua`: code rewrite engine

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

A classic interactive-fiction split screen, in pure Lua with ANSI escape codes (`src/engine/ui/`):

- **Status bar** (top line): level, room and game time on the left; health (when injured) and stress on the right.
- **Output window:** all game output, with 500 lines of scrollback. `/up`, `/down` and `/bottom` scroll it.
- **Input line** (bottom): kept apart so that output never mixes with what the player is typing.

`src/engine/display.lua` wraps `print()` so that handlers print normally and the text is word-wrapped and routed to the output window. `--no-ui` (and `--headless`) select a plain line-based REPL for tests and piped input. The browser build has its own [web presentation](ui/web-presentation.md).

---

### Layer 2.75: Timed Events

A state can declare a timed event. When its delay expires, the object moves to the target state, and the matching `auto` transition supplies the message:

```lua
states = {
    lit = {
        casts_light = true,
        timed_events = {
            { event = "transition", delay = 7200, to_state = "spent" },  -- game seconds
        },
    },
},
transitions = {
    { from = "lit", to = "spent", trigger = "auto", condition = "timer_expired",
      message = "The candle flame gutters and dies." },
}
```

Recurring behaviour is a cycle of states: the wall clock moves through one state per hour, chiming on each transition. Messages appear whatever the player is doing, which makes the world feel alive.

---

### Layer 3: Verb Dispatch

Verb modules in `src/engine/verbs/` (sensory, movement, acquisition, containers, fire, crafting, combat, meta and others) register handlers into one table, called as `handler(context, noun)`.

**Generic handlers, object-owned state machines.** A handler has no special cases for wooden doors, drawers or trapdoors. Each object declares which transitions a verb may cause:

```lua
-- From a door portal object
states = {
    unbarred = { traversable = false },
    open     = { traversable = true },
},
transitions = {
    { from = "unbarred", to = "open", verb = "open", aliases = {"push"},
      message = "You push the door open." },
}
```

The `open` handler finds the object, looks for a transition from its current state for this verb, checks any requirement (such as `requires_tool`), applies it and prints its message. New object types therefore need no engine changes.

**Tool resolution:** when an action requires a capability, the engine searches what the player carries for an object whose `provides_tool` matches. The first match wins.

**Movement:** all movement verbs route through one `handle_movement` function, which resolves direction aliases and exit keywords, checks that the passage is traversable, runs hooks and changes the current room. See [player movement](player/player-movement.md).

---

### Layer 3.5: Engine Hooks (Event-Driven Extensibility)

Hooks let metadata add behaviour at defined points in the engine. They come in three forms:

| Form | Example | Supplied by metadata |
|------|---------|----------------------|
| Declarative effect | `on_traverse = { wind_effect = { ... } }` on a portal or exit | Data naming a registered effect type |
| Function callback | `on_pickup`, `on_wear`, `on_enter_room` | A function on the object or room |
| One-shot text | `event_output = { on_wear = "..." }` | A line printed the first time only |

For the declarative form, the engine supplies the code. `src/engine/traverse_effects/registry.lua` maps a type to a handler:

```lua
traverse_effects.register("wind_effect", wind_effect_handler)
```

When the player passes through, `wind_effect` finds carried flames named in `extinguishes`, moves them out of `lit` unless they are `wind_resistant`, and then the player arrives in the new room.

Puzzle designers can compose behaviour from these without touching engine code. See [hook forms and design rules](engine/event-handlers/about.md) and the [puzzle designer guide](engine/event-handlers/puzzle-designer-guide.md).

---

### Layer 2.5.5: Multi-Room System

The world has many rooms sharing one object registry.

- **Room definitions** live in `src/meta/worlds/<world>/rooms/`. The terminal build loads them all at startup; the web build fetches them on demand.
- **`context.rooms`** maps room id to room; **`context.current_room`** is where the player is.
- **Room contents:** `room.contents` lists the objects in the room.
- **Persistence within a session:** an object dropped in one room is still there when the player returns.
- **Ticking:** environmental checks (such as material thresholds) run for the current room and the player's hands. Running timers are global.

See [player movement](player/player-movement.md).

---

### Layer 4: Object System

One Lua file defines a logical object, including all its states and parts.

```lua
return {
    guid = "{...}",
    template = "small-item",        -- inherit defaults from a template
    id = "candle",
    name = "a tallow candle",
    keywords = {"candle", "tallow candle"},
    size = 1,
    weight = 1,
    on_feel = "A smooth wax cylinder.",

    initial_state = "unlit",
    _state = "unlit",
    states = {
        unlit = { casts_light = false },
        lit   = { casts_light = true, provides_tool = "fire_source" },
    },
    transitions = {
        { from = "unlit", to = "lit", verb = "light", requires_tool = "fire_source" },
    },
}
```

#### How objects change
- **FSM transition:** the object moves between declared states. A match goes `unlit → lit → spent`; a candle goes `unlit → lit → extinguished` (relightable) or `spent`.
- **Mutation:** the whole definition is replaced by another (`becomes = "bandage"`). The old object is removed from the registry and the new one takes its place and contents.

#### Composite objects
- **Single file:** `nightstand.lua` defines both the nightstand and its drawer.
- **Detachable parts:** a factory function creates the drawer as an independent object when pulled out.
- **State names** reflect which parts are present: `closed_with_drawer`, `closed_without_drawer`.
- **Reversibility** is a design choice per part.

#### Templates
Templates in `src/meta/templates/` (room, furniture, container, small-item, sheet, creature, portal, world) supply defaults. Inheritance is a single level: the object's own properties override the template's by deep merge.

---

### Layer 5: Containment System

Placing an item is validated in layers, after rejecting attempts to put an object inside itself:

1. **Container identity:** is the target a container, or does it have surfaces?
2. **Physical size:** is `item.size` within `max_item_size`?
3. **Capacity:** is there room, by total size (`capacity`) and by total weight (`weight_capacity`)?
4. **Category:** does the zone's `accept` / `reject` list allow the item's `categories`?

A container may expose several surfaces, each with its own limits:

```lua
surfaces = {
    top    = { capacity = 3, weight_capacity = 20, max_item_size = 3 },
    inside = { capacity = 5, weight_capacity = 15, max_item_size = 2, accessible = false },
}
```

See [containment constraints](engine/containment-constraints.md).

---

### Layer 6: Player Model

The player has two hands, worn items and learned skills. See:

- [player-model.md](player/player-model.md): inventory, hands, worn items, skills
- [player-movement.md](player/player-movement.md): movement verbs, exits, location
- [player-sensory.md](player/player-sensory.md): light and dark, vision blocking, senses

---

### Layer 7: World State & Time

**Game clock:**
- The game starts at 2 AM.
- One real second is 24 game seconds, so one game day takes one real hour. Sleeping adds to the clock.
- Daytime runs from 6 AM to 6 PM and drives the light calculation.

**Game state** is the set of live objects and rooms plus the player (hands, worn items, skills, injuries, location). Exits that open and lock are portal objects, so their state is object state. State lives in memory for the length of the session.

---

### Layer 8: Light & Dark System

Objects with `casts_light` emit light, and daylight can enter a room through openings. Darkness blocks LOOK and EXAMINE, while FEEL, SMELL and LISTEN still work. Worn items that block vision override the room's light, which creates puzzle elements. See [player-sensory.md](player/player-sensory.md).

---

### Layer 9: Consumables & Temporal Effects

**Time advances with input:**
- One line of input is one tick, run after all the commands on that line.
- Each tick advances timers by 360 game seconds. Sleeping advances them too.

**Match:** `unlit` → struck on the matchbox → `lit` for 30 game seconds (in practice, until the end of the tick) → `spent`.

**Candle:** `unlit` → `lit` with a fire source → burns for 7200 game seconds in total → `spent`. Putting it out moves it to `extinguished`, and `remaining_burn` keeps the unburnt time for relighting.

**Terminal states:** a spent object cannot return to an active state. This prevents infinite resources and makes light a thing to manage.

---

### Layer 10: Game Loop

**Each turn:**

```
1. [Input]    Read a line and split it into commands
2. [Parse]    For each command: preprocess to verb + noun
3. [Plan]     Run any prerequisite steps the goal planner returns
4. [Dispatch] Call the verb handler; unknown verbs go to phrase matching
5. [Execute]  The verb changes objects, checks conditions, prints output
6. [Tick]     After all commands: state machines, timers, fire, creatures, injuries
7. [Check]    If context.game_over, end the game
8. [Repeat]
```

**Context object (passed to all verbs):**
```lua
context = {
    player       = { ... },   -- player state
    registry     = { ... },   -- all live objects
    rooms        = { ... },   -- room id -> room
    current_room = { ... },   -- the room the player is in
    game_over    = false,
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
- Object transitions declare requirements such as `requires_tool`.
- Objects declare capabilities with `provides_tool`.
- The engine matches one to the other.
- Skills in `player.skills` gate some actions; sewing, for example, must be learned first.

### Parser + Verb
- The parser yields a verb and a noun string.
- The loop splits "with Y" and similar phrases off the noun and stores them on the context.
- Handlers resolve objects themselves.

### FSM + Mutation
- A transition changes an object's state within its definition.
- A mutation swaps in a different definition.
- Timed transitions fire in the tick, after verb execution.

### Container + Inventory
- Carried items occupy the two hand slots; containers in hand extend what can be carried.
- Worn items are tracked separately and do not take a hand.

### Light + Rendering
- Room descriptions depend on the light level.
- Sensory descriptions are gated by light.
- Vision-blocking wearables override light.

---

## Design Principles

1. **Code is state:** object definitions are mutable and authoritative.
2. **Capability matching:** tools provide capabilities and actions require them, so new tools work without engine changes.
3. **Layered containment:** systematic validation prevents "put the desk in the sack" nonsense.
4. **Event-driven time:** timers advance as the player acts, so matches burn urgently.
5. **Sensory over visual:** darkness forces FEEL, SMELL and LISTEN, which creates puzzle depth.
6. **Single-file composites:** all parts of an object live in one file, and state names reflect them.
7. **Six-tier parser:** deterministic parsing with no runtime language model; unmatched input gets a visible failure.
8. **LLM at build time:** content is generated when the game is built, so play costs no per-interaction tokens.

---

## Cross-References

- **Player system:** [player/](player/README.md)
- **Parser:** [parser docs](engine/parser/README.md), [command-variation-matrix.md](../design/command-variation-matrix.md)
- **Objects:** [fsm-object-lifecycle.md](../design/fsm-object-lifecycle.md), [composite-objects.md](../design/composite-objects.md)
- **Containers:** [containment-constraints.md](engine/containment-constraints.md)
- **Effects and materials:** [effects-pipeline.md](engine/effects-pipeline.md), [material-properties.md](engine/material-properties.md)
- **Creatures and combat:** [creature-system.md](engine/creature-system.md), [combat-fsm.md](combat/combat-fsm.md)
- **Sound:** [sound-system.md](engine/sound-system.md)
- **Wearables:** [wearable-system.md](../design/wearable-system.md)
- **Verbs:** [verb-system.md](../design/verb-system.md)
- **Tools:** [tool-objects.md](../design/tool-objects.md)
- **Skills:** [player-skills.md](../design/player-skills.md)
- **Rooms:** [dynamic-room-descriptions.md](rooms/dynamic-room-descriptions.md), [room-exits.md](rooms/room-exits.md), [spatial-system.md](../design/spatial-system.md)
- **Bug reporting:** [bug-reporting.md](bug-reporting.md)
- **Architecture decisions:** [architecture-decisions.md](engine/architecture-decisions.md)
