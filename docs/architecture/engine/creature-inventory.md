# Creature Inventory

A creature can carry and wear objects. When it dies, they end up on the floor as ordinary objects.

## Metadata

```lua
inventory = {
    hands = {},                -- at most two items
    worn = {                   -- one item per slot
        head = nil, torso = nil, arms = nil, legs = nil, feet = nil,
    },
    carried = {},              -- loose items
},
```

Entries are object GUIDs. All three keys are optional, and a creature without `inventory` carries nothing.

Inventory suits *specific* possessions: this guard carries this key. For random spoils that differ from kill to kill, use a [loot table](loot-tables.md).

## Death Drop

After the creature [reshapes into a corpse](creature-death-reshape.md), `drop_on_death` (`src/engine/creatures/inventory.lua`):

1. Collects the GUIDs from `hands`, `worn` and `carried`.
2. Resolves each to a registered object, or instantiates it from the loaded definitions.
3. Places it on the room floor.
4. Clears the creature's inventory.

Dropped items are independent objects: they can be examined, taken and used like anything else. They are not inside the corpse. A corpse's `container` capacity (from `death_state`) is a separate space, handled by the ordinary [containment rules](containment-constraints.md) with no creature-specific logic.

## Validation

`inventory.validate(creature, registry)` checks declarations:

| Code | Rule |
|------|------|
| INV-01 | No more than two items in `hands` |
| INV-02 | `worn` uses only `head`, `torso`, `arms`, `legs`, `feet` |
| INV-03 | Every reference resolves in the registry |
