# Injury System

Injuries are player state: an array, `player.injuries`, of injury instances. Each injury type is a data file describing states, sensory text, damage and healing, in the style of object FSMs. The engine (`src/engine/injuries/`) runs them without type-specific code.

---

## Files

```
src/meta/worlds/<world>/injuries/<type>.lua     -- definitions, one per type
src/engine/injuries/init.lua                    -- inflict, tick, health, stress
src/engine/injuries/cure.lua                    -- healing and treatment
```

Definitions are loaded on first use and cached. Injury types are specific (`poisoned-nightshade`, `spider-venom`) rather than generic ("poison"), which is what makes specific remedies possible.

See [injury-template-example.md](injury-template-example.md) for the file format.

---

## Injury Instance

```lua
{
    id = "poisoned-nightshade-1",     -- unique instance ID
    type = "poisoned-nightshade",     -- definition ID
    _state = "active",
    source = "nightshade-berry",      -- what caused it
    location = "left arm",            -- body area, if any
    turns_active = 3,                 -- turns in the current state
    damage = 34,                      -- total damage caused
    damage_per_tick = 8,
    treatment = nil,                  -- set while a treatment is applied
}
```

The definition is not copied into the instance; states and transitions are looked up by `type` and `_state`.

---

## Damage Types

| `damage_type` | Behavior |
|---|---|
| `one_time` | Damage is set at infliction |
| `over_time` | `damage_per_tick` accumulates each turn |
| `degenerative` | `damage_per_tick` grows by `increment` each turn, capped at `max_damage` |

---

## Infliction

`injuries.inflict(player, type, source, location, override_damage)` creates an instance from the definition, applies the self-infliction ceiling (see [health.md](health.md)) and prints `on_inflict.message` with `{location}` and `{source}` filled in.

Injuries arrive from weapons, self-harm verbs, traps, food and drink, creature attacks and the `inflict_injury` effect.

---

## Ticking

After each command (and on each tick of sleep or unconsciousness):

1. For every non-terminal injury: count the turn, add `damage_per_tick`, apply degenerative growth, and apply `auto_heal_turns`.
2. For `disease`-category injuries: count down the time left in the current state and follow the matching `auto` transition.
3. Remove injuries in terminal states, emitting a `death_message` from `fatal` states.
4. Check derived health.

One turn is 360 game seconds. A state's time limit comes from `duration` (turns) or its first `timed_events` delay (seconds).

Diseases may declare `hidden_until_state`: the injury stays unnoticed (no messages, not listed) until it reaches that state.

Multiple injuries tick independently and their damage adds up.

---

## Injury-Specific Healing

A healing object names the injury types it cures, and the injury definition lists the objects that work on it and the states they work from:

| Healing object | Treats |
|---|---|
| `bandage` | `bleeding`, `minor-cut` |
| `nightshade-antidote` | `poisoned-nightshade` |
| `antidote-vial` | `spider-venom` |
| `healing-poultice` | `bleeding`, `crushing-wound`, `minor-cut` |

```lua
-- injury definition
healing_interactions = {
    ["bandage"] = {
        transitions_to = "treated",
        from_states = { "active", "worsened" },
    },
}
```

```lua
-- object: single-use healing on a verb
on_drink = {
    cures = "poisoned-nightshade",
    transition_to = "neutralized",   -- omit to remove the injury outright
    consumable = true,
}
```

`curable_in` on a definition limits healing to certain states, so a disease can pass the point where a remedy helps.

### Treatments that stay on the wound

A reusable treatment such as a bandage declares a `cures` list and an FSM. `apply bandage to left arm` chooses the injury (see [injury-targeting.md](injury-targeting.md)), binds the two together and stops the damage. `remove bandage` unbinds them; the wound resumes and the bandage is soiled until washed.

---

## Restrictions

A state can declare `restricts` (for example `eat`, `drink`, `climb`). The engine merges restrictions across injuries; eating and drinking honor them (rabies brings hydrophobia).

---

## Stress

Psychological stress is tracked separately as points (`player.stress`) accumulated from trauma triggers. Thresholds in the world's `stress.lua` define levels whose effects weaken attacks, bias toward fleeing and may cause stumbling. Resting in a safe room relieves it.

---

## Inspecting Injuries

The `injuries`, `wounds`, `health` and `injury` verbs list visible injuries by state name and location, mark treated ones, show stress and report health.

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-INJURY001 | Injuries are data-defined FSMs | New injury types need no engine change |
| D-INJURY002 | Three damage types | One-time, sustained and accelerating harm cover gameplay needs |
| D-INJURY003 | Healing matches specific types | Forces the right remedy; supports puzzles |
| D-INJURY005 | Multiple simultaneous injuries | Compound wounds create urgency and resource pressure |
| D-INJURY007 | Each injury carries `damage` | Health follows from the wounds |
| D-INJURY008 | Both sides declare healing | Object and injury must agree |
| D-INJURY009 | Injury types are specific | `poisoned-nightshade`, not `poisoned` |

---

## Related

- [health.md](health.md)
- [inventory.md](inventory.md)
- [Object Core Principles](../meta/core-principles.md)
