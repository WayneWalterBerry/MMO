# Creature Death: In-Place Reshape

When a creature dies, the same instance becomes a corpse: an inanimate object that can be examined, carried (if small), cooked, butchered, and left to rot.

## Design Goals

1. **Code mutation is state change (D-14):** the thing in the registry stops being a creature and becomes a different kind of object.
2. **Identity is preserved:** same table, same GUID.
3. **No engine knowledge:** sensory text, portability, food, container and spoilage behavior are all declared by the creature.
4. **Optional:** a creature without `death_state` is not reshaped.

## Reshape Versus Mutation

| | `mutation.mutate()` | Reshape |
|--|---------------------|---------|
| Source of the new form | A different definition file | The `death_state` block in the creature's own file |
| Effect on the instance | Registry entry replaced | Same table rewritten in place |
| Used for | Transformations into another object | A lifecycle change of one entity |

A corpse is tied to the creature's biology, so the living and dead forms live in one file.

## What Happens

`death.handle_creature_death(creature, context, room)` in `src/engine/creatures/death.lua`:

1. **Reshape.** `reshape_instance` switches `template`; overwrites name, description, keywords, `room_presence`, sensory text and physical properties; applies `food`, `crafting`, `container` and the spoilage FSM; marks the instance neither `animate` nor `alive`; and removes creature-only data (behavior, drives, reactions, movement, awareness, health, body tree, combat).
2. **Byproducts** listed in `byproducts` are placed on the floor.
3. **Inventory** is dropped ([creature inventory](creature-inventory.md)).
4. **Loot** is rolled and placed ([loot tables](loot-tables.md)).
5. `reshape_narration`, if present, is printed after the combat text.
6. A player who witnesses the death gains stress.

## The `death_state` Block

```lua
death_state = {
    template = "small-item",              -- "furniture" for large creatures

    name = "a dead rat",
    description = "A dead rat...",
    keywords = { "rat", "dead rat", "corpse" },
    room_presence = "A dead rat lies crumpled on the floor.",

    portable = true,
    size = "tiny",                        -- kept from the living form if omitted
    weight = 0.3,

    on_feel = "Cooling fur over a limp body.",
    on_smell = "Blood and musk.",
    on_listen = "Nothing.",
    on_taste = "Fur and blood.",

    food = { category = "meat", raw = true, edible = false, cookable = true },
    crafting = { cook = { becomes = "cooked-rat-meat", requires_tool = "fire_source" } },
    container = { capacity = 1 },

    initial_state = "fresh",
    states = {
        fresh = {
            description = "A freshly killed rat...",
            timed_events = { { delay = 3600, event = "timer_expired", to_state = "bloated" } },
        },
        bloated = { food = { cookable = false }, ... },
        rotten  = { food = { cookable = false, edible = false }, ... },
        bones   = { ... },
    },
    transitions = {
        { from = "fresh", to = "bloated", trigger = "auto", condition = "timer_expired" },
        -- ...
    },

    reshape_narration = "...",            -- optional
    byproducts = { "..." },               -- optional object IDs
    butchery_products = { ... },          -- optional, see butchery
}
```

Every `death_state` needs a template, name, description, keywords, `room_presence` and the sensory properties, `on_feel` above all: it is how the corpse is found in the dark.

## Size Decides the Template

Small creatures (rat, cat, bat, spider) become `small-item` corpses the player can pick up. A wolf becomes `furniture`: too big to carry, it stays where it fell and is processed by [butchery](butchery-system.md).

## Spoilage

Dead things decay: `fresh → bloated → rotten → bones`. Each state overrides sensory text and food properties, and timed events drive the transitions, so a corpse changes with game time whether or not the player is watching. Delays are declared per creature, in game seconds.
