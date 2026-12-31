# Loot Tables

A loot table describes what a creature *might* leave behind, so that two deaths of the same kind of creature need not yield the same things. It complements [creature inventory](creature-inventory.md), which lists specific possessions.

## Metadata

```lua
loot_table = {
    always = {                                    -- every time
        { template = "gnawed-bone" },             -- quantity defaults to 1
    },
    on_death = {                                  -- pick exactly one, by weight
        { item = { template = "silver-coin" }, weight = 20 },
        { item = { template = "torn-cloth" },  weight = 30 },
        { item = nil,                          weight = 50 },  -- nothing
    },
    variable = {                                  -- random quantity; 0 means none
        { template = "copper-coin", min = 0, max = 3 },
    },
    conditional = {                               -- keyed by kill method
        fire_kill   = { { template = "charred-hide" } },
        poison_kill = { { template = "tainted-meat" } },
    },
},
```

All four sections are optional. `template` names an object definition.

Weights are relative and need not total 100: weights 1, 2 and 7 give 10%, 20% and 70%. Conditional entries apply only when the death context carries a matching `kill_method`.

## Flow

```
creature dies
  → reshape into a corpse
  → roll_loot_table(creature, death_context)  → list of { template, quantity }
  → instantiate_drops(drops, room, context)   → objects on the room floor
```

Each drop is a fresh copy of its definition with a unique ID. Loot lands on the floor, visible at once, with no "search the corpse" step. The engine is `src/engine/creatures/loot.lua`.

Rolling is separate from instantiating, so the probability logic can be tested on its own; seeding `math.randomseed` makes a sequence reproducible.

## Validation

Meta-lint (`scripts/meta-lint/`) checks tables before they ship:

| Rule | Checks |
|------|--------|
| LOOT-001 | Sections are well-formed |
| LOOT-002 | `on_death` weights are positive |
| LOOT-003 | Every referenced object exists |
| LOOT-004 | `variable` ranges satisfy 0 ≤ `min` ≤ `max` |
| LOOT-005 | `always` entries name a template, without duplicates |

## Why Metadata

The engine has no knowledge of any creature's loot (Principle 8). Designers tune drops by editing the creature file.
