# Engine Event Hooks

Engine hooks are the points where a game event (moving, taking, wearing, using) lets object or room metadata add behaviour beyond the action itself.

## Why "hooks"

| Name | Why not |
|------|---------|
| Verb handlers | Many hooks follow verbs, but others follow engine events such as arriving in a room or an FSM transition |
| Event handlers | Too generic: it collides with FSM callbacks and timers |
| **Engine hooks** | They live in the engine and hook into defined points; the `on_` prefix carries the idea |

## Hooks and FSM

| | Hooks | FSM |
|---|-------|-----|
| Concern | What else happens when an event occurs | How one object changes state |
| Declared as | `on_*` fields on objects, rooms and exits | `states` and `transitions` on objects |
| Relationship | A hook may trigger a transition | A transition may run its own `on_transition` callback |

For the wind draft: `up` → `on_traverse` → `wind_effect` finds the carried candle → FSM moves it out of `lit` → the new state casts no light.

## Three forms

### 1. Declarative effects: `on_traverse`

Data naming a registered effect type, with parameters. The engine supplies the code. Declared on a portal object or a room exit, and run after the passage check succeeds, before the player moves.

```lua
on_traverse = {
    wind_effect = {
        extinguishes = { "candle" },
        message_extinguish = "A gust snuffs your candle!",
    },
}
```

The flat form `{ type = "wind_effect", ... }` is equivalent.

`src/engine/traverse_effects/registry.lua` holds the registry:

| Function | Purpose |
|----------|---------|
| `register(type, fn)` | Add a handler `fn(effect, ctx)` |
| `process(exit, ctx)` | Normalise `exit.on_traverse` and run its handler |

An unregistered type does nothing. Handlers are in `traverse_effects/effects.lua`; the one built in is [`wind_effect`](wind_effect.md).

`on_taste_effect` is also declarative: its value goes to the [effects pipeline](../effects-pipeline.md).

### 2. Function callbacks

A field holding a function, run after the action succeeds.

| Field | Declared on | Fires when |
|-------|-------------|------------|
| `on_pickup(obj, ctx)` | Object | Taken |
| `on_drop(obj, ctx)` | Object | Dropped |
| `on_wear(obj, ctx)` | Object | Put on |
| `on_remove_worn(obj, ctx)` | Object | Taken off |
| `on_open(obj, ctx)`, `on_close(obj, ctx)` | Object | Opened, closed |
| `on_eat(obj, ctx)`, `on_drink(obj, ctx)` | Object | Eaten, drunk |
| `on_use(obj, ctx)` | Object | Used |
| `on_exit_room(room, ctx)` | Room | Player leaves |
| `on_enter_room(room, ctx)` | Room | Player arrives |
| `on_transition(obj, ctx)` | FSM transition | The transition is applied |

A room's `on_enter(room)` is different: it returns the text printed on arrival through a portal.

### 3. One-shot text: `event_output`

A table of lines keyed by event. The engine prints a line the first time the event fires, then removes it.

```lua
event_output = {
    on_wear = "The cloak settles on your shoulders, smelling of old smoke.",
}
```

Keys: `on_take`, `on_drop`, `on_wear`, `on_remove_worn`, `on_open`, `on_close`, `on_eat`, `on_drink`, `on_use`, `on_enter_room`, `on_exit_room`.

## Design rules

1. Objects declare behaviour; the engine has no object-specific hook code.
2. Hooks run synchronously and return.
3. Timing is fixed: `on_traverse` and `on_exit_room` see the old room, `on_enter_room` the new one.
4. Objects own their properties. The wind asks each object whether it is `wind_resistant` rather than listing resistant objects.
