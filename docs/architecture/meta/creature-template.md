# Creature Template Architecture

## Overview

The **creature template** (`src/meta/templates/creature.lua`) is the base for animate beings — animals and monsters. Creatures are objects with the `animate = true` flag, which enrolls them in the engine's **creature tick**.

Unlike inanimate objects, which respond only to player actions, creatures have:

- **Autonomous behavior** — they act each turn based on drives and behavior metadata
- **Reactions** — they respond to stimuli such as the player entering or a loud noise
- **Agency** — decisions come from metadata-driven utility scoring

This is the opt-in exception to "objects are inanimate": an object participates in autonomous simulation only if it declares `animate = true`.

---

## Template Inheritance

```
creature (base template)     ← defaults for every creature
  ├── rat                    ← overrides behavior, sensory text, size
  ├── cat                    ← different behavior and drives
  └── wolf                   ← territorial, pack animal, higher aggression
```

A creature definition declares `template = "creature"` and lives in `src/meta/worlds/{world}/creatures/` (for example `src/meta/worlds/manor/creatures/rat.lua`). Rooms place creatures the same way they place objects, with an instance that references the creature's GUID:

```lua
{ id = "cellar-rat", type_id = "{071e73f6-535e-42cb-b981-ebf85c27356f}" },
```

---

## Template Fields

Every creature defines or inherits these fields:

| Field | Type | Default | Notes |
|-------|------|---------|-------|
| `animate` | boolean | `true` | Enables creature tick participation |
| `on_feel` | string | `"Warm, alive."` | Primary sense in darkness |
| `on_smell` | string | `"An animal smell."` | Always available |
| `on_listen` | string | `"Quiet breathing."` | Always available |
| `initial_state` / `_state` | string | `"alive-idle"` | Starting and current FSM state |
| `states` | table | four base states | FSM state definitions |
| `behavior` | table | see below | Action-selection metadata |
| `drives` | table | `{}` | Internal motivations |
| `reactions` | table | `{}` | Stimulus responses |
| `movement` | table | see below | Locomotion metadata |
| `awareness` | table | see below | Perception metadata |
| `health` / `max_health` | number | `10` | Hit points |
| `alive` | boolean | `true` | Set to `false` on death |
| `size` | string | `"small"` | `tiny`, `small`, `medium`, `large` |
| `weight` | number | `1.0` | Containment weight |
| `material` | string | `"flesh"` | Physical material |
| `portable` | boolean | `false` | Living creatures are not carried |
| `categories` | table | `{"creature"}` | Category queries |

Creature definitions commonly add `body_tree`, `combat`, `loot_table`, `respawn`, `death_state`, and `sounds`. See [creature-combat-integration.md](creature-combat-integration.md).

---

## FSM States

| State | Meaning |
|-------|---------|
| `alive-idle` | Resting, alert |
| `alive-wander` | Moving around |
| `alive-flee` | Escaping a threat |
| `dead` | Lifeless; `animate = false` |

These four come from the template. Creatures add their own states, such as `alive-patrol` and `alive-aggressive` (wolf), `alive-web-building` (spider), `alive-hunt` (cat), or `alive-roosting` and `alive-flying` (bat).

### State Definition Structure

```lua
states = {
    ["alive-idle"] = {
        description = "A brown rat sits hunched near the baseboard, grooming itself.",
        room_presence = "A rat crouches in the shadows near the wall.",
        on_listen = "Quiet chittering.",
    },
    dead = {
        description = "A dead rat lies on its side, legs splayed.",
        room_presence = "A dead rat lies crumpled on the floor.",
        animate = false,
        portable = true,
        on_feel = "Cooling fur over a limp body.",
    },
},
```

- `description` — shown when the player examines the creature
- `room_presence` — shown in room descriptions, and used as arrival text when a wandering creature enters the player's room
- `on_listen` — emitted when the creature vocalizes

### State Changes

The creature engine sets `_state` directly as it executes actions (`alive-idle`, `alive-wander`, `alive-flee`, `alive-hunt`, `alive-aggressive`, `alive-patrol`, `alive-cornered`), and death sets `dead`. Creature definitions also declare a `transitions` table that records the intended state graph, using the verbs `_tick` (autonomous) and `_damage` (health):

```lua
transitions = {
    { from = "alive-idle",   to = "alive-wander", verb = "_tick", condition = "wander_roll" },
    { from = "alive-wander", to = "alive-idle",   verb = "_tick", condition = "settle_roll" },
    { from = "*",            to = "dead",         verb = "_damage", condition = "health_zero" },
},
```

---

## Behavior Metadata

```lua
behavior = {
    aggression = 5,         -- 0 = passive, 100 = very aggressive
    flee_threshold = 30,    -- flee becomes an option when fear >= this
    wander_chance = 40,     -- weights the wander score
    territorial = false,    -- enables territory logic
    territory = nil,        -- room ID the creature defends
    prey = nil,             -- ids it attacks, e.g. {"rat"} or {"player"}
},
```

Other behavior keys enable specific capabilities: `pack_animal`, `ambush`, `web_ambush`, `creates_object`, `patrol_rooms`, and `intrusion_escalation`. Keys such as `default`, `settle_chance`, `nocturnal`, and `home_room` are descriptive.

Each tick the engine scores the available actions (`idle`, `wander`, `flee`, `vocalize`, `attack`, `create_object`, `call_pack`), adds random jitter, and executes the highest. See [creature-behavior-engine.md](creature-behavior-engine.md) for the formulas.

---

## Drives System

Drives are numeric values that bias action selection. Each tick the engine adds `decay_rate` to `value` and clamps it to `[min or 0, max or 100]`; a positive rate grows the drive, a negative rate calms it.

```lua
drives = {
    hunger = {
        value = 50,
        decay_rate = 2,          -- grows each tick
        max = 100,
        satisfy_threshold = 80,  -- at or above this, the creature seeks bait
    },
    fear = {
        value = 0,
        decay_rate = -10,        -- calms each tick
        max = 100,
        min = 0,
    },
    curiosity = {
        value = 30,
        decay_rate = 1,
        max = 60,
    },
},
```

---

## Reactions System

Reactions map stimuli to a fear change and narration. They are data, not code.

| Stimulus | When emitted |
|----------|--------------|
| `player_enters` | Player moves into a room |
| `player_attacks` | Player attacks a creature |
| `loud_noise` | Loud effect or combat |
| `light_change` | A state change toggles a light source |
| `creature_attacked` | A creature attacks another |
| `creature_died` | A creature is killed |
| `creature_fled` | A creature breaks off a fight with the player |
| `pack_call` | A pack animal howls |

```lua
reactions = {
    player_enters = {
        action = "evaluate",    -- descriptive
        fear_delta = 35,        -- added to drives.fear
        message = "A rat freezes, beady eyes fixed on you.",
    },
},
```

The engine applies `fear_delta` and prints `message`. A creature in the stimulus room gets the full delta and message; one room away it gets half the delta and no message. Territorial creatures also read `reactions.intrusion_warning.message` when warning an intruder.

---

## Movement

```lua
movement = {
    speed = 1,
    can_open_doors = false,
    can_climb = false,
    size_limit = nil,
},
```

`can_open_doors` lets a creature pass closed doors and non-traversable portals. Rooms containing an object with `obstacle.blocks_npc_movement` cannot be entered. A creature moves at most one room per action; `speed`, `can_climb`, and `size_limit` are descriptive.

---

## Awareness

```lua
awareness = {
    sight_range = 1,
    sound_range = 2,
    smell_range = 1,
},
```

These values describe a creature's senses. Stimulus delivery uses a fixed radius: the same room or an adjacent room.

---

## Health and Mortality

Combat damage reduces `health`. At zero the creature is dead: `_state = "dead"`, `animate = false`, `alive = false`, and it leaves the creature tick. A creature with a `death_state` is reshaped in place into a corpse object; `death_state.portable` decides whether the player can pick it up.

---

## Sensory Properties

```lua
on_feel = "Coarse, greasy fur over a warm, squirming body.",
on_smell = "Musty rodent — damp fur and old nesting material.",
on_listen = "Skittering claws on stone.",
on_taste = "You'd have to catch it first.",
```

- `on_feel` is mandatory — the primary sense when there is no light
- `on_smell` and `on_listen` have template defaults; creatures override them
- `on_taste` is optional
- Sensory text can be overridden per FSM state and in `death_state`

---

## Example: Rat Creature

A trimmed version of the rat definition:

```lua
return {
    guid = "{071e73f6-535e-42cb-b981-ebf85c27356f}",
    template = "creature",
    id = "rat",
    name = "a brown rat",
    keywords = {"rat", "rodent", "vermin"},
    description = "A plump brown rat with matted fur and a long, naked tail.",

    size = "tiny",
    weight = 0.3,
    animate = true,

    on_feel = "Coarse, greasy fur over a warm, squirming body.",
    on_smell = "Musty rodent — damp fur and old nesting material.",
    on_listen = "Skittering claws on stone.",

    initial_state = "alive-idle",
    _state = "alive-idle",
    states = {
        ["alive-idle"] = {
            description = "A brown rat sits hunched near the baseboard.",
            room_presence = "A rat crouches in the shadows near the wall.",
        },
        ["alive-wander"] = {
            description = "A brown rat scurries across the floor.",
            room_presence = "A rat scurries along the baseboard.",
        },
        ["alive-flee"] = {
            description = "The rat is a blur of brown fur.",
            room_presence = "A panicked rat zigzags across the floor.",
        },
        dead = {
            description = "A dead rat lies on its side.",
            animate = false,
            portable = true,
        },
    },

    behavior = { aggression = 5, flee_threshold = 30, wander_chance = 40 },

    drives = {
        hunger = { value = 50, decay_rate = 2, max = 100 },
        fear = { value = 0, decay_rate = -10, max = 100, min = 0 },
    },

    reactions = {
        player_attacks = {
            fear_delta = 80,
            message = "The rat squeals and bolts!",
        },
    },

    movement = { can_open_doors = false },

    health = 5,
    max_health = 5,

    death_state = {
        template = "small-item",
        name = "a dead rat",
        description = "A dead rat lies on its side, legs splayed stiffly.",
        keywords = {"dead rat", "rat corpse", "rat"},
        room_presence = "A dead rat lies crumpled on the floor.",
        portable = true,
        on_feel = "Cooling fur over a limp body.",
    },
}
```

---

## See Also

- [Core Principles](core-principles.md) (Principles 0 and 8)
- [NPC System Design](../../design/creatures/npc-system.md) (player-facing reference)
- [FSM Lifecycle](../../design/fsm-object-lifecycle.md)
- [Instance Model](instance-model.md)
- [Creature Loading](creature-loading.md)
