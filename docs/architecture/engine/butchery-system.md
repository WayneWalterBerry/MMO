# Butchery System

Butchery turns a large corpse into portable resources: meat, bone and hide.

## Why It Exists

A large creature reshapes into a `furniture`-template corpse when it dies (see [creature death reshape](creature-death-reshape.md)). It is too bulky to carry or cook. Without a way to break it down, it would be a dead end. Small creatures become small items and can be cooked whole, so they need no butchering.

## Flow

```
"butcher wolf"
  → find a visible target
  → it must be dead and declare death_state.butchery_products
  → find a tool providing the required capability (inventory first, then visible)
  → print narration.start
  → advance game time by 5 minutes and tick FSMs
  → create the products on the room floor
  → remove the corpse if removes_corpse is set
  → print narration.complete
```

The verb is `butcher`, with `carve`, `skin`, `fillet`, `dissect` and `gut` as aliases (`src/engine/verbs/butchery.lua`).

## Metadata

The creature declares everything about the outcome:

```lua
death_state = {
    template = "furniture",
    portable = false,
    -- ...
    butchery_products = {
        requires_tool = "butchering",
        duration = "5 minutes",
        products = {
            { id = "wolf-meat", quantity = 3 },
            { id = "wolf-bone", quantity = 2 },
            { id = "wolf-hide", quantity = 1 },
        },
        narration = {
            start = "You begin carving the wolf carcass...",
            complete = "You finish butchering the wolf...",
        },
        removes_corpse = true,
    },
}
```

| Field | Meaning |
|-------|---------|
| `requires_tool` | Capability a tool must list in `provides_tool` |
| `duration` | Descriptive; the handler advances a fixed five minutes |
| `products` | `{ id, quantity }` entries; each `id` names an object definition |
| `narration` | `start` and `complete` text |
| `removes_corpse` | Whether the corpse disappears afterwards |

Each product is loaded from its object source, resolved against its template and registered with a unique ID (`wolf-meat`, `wolf-meat-2`, ...). From then on it is an ordinary object: the meat can be cooked like any other food.

Butchering also adds witnessed-gore stress to the player.

## Design Rationale

- **Capability, not object:** the handler asks for a `butchering` tool, not a particular knife, so new tools need no verb changes. A player holding an ordinary blade is told it is not suited to the job.
- **Time cost:** butchery is real work. Candles keep burning and food keeps spoiling while the player does it.
- **Metadata-driven:** the engine knows nothing about wolves. A new butcherable creature is a `butchery_products` block and its product files (Principle 8).
