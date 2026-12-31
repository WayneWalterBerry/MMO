# Puzzle Designer Guide: Engine Event Handlers

Hooks are engine mechanics that you switch on from room and object metadata. [about.md](about.md) lists them all.

## Choosing a hook

| Puzzle need | Use |
|-------------|-----|
| A passage that affects what the player carries | `on_traverse` with [`wind_effect`](wind_effect.md) |
| A line of flavour the first time something happens | `event_output` |
| A side effect when an item is taken, worn or used, or a room is entered | A function callback such as `on_pickup` or `on_enter_room` |
| An object that changes over time or in response to verbs | [FSM](../../../design/fsm-object-lifecycle.md) states and transitions |

Hooks and FSM combine: the hook is the cause, the transition is the effect.

## Example: a draughty stairway

Add `on_traverse` to the stairway's portal object:

```lua
on_traverse = {
    wind_effect = {
        extinguishes = { "candle" },
        message_extinguish = "A gust rushes down the stairway and your candle goes out.",
        message_spared = "Your lantern flame dances behind its glass but holds.",
    },
}
```

An object with `wind_resistant = true`, such as the oil lantern, survives, so the puzzle is working out which light to carry.

## Design tips

- Foreshadow the mechanic: describe a faint breeze before the player reaches it.
- Provide an alternative: if the wind kills the candle, make the lantern findable.
- Layer hooks with FSM states for multi-step puzzles.
- Test both paths, including a player who carries none of the affected items.
