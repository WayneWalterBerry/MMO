# wind_effect

A draft in a passage blows out flames the player carries. It is an `on_traverse` effect: it runs before the player moves, so the destination is rendered with the resulting light.

## Metadata

```lua
on_traverse = {
    wind_effect = {
        extinguishes = { "candle" },
        message_extinguish = "A gust snuffs your candle!",
        message_spared = "Your lantern flame holds steady.",
        description = "A cold draft rushes up the stairway.",
    },
}
```

| Field | Required | Meaning |
|-------|----------|---------|
| `extinguishes` | Yes | Object ids or keywords the wind can put out |
| `description` | No | Printed first, when the wind put out or spared something |
| `message_extinguish` | No | Printed when a flame goes out; defaults to "The draft snuffs out your flame!" |
| `message_spared` | No | Printed when a flame survives and none goes out |

## Behaviour

For each carried object in the `lit` state:

| Object | Result |
|--------|--------|
| Listed, without `wind_resistant` | FSM transition to `extinguished`, or else to `unlit` |
| Listed, with `wind_resistant = true` | Spared |
| Not listed, with `wind_resistant = true` | Counts as spared |
| Anything else | Unaffected |

If nothing is lit, nothing is printed.

## Object requirements

The object needs a `lit` state and a transition out of it:

```lua
keywords = { "candle" },
_state = "lit",
states = {
    lit          = { casts_light = true },
    extinguished = { casts_light = false },
},
transitions = {
    { from = "lit", to = "extinguished", verb = "extinguish" },
},
```

## Design use

The wind gates progress on which light the player carries: a candle dies on the stairway, a lantern behind glass does not. The same mechanic suits mountain passes, shafts and doorways onto bad weather.

## Related

- [Engine hooks](about.md)
- [FSM object lifecycle](../../../design/fsm-object-lifecycle.md)
- [Core principles](../../meta/core-principles.md)
- [Puzzle designs](../../../design/puzzles/)
