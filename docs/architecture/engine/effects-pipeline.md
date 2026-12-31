# Effects Pipeline

The effects pipeline (`src/engine/effects.lua`) is the single route by which objects *do things to the player or the world*: injure, narrate, change status, alter an object, play a sound.

## Idea

Three responsibilities are kept apart:

- The **object** declares *what* happens.
- The **engine** decides *when*, at its [event hooks](event-hooks.md).
- The **effect processor** decides *how*, by dispatching to subsystems.

```
OBJECT   "Drinking me inflicts poisoned-nightshade, damage 10"
ENGINE   "A drink transition just fired and carries an effect"
PIPELINE "inflict_injury → injury system"
```

A new dangerous object therefore needs no verb-handler changes (Principle 8, D-EFFECTS-PIPELINE). Without this separation every verb would have to know what words like "poison" mean, and tasting and drinking the same liquid could behave differently.

## Declaring Effects

A single effect:

```lua
effect = {
    type = "inflict_injury",
    injury_type = "poisoned-nightshade",
    source = "poison-bottle",
    damage = 10,
    message = "A bitter, almost sweet taste burns down your throat.",
},
```

Several, processed in order:

```lua
pipeline_effects = {
    { type = "inflict_injury", injury_type = "poisoned-nightshade", damage = 10 },
    { type = "mutate", target = "self", field = "is_consumable", value = false },
},
```

A bare string (`"poison"`, `"cut"`, `"burn"`, `"bruise"`, `"nausea"`) is shorthand that `normalize()` expands to a default table.

Where an effect hangs decides when it fires:

| Field | On | Fired by |
|-------|----|----------|
| `effect`, `pipeline_effects` | A transition | The verb performing it (trap and FSM verbs prefer `pipeline_effects`; drink reads `effect`) |
| `on_taste_effect` | Object or state | Taste |
| `effects` | A `food` block | Eat |
| `pipeline_effects` | A weapon's `on_stab` / `on_cut` profile | Self-inflicted injury, scaled by body area |

Objects using the structured style mark themselves `effects_pipeline = true`.

## Built-in Types

| Type | Does | Main fields |
|------|------|-------------|
| `inflict_injury` | Applies an [injury](../player/injuries.md); may knock out or kill | `injury_type`, `damage`, `location`, `causes_unconsciousness` |
| `heal` | Reduces injury damage | `amount`, `nutrition` |
| `add_status` / `remove_status` | Sets or clears a player status | `status`, `duration`, `severity` |
| `mutate` | Sets a field on an object | `target` (`"self"` or ID), `field`, `value` |
| `narrate` | Prints text | `message` |
| `play_sound` | Sends to the [sound system](sound-system.md) | `key` or `filename` |

Any effect may carry a `message`. One marked `loud = true` also emits a `loud_noise` [stimulus](stimulus-system.md).

New types are added with `effects.register(type, handler)`; no existing code changes.

## Processing

```
declaration → normalize → for each effect:
    before interceptors (may return "cancel")
    handler for effect.type
    after interceptors
    loud? → stimulus
```

`effects.process(raw, ctx)` returns whether any handler ran. The context supplies `player`, `registry`, `source`, `source_id`, and receives `game_over`.

## Interceptors

`effects.add_interceptor("before" | "after", fn)` adds cross-cutting behavior without touching handlers or objects. A `before` interceptor can modify an effect or cancel it; an `after` interceptor reacts to it. The idea comes from the before/after rules of Inform and TADS. Protection is the natural example: [armor](armor-system.md) is written as a `before` interceptor that reduces injury damage according to material.

## API

`register`, `unregister`, `has_handler`, `normalize`, `process`, `add_interceptor`, `clear_interceptors`.
