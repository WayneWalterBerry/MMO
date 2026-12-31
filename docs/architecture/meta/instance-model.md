# Instance Model Architecture

## Overview

The MMO engine separates **base classes** (object definitions identified by GUID) from **instances** (entries that live inside room definitions). The **room** is the uber-container — it declares all its instances as a nested tree.

## Base Classes

Base classes live in a world's `objects/` and `creatures/` folders (`src/meta/worlds/{world}/`) and build on `src/meta/templates/*.lua`. Each has a stable `guid` that never changes.

```lua
-- src/meta/worlds/manor/objects/candle.lua (abridged base class)
return {
    guid = "{992df7f3-1b8e-4164-939a-3415f8f6ffe3}",
    template = "small-item",
    id = "candle",
    name = "a tallow candle",
    description = "A stubby tallow candle...",
    weight = 1,
    initial_state = "unlit",
    states = { ... },
    transitions = { ... },
}
```

**Rules:**
- Base classes are **never modified at runtime**; instances are copies
- They define defaults: name, description, sensory text, weight, categories, surfaces, states, mutations
- Mutation variants (e.g., a whole vs broken mirror) are **different base classes** with different GUIDs
- Templates (furniture, small-item, container, sheet, portal, creature, room) provide shared defaults that base classes inherit via the `template` field
- At load time, templates are resolved into base classes so base classes are fully materialized

## Instances

Instances are defined inside room files. Each references a `type_id` (the GUID of the base class) and can carry sparse `overrides` for properties that differ from the base. The `type` field is a human-readable name for the base class — it exists purely for readability and is not used by the engine. Where an instance sits is expressed by [nesting](deep-nesting-syntax.md).

```lua
-- Inside a room definition
instances = {
    { id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
        on_top = {
            { id = "candle",        type = "Candle",        type_id = "992df7f3-..." },
            { id = "poison-bottle", type = "Poison Bottle", type_id = "a1043287-...",
              overrides = {
                  description = "A cracked bottle with a faded label.",
              },
            },
        },
    },
}
```

**Instance fields:**
- `id` — unique across the world, used as the registry key
- `type` — human-readable name of the base class (for code readability, not used by the engine)
- `type_id` — which base class this instance is built from
- `on_top` / `contents` / `nested` / `underneath` — child instances
- `overrides` — optional sparse table of properties that differ from the base

**At runtime, instances are resolved:** the base class is deep-copied, overrides are applied on top, and the result is registered in the engine's object registry.

## Override Resolution

When resolving an instance, properties are merged in this order (last wins):

```
Template defaults  →  Base class definition  →  Instance overrides
     (lowest priority)                              (highest priority)
```

The `resolve_instance()` function in `src/engine/loader/init.lua` handles this:
1. Look up base class by GUID
2. Deep-merge base with instance overrides (instance wins for any key it defines)
3. Strip `guid` (it belongs to the base, not the instance)
4. Set `id` and `type_id` on the resolved object
5. Clear `contents` and surface `contents` arrays (rebuilt from the instance tree)

## Room as Uber-Container

The room definition contains:
- Room properties (name, description, exits, callbacks)
- An `instances` tree — the inventory of every object the room starts with

```lua
return {
    guid = "44ea2c40-e898-47a6-bb9d-77e5f49b3ba0",
    template = "room",
    id = "start-room",
    name = "The Bedroom",
    description = "...",
    instances = { ... },   -- ALL objects in this room
    exits = { ... },
    on_enter = function(self) ... end,
}
```

The room's `contents` array (used by the engine at runtime) is **not** stored in the room definition — it's rebuilt at load time from the instance tree.

## Containment Model

At load time `loader.flatten_instances()` walks the tree and gives each instance a `location`:

| Nesting | Flattened location | Placed in |
|---|---|---|
| Top level of `instances` | `"room"` | `room.contents` |
| `on_top` | `"parent.top"` | `parent.surfaces.top.contents` |
| `underneath` | `"parent.underneath"` | `parent.surfaces.underneath.contents` |
| `contents`, `nested` | `"parent"` | `parent.surfaces.inside.contents`, or `parent.contents` if there is no inside surface |

The runtime `obj.location` is the **parent ID** (e.g., "nightstand" for the candle, "matchbox" for match-1), or the room ID for top-level objects.

## Mutation in the Instance Model

Mutations change the **instance**, never the base class:

| Action | What changes |
|---|---|
| FSM transition (light a match) | Properties of the live instance table |
| Code mutation (break a mirror) | The registry entry is replaced by a new object built from the target definition's source |
| Consumed object | Instance removed from its container and the registry |

The mutation engine (`src/engine/mutation/init.lua`) performs the source-code hot-swap under the same instance ID, preserving location and surface contents. See [core-principles.md](core-principles.md).

## Loading Pipeline

```
1. Load templates         → templates table (by id)
2. Load base classes      → resolve templates → base_classes table (by GUID)
                          → object_sources table (by id, for mutation)
3. Load rooms             → resolve room template
4. Resolve instances      → flatten tree, then deep_merge(base, overrides) → register
5. Build containment      → parse locations → populate contents arrays
6. Game ready             → all objects in registry, containment tree built
```

## Key Design Rules

- **GUIDs are stable** — once assigned to a base class file, never changed
- **Base classes are immutable** — the canonical definition of each object type
- **Instances hold all mutable state** — location, properties, contents
- **Room declares the instances** — a base class like a wooden chair is reused across rooms; only the instance entries differ
- **Registry indexes by instance ID** — not by GUID (multiple instances can share a base GUID)

