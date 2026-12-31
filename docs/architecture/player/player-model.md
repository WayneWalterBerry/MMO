# Player Model

The player model defines what the player can hold, what the player can wear, what the player has learned, and where the player is.

---

## Player Entity Structure

```lua
player = {
    -- Position
    location = "room-id",               -- canonical current room ID
    visited_rooms = { ["room-id"] = true },

    -- Carrying
    hands = { nil, nil },               -- [1] = left, [2] = right
    worn = {},                          -- array of worn item IDs
    skills = {},                        -- learned skills, e.g. { sewing = true }

    -- Body
    max_health = 100,
    health = 100,                       -- used by the combat path (see health.md)
    injuries = {},                      -- active injury instances
    consciousness = {
        state = "conscious",            -- "conscious" | "unconscious"
        wake_timer = 0,
        cause = nil,
        unconscious_since = nil,
    },

    -- Flags
    state = {
        bloody = false,
        poisoned = false,
        has_flame = 0,                  -- ticks left on a struck match
    },

    -- Combat data
    body_tree = { head = {...}, torso = {...}, arms = {...}, hands = {...}, legs = {...}, feet = {...} },
    combat = { size = "medium", speed = 4, natural_weapons = {...}, natural_armor = nil },
}
```

Subsystems add fields as they need them, for example `state.bleed_ticks`, `state.hints_shown`, `nutrition` and `stress`.

### Canonical state

- All player state lives on `ctx.player`; new player fields go there or in a sub-table such as `ctx.player.state`.
- `ctx.current_room` is the room object, a convenience reference. The canonical location is `ctx.player.location`.
- Derived values, such as appearance text, are computed rather than stored.

---

## Hand System

The player has two hand slots. A slot holds an object instance (some paths store its ID) or `nil`.

- Only portable objects can be taken. Others answer with their `not_portable_reason` or a generic refusal.
- `hands_required` defaults to 1. A two-handed object occupies both slots and needs both free.
- With no free hand, `take` fails: "Your hands are full. Drop something first."
- Taking an item out of a container or bag also needs a free hand.
- Worn items do not use hand slots.

Compound tool use, such as striking a match on a matchbox, requires both objects in hand. See [inventory.md](inventory.md).

---

## Wearable System

An object is wearable when it has a `wear` table (or the simpler `wearable = true`, which means outer layer on the torso).

```lua
wear = {
    slot = "head",
    layer = "outer",            -- "inner" | "outer" | "accessory" (default "outer")
    max_per_slot = 2,           -- accessory limit
    blocks_vision = true,
    provides_armor = 1,
    provides_warmth = true,
    wear_quality = "makeshift",
}
```

`wear_alternate[slot]` overrides these values when the player names a slot ("wear X on head").

**Conflict rules:**
- Two items cannot share the same slot and layer: "You're already wearing X. Remove it first."
- An inner and an outer layer can share a slot.
- Accessories do not conflict with layers; they are limited by `max_per_slot`.

`wear` picks the item up first if it is not already held, then moves it from the hand to `player.worn` and fires the item's `on_wear` hook. `remove` returns it to a hand.

**What worn items do:**
- A container worn on the back acts as a backpack; its contents stay reachable.
- `blocks_vision` blinds the player (see [player-sensory.md](player-sensory.md)).
- Worn objects with `casts_light` count as carried light.

---

## Skills

Skills are binary: learned or not. There are no levels or points.

- Reading an object with `grants_skill` teaches the skill (the sewing manual grants `sewing`).
- A skill gates a verb: `sew` requires `player.skills.sewing`, and without it the player is told to find instructions.
- A learned skill lasts for the game session.

---

## Location and Context

`player.location` and `ctx.current_room` are updated together by movement. The location determines what the player can perceive and reach, and which objects tick. See [player-movement.md](player-movement.md).

---

## Design Rationale

1. **Two discrete hands** mirror physical reality and make carrying a puzzle.
2. **Wearable slots and layers** add realism and offer another way to manage what you carry.
3. **Binary skills** unlock new actions cleanly, without progression arithmetic.
4. **A tracked location** keeps ticking and sensory queries to the active area.

## Related

- [verb-system.md](../../design/verb-system.md)
- [tools-system.md](../../design/tools-system.md)
