# Containment Constraints

Containment rules decide whether one object may be placed in or on another.

## The Problem

Classic interactive fiction limits containers by weight and bulk. That is necessary but not sufficient:

| Attempt | Why it fails | Do size limits catch it? |
|---------|--------------|--------------------------|
| Put desk in sack | The desk is too big | Yes |
| Put desk in elephant | An elephant is not a container | No |

The second failure is categorical, not dimensional. So the first question is whether the target can hold anything at all; only then does physical compatibility matter. The player should hear "that is not a container", never "too big", which would imply that something smaller would work.

All checks are deterministic, offline table lookups. Judgment about what an object is happens when it is authored, never while the player is acting.

## Four Layers

`containment.can_contain(item, container, surface_name, registry)` returns `true`, or `false` with a player-facing reason. It has no side effects.

| Layer | Question | Fields |
|-------|----------|--------|
| 1. Identity | Is the target a container? | `container = true`, or a `surfaces` table |
| 2. Size | Does the item fit at all? | `item.size` ≤ `max_item_size` |
| 3. Capacity | Is there room, by size and by weight? | `capacity`, `weight_capacity` |
| 4. Category | Is this kind of item allowed? | `item.categories` against `reject`, then `accept` |

Before layer 1, an object is refused as its own container.

- **Size** is a number. Tiers are deliberately coarse: quick to author and easy to reason about. An item without a size counts as 1.
- **Capacity** is measured in the same size units, so one vase takes more room than one coin. Counting items would let a coin fill a sack.
- **Weight** measures strength rather than space: a shelf may have room for a stone block and still not bear it.
- **Categories** let a container be selective (a bookshelf that accepts only books). They are checked only for items that declare `categories`.

## Simple Containers

```lua
return {
    id = "sack",
    size = 2,
    container = true,
    capacity = 4,
    weight_capacity = 10,
    max_item_size = 2,
    contents = {},
}
```

The `container` template supplies defaults for size, capacity and weight capacity.

## Surfaces

Real objects have several storage zones. A nightstand has a top; a bed has a top and a space underneath. `surfaces` gives one object several zones, each with its own limits and contents:

```lua
surfaces = {
    top        = { capacity = 4, max_item_size = 2, contents = {} },
    underneath = { capacity = 4, max_item_size = 3, contents = {} },
},
```

- An object with surfaces is a container by definition.
- A placement names a surface; each zone is validated independently.
- A zone with `accessible = false` refuses placement (a closed compartment), as does a root container with that flag. FSM states can change it.

Without surfaces, a designer would need separate "top of desk" and "inside of desk" objects. With them, the desk stays one thing with internal structure. Room descriptions show only top-level objects; what is on or under something is found by investigating it, one layer at a time. See [dynamic room descriptions](../rooms/dynamic-room-descriptions.md).

## Flow

```
"put coin in sack"
  → resolve both nouns
  → containment.can_contain(coin, sack, surface, registry)
       false → print the reason; nothing changes
       true  → append the item ID to the zone's contents and set its location
```

Validation and movement are separate. The validator is a pure module in `src/engine/containment/`, usable by any verb that moves objects and testable without a parser. Placing something changes what a container holds, not what it is, so no code mutation occurs. Mutation, in turn, knows nothing about containment rules; it only preserves contents when it swaps a definition.

Each placement is validated against the direct container only. A coin in a sack in a drawer is checked coin-to-sack, then sack-to-drawer.
