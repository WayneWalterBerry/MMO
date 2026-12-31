# Player Movement

All movement goes through one handler, `handle_movement` in `src/engine/verbs/movement.lua`.

---

## Movement Verbs

| Input | Behavior |
|---|---|
| `north`, `south`, `east`, `west`, `up`, `down` (and `n s e w u d`) | Move in that direction |
| `go`, `walk`, `run`, `head`, `travel`, `leave`, `exit` + target | Move toward the target |
| `move` + direction | Movement; `move` + object is the spatial verb |
| `back`, `return` | Return to the previous room |
| `enter` | Object `enter` transition if one exists, otherwise movement |
| `descend`, `ascend`, `climb` | Vertical movement |

---

## Movement Workflow

1. **Normalize the target.** Prepositions such as "through", "to the", "into" and "toward" are stripped. Direction aliases are resolved.
2. **"Back".** The previous room comes from the parser's context window.
3. **Keywords.** If the word is not a direction, it is matched against portal objects in the room and exit keywords, so "go door" or "enter window" work.
4. **Exit lookup.** `room.exits[direction]`. No exit means "You can't go that way."
5. **Accessibility check.** See below.
6. **Transition.** Traversal effects run, the old room's `on_exit_room` hook fires, `player.location` and `ctx.current_room` change, the room is marked visited, and `on_enter_room` fires.
7. **Arrival.** The first visit prints the full `look`; later visits print the room name and `short_description`.

A failed move leaves the player where they were. A stressed player may stumble and lose the move.

---

## Exits and Portals

An exit can be a thin reference to a **portal object**, which carries the door, window or trapdoor behavior as ordinary object metadata:

```lua
-- in the room
exits = {
    north = { portal = "bedroom-hallway-door-north" },
}

-- the portal object (abridged)
return {
    id = "bedroom-hallway-door-north",
    categories = { "portal" },
    portal = {
        target = "hallway",
        bidirectional_id = "{guid}",
        direction_hint = "north",
    },
    _state = "barred",
    states = {
        barred = { traversable = false },
        open   = { traversable = true },
    },
}
```

- The portal is traversable only when its current state says `traversable`. Otherwise the player sees its `blocked_message` or a message describing why it blocks the way.
- Paired portals (the two sides of one door) share `portal.bidirectional_id`, so their states stay in sync.
- Hidden portals cannot be used.
- `on_traverse` effects are processed when the player passes through.

Rooms may also declare inline exits with `target`, `hidden`, `locked` and `open` fields. A hidden, locked or closed inline exit blocks movement. Movement never unlocks anything automatically.

---

## Rooms and Persistence

- All rooms of the world are loaded at startup from `src/meta/worlds/<world>/rooms/`.
- `room.contents` lists the objects currently in a room.
- A dropped object stays where it was dropped.

**Ticking scope.** Each turn the engine ticks only the current room's objects (including surface and nested contents) and what the player holds. Objects in other rooms are frozen, so a match left burning elsewhere does not burn down while the player is away.

---

## Design Rationale

1. **One movement handler** keeps the rules in one place.
2. **Doors are objects.** They use the same FSM, sensory and mutation machinery as everything else.
3. **Tracking the location** keeps ticking and sensory filtering local.
4. **Persistent rooms** make the world remember what the player did.

## Related

- [player-model.md](player-model.md)
- [player-sensory.md](player-sensory.md)
