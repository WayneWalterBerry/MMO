# Event Hooks

Hooks are the moments at which the engine lets an object or room respond. The object declares behavior; the engine decides when to run it (Principle 8). Effects raised at these moments go through the [effects pipeline](effects-pipeline.md).

Hooks come in two flavors: **data** (an effect table or a line of text) and **callbacks** (a function). Data is preferred; callbacks cover what data cannot express.

## Object Callbacks

Signature `(obj, ctx)`, run after the action succeeds.

| Hook | Fires when the object is |
|------|--------------------------|
| `on_pickup` | Taken |
| `on_drop` | Dropped |
| `on_eat`, `on_drink` | Consumed |
| `on_wear`, `on_remove_worn` | Put on, taken off |
| `on_open`, `on_close` | Opened or closed (after the FSM transition) |
| `on_use` | Used with the generic `use` verb |

## Room Hooks

`on_exit_room(room, ctx)` and `on_enter_room(room, ctx)` bracket every move. The order is:

```
traverse effects → on_exit_room → player moves → on_enter_room → arrival text
```

Room [ambient sound](sound-system.md) stops and starts around the same steps, and `player_enters` is emitted as a [stimulus](stimulus-system.md).

## One-Shot Text: `event_output`

For flavor that should happen once, no function is needed:

```lua
event_output = {
    on_wear = "The pot rings faintly as it settles on your head.",
},
```

The engine prints the line after the event, then removes it. Keys match the object and room hooks above, with `on_take` for picking up.

## Traverse Effects

Passages can act on whoever goes through them. An exit or portal declares `on_traverse`, and `src/engine/traverse_effects/` dispatches by type through a registry:

```lua
on_traverse = {
    wind_effect = {
        extinguishes = { "candle" },
        message_extinguish = "A cold draught snuffs your candle flame.",
        message_spared = "Your lantern flame shivers but holds.",
    },
},
```

`wind_effect` puts out matching lit items the player carries, unless they are `wind_resistant`. New types are added with `register(type, handler)`.

## FSM Callbacks

The [state machine](../../design/fsm-object-lifecycle.md) offers its own hooks:

- **`on_tick(obj)`** on a state runs each turn. It may return a warning, or a trigger that matches an automatic transition.
- **`on_transition(obj, ctx)`** on a transition runs as it fires.

## Senses

Each sense has a property (`on_feel`, `on_smell`, `on_listen`, `on_taste`, and `on_look`) that states can override. `on_look(obj, registry)` returns the text to show. Tasting is also where `on_taste_effect` fires, which makes curiosity dangerous.

## Breaking on Impact

Dropping is where [material properties](material-properties.md) take over: a sufficiently fragile object dropped on a sufficiently hard floor shatters, running its `mutations.shatter` narration and spawning the debris. No callback is needed.
