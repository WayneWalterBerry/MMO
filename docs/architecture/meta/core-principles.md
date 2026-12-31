# Core Architecture Principles

The foundational principles that govern how the object system works.

---

## Overview

These principles form the bedrock of the MMO architecture. They define how objects are created, stored, modified, perceived, and related to each other in the game world. Every design decision in the engine traces back to one or more of these principles.

World content lives under `src/meta/worlds/<world>/` (objects, creatures, rooms, injuries, levels). Templates live in `src/meta/templates/` and materials in `src/meta/materials/`.

## Table of Contents

0. [Objects Are Inanimate](#0-objects-are-inanimate)
0.5. [Room .lua Files Use Deep Nesting](#05-room-lua-files-use-deep-nesting)
1. [Code-Derived Mutable Objects](#1-code-derived-mutable-objects)
2. [Base Objects → Object Instances](#2-base-objects--object-instances)
3. [Objects Have FSM; Instances Know Their State](#3-objects-have-fsm-instances-know-their-state)
4. [Composite Objects Encapsulate Inner Objects](#4-composite-objects-encapsulate-inner-objects)
5. [Multiple Instances Per Base Object; Each Instance Has a Unique Identity](#5-multiple-instances-per-base-object-each-instance-has-a-unique-identity)
6. [Objects Exist in Sensory Space; State Determines Perception](#6-objects-exist-in-sensory-space-state-determines-perception)
7. [Objects Exist in Spatial Relationships](#7-objects-exist-in-spatial-relationships)
8. [The Engine Executes Metadata; Objects Declare Behavior](#8-the-engine-executes-metadata-objects-declare-behavior)
9. [Material Consistency](#9-material-consistency)

---

## 0. Objects Are Inanimate

**Objects are passive.** Furniture, tools, weapons, containers, consumables, and other environmental things respond to external actions but do not pursue goals. Living things opt in to agency by declaring `animate = true`; only those are driven by the creature engine.

### Why This Distinction Matters

Living creatures have different requirements than inanimate objects:

- **AI:** Creatures choose their own actions from drives and stimuli. Objects only react to verbs and timers.
- **Movement:** Creatures move between rooms through exits. Objects stay where they are put.
- **Persistent agency:** Creatures maintain internal drives (hunger, fear, curiosity). Objects reflect the state of the world (broken, lit, open, consumed).

Creatures are still Lua tables loaded by the same loader and stored in the same registry, so sensory properties, states, and materials work the same way. See [creatures.md](creatures.md).

### Design Consequence

When designing a game feature, ask: **"Is this alive?"** If yes, it is a creature (`template = "creature"`, in the world's `creatures/` folder). If no, it is an object.

**Examples:**
- A rat that scurries away is a **creature**.
- A rat trap is an **object**: it sits in space and has states (armed, sprung, empty).
- A candle is an **object**: it has states (lit, unlit, spent) and responds to player actions.
- A dead creature becomes an **object** again: it is reshaped in place into something portable or furniture-like.

---

## 0.5. Room .lua Files Use Deep Nesting

> **📖 Full reference:** [`deep-nesting-syntax.md`](deep-nesting-syntax.md) — Comprehensive syntax guide, copy-paste templates, anti-patterns, and engine integration details.

**Room .lua files describe the physical space through deeply nested object instances.** Objects are placed inline using relationship keys that describe how they sit in the room.

### The Nesting Pattern

Each room file has an `instances` list of top-level objects with nested children. Nesting occurs via four relationship keys:

| Key | Meaning | Relationship | Example |
|-----|---------|--------------|---------|
| `on_top` | Items sitting on a surface | Object rests on parent's `top` surface | Candle holder on nightstand |
| `contents` | Items inside a container | Object is inside parent's cavity | Matches in matchbox |
| `nested` | Objects in a physical slot | Object occupies a slot in the parent | Drawer in nightstand slot |
| `underneath` | Items under the parent | Object sits on parent's `underneath` surface | Brass key under rug |

### The Architectural Decision: Why Deep Nesting?

**The nesting IS the room's physical description.** By reading the Lua table's structure, you can visualize the room layout. This eliminates the need for separate room maps or spatial metadata — the code itself encodes topology.

**Example Room Structure:**
```lua
return {
    instances = {
        -- Nightstand: solid furniture with a drawer slot
        { id = "nightstand", type_id = "{guid-nightstand}",
            on_top = {
                { id = "candle-holder", type_id = "{guid-holder}",
                    contents = {
                        { id = "candle", type_id = "{guid-candle}" },
                    },
                },
                { id = "poison-bottle", type_id = "{guid-poison}" },
            },
            nested = {
                { id = "drawer", type_id = "{guid-drawer}",
                    contents = {
                        { id = "matchbox", type_id = "{guid-matchbox}",
                            contents = {
                                { id = "match-1", type_id = "{guid-match}" },
                                { id = "match-2", type_id = "{guid-match}" },
                            },
                        },
                    },
                },
            },
        },

        -- Rug: has an item hidden beneath it
        { id = "rug", type_id = "{guid-rug}",
            underneath = {
                { id = "brass-key", type_id = "{guid-key}" },
            },
        },
    },
}
```

### Key Rules

1. **The base object decides what can hold things:** Player `PUT` commands check the parent's definition (`surfaces`, or `container = true`), not the room file. A drawer is a container, so "put pin in drawer" works; a solid piece of furniture with no `inside` surface rejects "put X in Y".

2. **`nested` is for physical slots:** Use `nested` when an object occupies a discrete slot in the parent (a drawer in a nightstand), and `contents` when it lies loose inside a cavity (matches in a matchbox). At load time both place the child inside the parent.

3. **Each instance has identity:** Every nested object has:
   - `id` — unique across all loaded rooms
   - `type_id` — the GUID of its base object definition
   - `overrides` (optional) — properties merged over the base definition

4. **`underneath` items are out of reach until revealed:** The parent declares a `surfaces.underneath` zone, typically with `accessible = false`. Moving the parent makes the zone accessible and the items drop to the floor.

### Why This Pattern Matters

- **Self-Documenting:** The nested structure IS the room layout. Developers read the `.lua` file and visualize the scene.
- **Encapsulation:** Each container fully owns its contents; parent-child relationships are explicit.
- **Solves Surface Ambiguity:** Using `on_top`, `contents`, and `nested` explicitly clarifies how objects relate — no guessing.
- **Composable:** Furniture can be designed as templates and instantiated multiple times with nested variations.

### Instance vs. Template

**Base object (drawer.lua):**
```lua
return {
    guid = "{guid-drawer}",
    id = "drawer",
    name = "a small drawer",
    container = true,
    -- No contents here; contents vary per instance
}
```

**Room instance:**
```lua
{
    id = "drawer",
    type_id = "{guid-drawer}",  -- References drawer.lua
    contents = {  -- Room instance defines what's IN this drawer
        { id = "matchbox", type_id = "{guid-matchbox}" },
    },
}
```

The base object defines behavior; the room instance defines what it contains.

### Design Consequence

When building a room, ask:
- **Is this object on top of something?** Use `on_top`.
- **Is this object inside a container?** Use `contents`.
- **Is this object in a physical slot (drawer, cubby, pocket)?** Use `nested`.
- **Is this object hidden under something?** Use `underneath`.

A parent can use several keys at once; the nightstand above has both `on_top` and `nested` children.

---

## 1. Code-Derived Mutable Objects

This engine operates on a fundamental architectural principle: **all game objects are mutable Lua tables derived from immutable source code**. Understanding this principle is essential to understanding how the entire system works.

### The Pattern: Code → Live Instances → Mutations

#### Load Phase
At startup, the engine reads the world's object and creature `.lua` files. For each file (e.g., `objects/candle.lua`):

1. **Store as string:** The source code is kept in memory, keyed by object id
2. **Parse into table:** The source is run in a sandbox to produce a Lua table, and its template is resolved
3. **Instantiate:** Room instances are deep-copied from that base table and registered in the object registry

#### Runtime Mutation: Two Strategies

When the engine changes an object during gameplay, it employs two strategies:

**Strategy 1: Direct Table Mutation (FSM Transition)**  
For objects that declare `states` and `transitions`, the engine modifies the live table directly:
- Finds the transition that matches the current state and verb
- Applies the target state's properties, then the transition's `mutate` changes
- The registry entry is updated in place
- Example: Lighting a candle moves it from `unlit` to `lit`, which adds `provides_tool` and `casts_light`

**Strategy 2: Code Rewrite (`becomes` Mutation, D-14)**  
For transformations into a different object, the engine swaps in fresh code:

```lua
mutations = {
    ["break"] = { becomes = "mirror-broken", message = "..." },
}
```

- Retrieves the stored source for `mirror-broken`
- Parses it into a new table and resolves its template
- Carries over location and contents, then replaces the registry entry under the same id

### The Key Insight

The engine is **always operating on objects that originated as .lua code**. The .lua files are the **source of truth** for what objects ARE. At runtime:

- The engine creates **living instances** from those source definitions
- It **mutates these instances freely** — they're just Lua tables in memory
- The mutations are **code-semantics** (swapping properties, changing FSM state), not flag-setting
- Objects can transition, transform, break, burn, and be consumed — all through table mutation and definition swapping

This is **not a static data-driven system**. It's a **code-derived mutable world**: source code defines the template, the engine creates living instances, and mutations reshape those instances during gameplay.

### Ephemeral State: The Current Design

All object mutations exist **in-memory only**. Restarting the game:
- Loads fresh `.lua` files from disk
- Creates new live instances from source
- Player progress is lost (unless explicitly persisted)

**Objects are temporary instances derived from eternal source code.** When you quit, the world dissolves back to the source.

### Why This Matters

1. **Flexibility:** Objects can transition through arbitrary FSM states without engine code changes
2. **Composability:** Complex behavior (multi-part objects, conditional transitions) is data, not hard-coded
3. **Debuggability:** Object state is always just a Lua table; inspect it at any point
4. **Extensibility:** New object types are .lua files + registry entries; no engine modifications needed
5. **Determinism:** Mutations are reproducible; the same source + same game history = same world state

---

## 2. Base Objects → Object Instances

The game world architecture is built on a two-tier object model: **immutable base objects** that define identity and **mutable instances** that hold runtime state.

### Base Objects (The Authored Layer)

Base objects are immutable templates that exist in the **source code**. Each base object:

- **Is an authored artifact:** Designed by game developers, stored as `.lua` files in the world's `objects/` folder (and `creatures/` for animate beings)
- **Has a unique GUID:** Room instances reference it via `type_id`, and the web build fetches definitions by GUID
- **Defines identity:** Answers the question "what is this thing?" (e.g., "this is a candle")
- **Is NOT mutable at runtime:** The `.lua` file defines the permanent blueprint
- **Can inherit from a template:** `small-item` template → `candle` base object → `candle` instance

Example hierarchy:
```
Template (base): small-item
  ↓ (inherits from)
Base Object: candle
  ↓ (instance created at world load)
Instance: candle (live table in registry)
```

### Object Instances (The Runtime Layer)

Object instances are **created when the world loads** from the instance lists in every room. Each instance:

- **Inherits everything from its base object:** Properties, capabilities, states, transitions
- **IS mutable at runtime:** FSM state changes, property mutations, containment changes
- **Is a live Lua table in the registry:** A mutable data structure in memory
- **Is ephemeral:** Lives for the duration of the game session
- **Can share a base object with other instances:** The same `match` definition produces `match-1`, `match-2`, and so on

Example at runtime:
```lua
-- Two instances of one base object, with independent state
match_1 = { id = "match-1", type_id = "{guid-match}", _state = "lit" }
match_2 = { id = "match-2", type_id = "{guid-match}", _state = "unlit" }
```

### The Principle

**The game world is composed of object instances derived from immutable base objects.** Base objects define identity (what something IS); instances hold state (what's happening to it RIGHT NOW). Base objects are authored artifacts with GUIDs for distribution; instances are ephemeral runtime entities.

### Why This Matters

1. **Clean separation of concerns:** Base objects are "what exists"; instances are "what is"
2. **Scalability:** Many instances can derive from few base objects (efficient memory use)
3. **Distribution:** Base objects with GUIDs can be fetched over the web and cached
4. **Inheritance flexibility:** Templates reduce duplication (a "small-item" template is inherited by many base objects)
5. **Runtime mutation:** Instances can change freely without affecting the base object blueprint

---

## 3. Objects Have FSM; Instances Know Their State

Objects with behavior are **finite state machines (FSMs)**. Base objects define the FSM blueprint: states, transitions, sensory descriptions per state, and timed events. Object instances track the current state. The engine is a **generic FSM executor**: it reads the FSM metadata from objects and executes state transitions without any object-specific code.

### The FSM Architecture

#### Base Objects: The FSM Blueprint

A base object declares its whole FSM inline, in one file:

```lua
-- objects/candle.lua (abridged)
return {
    id = "candle",
    casts_light = false,

    initial_state = "unlit",
    _state = "unlit",

    states = {
        unlit = { description = "A stubby tallow candle...", casts_light = false },
        lit = {
            description = "A tallow candle burns with a steady yellow flame...",
            provides_tool = "fire_source",
            casts_light = true,
            timed_events = { { event = "transition", delay = 7200, to_state = "spent" } },
        },
        spent = { description = "Nothing but a black nub...", terminal = true },
    },

    transitions = {
        { from = "unlit", to = "lit", verb = "light", requires_tool = "fire_source",
          message = "The wick catches the flame..." },
        { from = "lit", to = "spent", trigger = "auto", condition = "timer_expired" },
    },
}
```

An FSM definition has:
- **States:** properties applied while in that state (name, description, sensory text, capabilities)
- **Transitions:** `from`, `to`, and the `verb` (or `trigger = "auto"`), with optional guards, `mutate` changes, and a `message`
- **Timed events:** `timed_events` on a state schedule an automatic transition

**The FSM is the authored, immutable part** — designed by game developers, stored in source code, and loaded once at startup.

#### Object Instances: The Needle on the Record

Each instance has a `_state` field tracking the current FSM state:

```lua
-- Before lighting:
instance_candle._state = "unlit"
instance_candle.casts_light = false

-- After the player lights the candle:
instance_candle._state = "lit"
-- Properties applied from the lit state:
instance_candle.provides_tool = "fire_source"
instance_candle.casts_light = true
```

On a transition the engine removes the old state's keys, applies the new state's keys, then applies the transition's `mutate` block. Base properties that no state defines persist untouched, as do location and contents.

**The instance is the "needle on the record"** — the FSM defines the grooves (possible states and transitions), and the instance tracks which groove the needle is in right now.

### The Engine as Generic FSM Executor

The engine does NOT contain special-case code for individual object types. Instead:

1. **Player acts:** Types a command (e.g., "light the candle")
2. **Handler dispatches:** Verb handler routes to the object
3. **Engine reads FSM metadata:** Finds a transition from the current state for that verb
4. **Engine checks prerequisites:** Confirms the player has a `fire_source` tool
5. **Engine executes transition:** `fsm.transition` applies the new state and restarts timers
6. **Engine narrates:** Prints the transition message

No special-case objects. A candle, a wall clock with 24 states, and a door all work identically from the engine's perspective.

**Example: the generic shape of a verb handler**

```lua
for _, t in ipairs(fsm.get_transitions(obj)) do
    if t.verb == "light" then
        -- check t.requires_tool against the player's tools, then:
        fsm.transition(registry, obj.id, t.to, context, "light")
        print(t.message)
    end
end
```

### State Determines Everything

Everything about an object in a given moment is determined by its current FSM state:

- **What the player sees:** `description` (per state)
- **What the player feels:** `on_feel` (per state)
- **What the player hears:** `on_listen` (per state)
- **Object capabilities:** `provides_tool`, `casts_light` (per state)
- **Available actions:** transitions whose `from` matches the current state
- **Automatic behavior:** `timed_events` (per state)

There are no flags like `is_lit = true` or `is_open = false`. **The entire object IS its current state.**

### Transitions: Verb-Driven and Timer-Driven

Transitions can be triggered two ways:

**Verb-driven:** Player action triggers a transition.
```lua
{ from = "unlit", to = "lit", verb = "light", requires_tool = "fire_source" }
-- Player types "light candle"
```

**Timer-driven:** A state's timer expires.
```lua
lit = { timed_events = { { event = "transition", delay = 30, to_state = "spent" } } }
-- with a matching transition:
{ from = "lit", to = "spent", trigger = "auto", condition = "timer_expired" }
```

Both use the same FSM mechanism. The engine is agnostic about whether a state change came from player action or an internal timer.

### Why This Matters

1. **Behavioral complexity without engine growth:** A candle that needs a flame to light, a match that burns out, a clock that chimes on the hour — all work without engine changes. The complexity is **data** (FSM metadata), not code.

2. **Composability:** Objects can have arbitrary state counts. A light switch has 2 states. A staircase might have 4 (normal, flooded, collapsed, under repair). A puzzle box might have 16. The engine treats them all identically.

3. **Debuggability:** At any moment, the truth about an object is in its `_state` field and the properties merged from that state's definition. No hidden flags or state variables. Inspect the registry to see the whole truth.

4. **Determinism:** The same sequence of player actions, starting from the same world state, always produces the same results — because transitions are purely state-driven, not probabilistic.

5. **Extensibility:** New object types are new `.lua` files with FSM definitions. Zero engine changes needed.

---

## 4. Composite Objects Encapsulate Inner Objects

Complex game objects often consist of multiple components: a poison bottle has a cork, a candle holder has a candle, a nightstand has a drawer. The architecture handles this through **composite objects**: a single `.lua` file that defines the outer object and its parts in a `parts` table. Parts are defined **inline and encapsulated** in the parent object's file.

### Encapsulation Pattern: One File, Multiple Objects

A composite object file contains:

1. **The outer object:** The main entity (e.g., `poison-bottle`)
2. **Part definitions:** Entries in `parts`, each with keywords, sensory text, and (if detachable) a `factory` function that builds the standalone object
3. **`detach_part` / `reattach_part` transitions:** The parent's state change when a part comes off or goes back

Example (abridged from `poison-bottle.lua`):

```lua
return {
    id = "poison-bottle",

    transitions = {
        { from = "sealed", to = "open", verb = "detach_part", part_id = "cork",
          message = "You twist and pull the cork free with a soft pop..." },
    },

    parts = {
        cork = {
            id = "poison-cork",
            detachable = true,
            keywords = {"cork", "cork stopper", "stopper"},
            name = "a cork stopper",
            on_feel = "Cork -- rough, slightly compressed, light as air.",
            detach_verbs = {"pull", "remove", "uncork"},
            factory = function(parent)
                return { id = "poison-cork", name = "a cork stopper", --[[ ... ]] }
            end,
        },

        label = { id = "poison-label", detachable = false, readable = true },
    },
}
```

Non-detachable parts (the label) stay part of the parent but can be referred to by their own keywords.

### Inner Objects Become Independent on Detachment

When a part is detached (e.g., the player removes the cork), the engine:

1. **Calls the part's `factory`** to build a new table
2. **Registers it as a live instance** under its own id
3. **Places it in the current room**
4. **Applies the parent's `detach_part` transition**, so the parent's state reflects the missing part

The new object is a full object, a standalone entity no longer "part of" the parent.

### Parts vs. Contents

`parts` describes things built into an object. Things that are merely *placed in* a container, such as matches in a matchbox, are not parts: they are separate base objects nested under the container in the room file.

### Examples

- **`poison-bottle.lua`** → `cork` (removable)
- **`candle-holder.lua`** → `candle` (removable, reattachable)
- **`nightstand.lua`** → `drawer` (removable, reattachable)

### Why This Matters

1. **Authoring clarity:** Complex objects are designed in one place. The bottle and its cork live in `poison-bottle.lua`.
2. **Composability:** Multi-part objects don't require special cases. Generic detach and reattach logic reads the metadata.
3. **State encapsulation:** The detached part's mutable state is tracked independently.
4. **Design ergonomics:** Developers think in terms of whole objects, not distributed ID references.

---

## 5. Multiple Instances Per Base Object; Each Instance Has a Unique Identity

The world often contains **many objects of the same type with independent state**. A matchbox holds seven matches, all instances of the `match` base object. A hallway has two torches and three portraits. The architecture handles this through **instance multiplicity**: one base object definition spawns many runtime instances, each with its own identity, FSM state, mutation history, and timers.

### The Problem: Multiple Identical Objects with Different States

Consider a matchbox. Without instancing:

- **Approach A:** Create separate base objects `match-1.lua`, `match-2.lua`, ... — duplicate definitions, not scalable.
- **Approach B:** Hard-code matchbox contents in object metadata — lacks flexibility, matches can't move independently, no true FSM state per match.

**Neither works.** One `match.lua` definition has to produce many independent instances, each trackable and mutable.

### The Solution: Instance Ids + Base GUIDs

The room file lists each instance with its own `id` and the base object's GUID as `type_id`:

```lua
{ id = "matchbox", type_id = "{guid-matchbox}",
    contents = {
        { id = "match-1", type_id = "{guid-match}" },
        { id = "match-2", type_id = "{guid-match}" },
        { id = "match-3", type_id = "{guid-match}" },
    },
}
```

At load time the engine deep-copies the base object for each entry and registers it under the instance `id`.

### Instance Id vs Base Object GUID

**Base object GUID (`guid` in the object file, `type_id` on instances):** identifies the definition. Used to resolve room instances and to fetch definitions over the web.

**Instance `id`:** identifies one object at runtime. The registry is keyed by it, containment lists hold it, and it stays the same when the object is mutated. Ids must be unique across the loaded world. Objects created during play (spawns, detached parts) get a numeric suffix if the id is taken.

### Player-Facing Disambiguation

When several objects match a noun, the parser uses state and adjectives ("lit match") and recent context, and asks "Which do you mean: ...?" when it cannot choose.

### Independent State & Timers

Each instance maintains its own mutable state. Lighting `match-3` does **not** affect `match-4`, and FSM timers are tracked per instance id, so each burns down independently.

### Why This Matters

1. **Scalability:** A container can hold 1, 7, or 100 matches — all instances of the same base object. The engine scales linearly.
2. **Memory efficiency:** One `match.lua` definition serves many instances. No code duplication.
3. **State independence:** Each match's FSM state, timers, and properties are independent. Lighting one doesn't burn all.
4. **Player agency:** Players can pick individual matches, move them between containers, light some and leave others. The engine tracks every instance.
5. **Design flexibility:** Containers (bags, boxes, quivers, chests) are generic. The instancing system handles any multiplicity.
6. **Debugging clarity:** Every instance has its own id, so logs name the exact object that changed.

---

## 6. Objects Exist in Sensory Space; State Determines Perception

Every object in the world is **perceivable through multiple senses**. When the player interacts with an object, the engine answers with **what you perceive given this sense and this object's current state.** The fundamental insight is that **FSM state drives sensory output**: the same candle returns different descriptions when lit and unlit, across sight, touch, sound, and smell.

### The Multi-Sensory Model

The engine supports five perception senses, each reading the object's current properties:

- **LOOK / EXAMINE** — Visual description (needs light)
- **FEEL** — Tactile description; the primary sense in darkness, so every object declares `on_feel`
- **SMELL** — What odor this emits
- **LISTEN** — What sound this makes
- **TASTE** — What flavor this is (and whether tasting is dangerous)

There is no hard-coded "fire smells" logic. The candle's `lit` state **declares** its smell.

### State-Driven Sensory Descriptions

Each FSM state can override sensory descriptions. The candle shows this:

```lua
states = {
    unlit = {
        on_feel = "A smooth wax cylinder, slightly greasy. It tapers to a blackened wick at the top.",
        on_smell = "Faintly waxy -- old tallow and a memory of smoke.",
        on_listen = "Silent. Wax and wick.",
    },
    lit = {
        on_feel = "Warm wax, softening near the flame. Careful -- it's hot.",
        on_smell = "Burning wick and melting tallow. Thin smoke curls upward, acrid and animal.",
        on_listen = "A gentle crackling, and the soft hiss of melting wax.",
        room_presence = "A candle burns with a warm amber glow.",
    },
    spent = {
        on_feel = "A hard nub of carbon in a pool of hardened wax. Dead.",
        on_smell = "The ghost of burnt tallow. Nothing more.",
    },
}
```

When the player types "feel candle" while the candle is `lit`, they get the `lit` text. After it burns out, the same command returns the `spent` text.

### How Overrides Layer

1. **Base object sensory data** (defaults, defined on the object)
2. **State-specific sensory data** (override while that state is current)
3. **Environmental conditions** (darkness blocks sight)

### No Hardcoded Perception; No Object-Specific Code

The engine contains **no object-specific perception logic**. Nothing in it says "fire smells like smoke" or "bells make sound." Each handler is generic: it reads `description`, `on_feel`, `on_smell`, `on_listen`, or `on_taste` from the object and displays it. Sensory fields can also be functions of the object, so a lantern's `on_feel` can describe its fuel level.

Each object **owns** its sensory descriptions in its `.lua` metadata, so new sensory behavior requires no engine changes.

### Environmental Conditions & Sensory Filters

Darkness acts as a **sensory filter**, not an object property: it blocks sight but not touch, smell, hearing, or taste. The filter is applied during verb handling: LOOK checks the room's light level first, and a lit candle (`casts_light = true`) raises it. The candle has no "brightness seen by the player" logic of its own.

### Linking to Principle #3: State Determines Everything

This principle makes explicit what Principle #3 implies: **An object's FSM state determines not just its behavior, but also how it is perceived.**

- Principle #3 says: "State determines behavior (transitions, timers, capabilities)."
- Principle #6 says: "State also determines sensory output (description, feel, smell, listen)."

The two principles are unified under a single truth: **The world is not static. Objects transform, and perception transforms with them.**

### Why This Matters

1. **Multi-sensory engagement:** Players don't just see the world; they feel, smell, hear, and (occasionally) taste it.
2. **Playable in the dark:** Non-visual senses carry the game when there is no light.
3. **Immersion:** A candle doesn't look lit while feeling cold. All senses reflect the current state.
4. **Designer freedom:** Content creators edit object metadata, not engine code.
5. **Composability:** State-driven and function-valued descriptions enable context-aware messaging.

---

## 7. Objects Exist in Spatial Relationships

Objects don't just exist in a room — **they exist relative to other objects**. A bed sits ON a rug. A rug COVERS a trap door. A candle holder sits ON a nightstand. A match is INSIDE a matchbox. These relationships are **first-class metadata**, not hardcoded puzzle logic.

### The Spatial Graph Model

The game world is not a flat list of objects. It's a **spatial graph** where each object may declare its position relative to other objects. The engine reads these relationships to determine:

- **Visibility:** Is an object perceivable? (A trap door under a rug is hidden)
- **Accessibility:** Can an object be interacted with? (A closed drawer's contents are inaccessible)
- **Movement consequences:** When you push or move an object, what's revealed or blocked?

Relationships are declared in object metadata:

```lua
-- bed.lua (abridged)
{ id = "bed", movable = true, resting_on = "rug" }

-- rug.lua (abridged)
{
    id = "rug",
    movable = true,
    covering = {"bedroom-cellar-trapdoor-down"},
    surfaces = {
        underneath = { capacity = 3, accessible = false, contents = {} },
    },
}
```

### Spatial Relationships as Metadata, Not Code

The engine does **not hardcode** "beds go on rugs" or "rugs cover trap doors." Instead:

- Each object **declares** its spatial position in `.lua` metadata
- Relationship fields: `resting_on`, `covering`, `surfaces`
- The engine reads these declarations and enforces the spatial graph
- No engine code changes are needed to create new spatial scenarios

### Engine Traversal: Graph Resolution

When a player moves an object, the engine resolves the graph:

1. **Blocked?** If another object in the room is `resting_on` the target and hasn't been moved, the move is refused.
2. **Move:** The object is marked moved, its `resting_on` link is cleared, and its move message prints.
3. **Reveal:** The `underneath` surface becomes accessible and its items drop to the floor; each object in `covering` leaves its hidden state.

See [spatial-relationships.md](spatial-relationships.md).

### Surfaces as Typed Containers

Objects can have **multiple surfaces**, each with distinct properties:

```lua
surfaces = {
    top    = { capacity = 3, weight_capacity = 10, accessible = true,  contents = {} },
    inside = { capacity = 5, weight_capacity = 15, accessible = false, contents = {} },
}
```

- **`top` surface:** Items can be placed and taken freely.
- **`inside` surface:** Locked until `accessible = true`, typically set by an `open` state.
- Each surface has independent capacity, weight limits, and item size restrictions.

### Movement Verbs Interact with Spatial Position

Verbs like PUSH, PULL, MOVE, SHIFT, and LIFT manipulate spatial relationships:

- **PUSH BED:** The bed moves off the rug.
- **MOVE RUG:** Refused while the bed still rests on it. Afterwards the trap door is uncovered.

### Example: The Bedroom Puzzle

1. Player enters the bedroom → sees a bed and a rug
2. "PUSH BED" → the bed moves off the rug
3. "MOVE RUG" → the rug moves, revealing the brass key and the trap door
4. "OPEN TRAP DOOR" → opens the way to the cellar

Each step is driven by spatial metadata, not hardcoded puzzle logic. The engine doesn't know about a "bedroom puzzle"; it knows about spatial relationships.

### Why This Matters

1. **Compositional puzzle design:** Complex environments are built by declaring spatial relationships. No engine code per puzzle.
2. **Visibility is spatial:** What can be perceived follows from where things are.
3. **Player agency:** Moving objects has **causal effects** on the world. It reshapes accessibility.
4. **Scalability:** Any object can participate. A book on a shelf, a ring in a chest, a portrait on a wall — all follow the same model.
5. **Debuggability:** Spatial relationships are traceable. "Why can't I reach the trap door?" → "It's covered by the rug."

---

## 8. The Engine Executes Metadata; Objects Declare Behavior

The engine is a **generic state machine executor** with zero knowledge of specific object types. It does not know what a candle is, what burning means, or why a door locks. Its sole job is to read FSM metadata from object tables and execute the declared transitions, mutations, guards, and timers.

**All behavior lives in the object .lua files.** Objects declare:
- **States** with sensory properties (what the object looks like, smells like, feels like in each state)
- **Transitions** with triggers, guards, and messages (how and when state changes occur)
- **Mutations** on transitions (what properties change when a transition fires — weight, keywords, capabilities, any arbitrary property)
- **Timed events** (automatic state changes driven by elapsed time)

**The engine's contract:**
1. Load object metadata as Lua tables
2. Execute FSM transitions when triggered (apply state, apply mutations, fire callbacks)
3. Tick timers and fire auto-transitions when they expire
4. Never contain object-specific logic — no `if obj.id == "candle"` in engine code

**FSM transitions can mutate ANY property on an object instance.** Through the `mutate` field, transitions declare arbitrary property changes: direct values (`weight = 0.5`), computed values (`weight = function(cur) return cur - 0.05 end`), and list operations (`keywords = { add = "stub", remove = "tall" }`). The engine applies these generically without understanding what the properties mean.

### Why This Matters

This is the Dwarf Fortress lesson: the simulation engine operates on **property bags**, not on named object types. Dwarf Fortress doesn't have special "dwarf code" or "door code" — it has material properties, physical simulation rules, and data-driven definitions. Our engine follows the same pattern: a generic FSM executor operating on metadata-rich object tables.

This principle is the architectural complement to Principle 1 (Code-Derived Mutable Objects) and Principle 3 (Objects Have FSM). Where Principle 1 says objects are mutable tables, and Principle 3 says objects carry FSM blueprints, **Principle 8 says the engine is the generic machine that executes those blueprints without understanding them.**

### Design Consequences

1. **New object types require zero engine changes** — add a .lua file, done
2. **New property types require zero engine changes** — the `mutate` applicator is property-agnostic
3. **Object complexity is bounded by metadata expressiveness**, not by engine code
4. **Testing is data-driven** — verify transitions produce correct state, not that engine "understands" objects
5. **The engine can be reasoned about independently of any specific game content**

### Academic & Industry Lineage

- **Harel Statecharts (1987):** Hierarchical state machines with orthogonal regions — our FSM model is a flat specialization of this
- **Entity-Component-System (ECS):** Components are data bags; systems are generic processors. Our objects are entities with inline component data; the FSM engine is the system.
- **Dwarf Fortress (2006–present):** Property-bag material/object system where the simulation engine has no concept of named object types — it operates on physical properties. This is our direct architectural reference model (D-DF-ARCHITECTURE).

---

## 9. Material Consistency

**Every object MUST derive its physical behavior from a material in the material registry.** Objects do not hard-code fragility, flammability, or hardness. Instead, they declare a `material` property that names a registry entry, and the engine reads physical properties from that definition at runtime.

### The Material Registry

Each material is one file in `src/meta/materials/`. `src/engine/materials/init.lua` loads them all into the registry, keyed by name:

```lua
-- src/meta/materials/wood.lua
return {
    guid = "{...}",
    name = "wood",
    density = 600,
    melting_point = nil,
    ignition_point = 300,
    hardness = 4,
    flexibility = 0.2,
    absorbency = 0.3,
    opacity = 1.0,
    flammability = 0.5,
    conductivity = 0.0,
    fragility = 0.2,
    value = 3,
}
```

Each material defines:
- **density** — mass per volume (kg/m³)
- **melting_point / ignition_point** — temperature thresholds for physical transitions
- **hardness** — resistance to deformation (Mohs-inspired scale)
- **flexibility** — ability to bend without breaking (0.0–1.0)
- **absorbency** — capacity to absorb liquids (0.0–1.0)
- **opacity** — light transmission (0.0 = transparent, 1.0 = opaque)
- **flammability** — propensity to burn (0.0–1.0)
- **conductivity** — heat/electricity transfer (0.0–1.0)
- **fragility** — likelihood to break under impact (0.0–1.0)
- **value** — economic multiplier for crafting/commerce

### Object → Material Binding

Objects declare their material in the base object definition:

```lua
return {
    id = "candle",
    material = "wax",   -- Binds this object to wax properties
    name = "a tallow candle",
}
```

### Runtime Property Resolution

When the engine needs a physical property (e.g., "will this break?"), it:

1. **Looks up the object's material:** `obj.material`
2. **Fetches the material:** `materials.get(obj.material)`
3. **Uses the property** in generic gameplay logic

```lua
local mat = obj.material and materials.get(obj.material)
local flammability = mat and mat.flammability or 0
if obj.flammable or flammability >= BURN_THRESHOLD then
    -- can be burned
end
```

Material properties drive burning and fire spread, breakage on impact, armor protection, and combat damage. Size and weight are authored on each object.

### The Exception: Instance Overrides

A room instance can pick a different material, or set object-level flags, through `overrides`:

```lua
{ id = "candle-special", type_id = "{guid-candle}",
  overrides = { material = "tallow" } }
```

Overrides should be rare and purposeful.

### Why This Matters

1. **Consistency:** Two objects of the same material behave the same way. No balance tweaks hidden in code.
2. **Content-driven:** Adding or adjusting a material is a data change, not an engine change.
3. **Scalability:** New object types inherit physical behavior from their material automatically. 50 wooden objects don't need 50 fragility definitions.
4. **Debuggability:** "Why does this burn?" → Look up the material, check flammability.
5. **Simulation integrity:** The whole game world operates under consistent physical rules.
6. **Reusability:** Many object types share one material (e.g., "wood" applies to chairs, doors, arrows, bows).

### Design Consequences

1. **Material declaration is mandatory** for every object.
2. **The material must exist in the registry.**
3. **Material properties are defined once:** individual objects don't redefine them.
4. **Override-driven tuning:** If an instance needs different behavior, override it in data, not code.

---
