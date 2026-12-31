# Dynamic Room Description Architecture

**Related:** `../engine/containment-constraints.md`, `room-exits.md`, `../engine/src-structure.md`

---

## 1. The Problem

A room description that names mutable, movable objects goes stale. If the text says a four-poster bed dominates the center and the bed is moved, destroyed, or mutated, the room text becomes a lie. That breaks the engine's core principle: **code IS state**, and state changes via rewrite.

So the room's `look` output is composed at runtime, and each piece of text is owned by the thing it describes. A player also should not see everything at once: looking at the room shows the top layer, and examining things reveals more.

---

## 2. Core Design: Composed Views

```
┌─────────────────────────────────────────────┐
│  1. Room Description (permanent features)   │
│     Walls, floor, ceiling, atmosphere,      │
│     light, smell, built-in architecture     │
├─────────────────────────────────────────────┤
│  2. Object Presences (dynamic)              │
│     Each object in room.contents            │
│     contributes its room_presence sentence  │
├─────────────────────────────────────────────┤
│  3. Creature Presences (dynamic)            │
│     From each creature's current state      │
├─────────────────────────────────────────────┤
│  4. Exits (auto-composed)                   │
├─────────────────────────────────────────────┤
│  5. Time of day                             │
└─────────────────────────────────────────────┘
```

Each part is independently sourced. If an object is removed from `room.contents`, its sentence vanishes.

---

## 3. Part 1: Room Description (Permanent Features Only)

The room's `description` field contains ONLY permanent, immovable features of the space:

- **Architecture:** walls, floor, ceiling, alcoves, pillars, built-in stonework
- **Atmosphere:** smell, temperature, ambient sound, humidity, air quality
- **Ambient light:** natural light from permanent openings (not from candles or lamps — those are objects)
- **Fixed features:** fireplace hearths (the structure, not the fire), wall sconces (the fixture, not the candle), built-in shelving (the shelf, not the books)

### What NEVER Goes in Room Description

- Any object instanced in the room
- Any movable furniture (bed, desk, wardrobe)
- Any portable item (candle, sack, sword)
- References to objects by name ("the four-poster bed", "the nightstand")
- Light from movable light sources (candles, lanterns, torches held in sconces)

### Example

**Stale-prone:**
```lua
description = "You stand in a dim bedchamber that smells of tallow and old wool. "
    .. "A massive four-poster bed dominates the center."
```

**Correct:**
```lua
description = "You stand in a dim bedchamber that smells of tallow and old wool. "
    .. "A deep stone alcove in the far wall admits a sliver of pale grey light."
```

The alcove is permanent architecture. The bed is an object that contributes its own presence.

If a room's `description` does weave in a particular object, the room lists that object's ID in `embedded_presences` and the engine skips its `room_presence`.

---

## 4. Part 2: Object Presence via `room_presence`

Each object defines how it appears in a room at a glance:

```lua
-- bed.lua
return {
    id = "bed",
    name = "a large four-poster bed",
    room_presence = "A massive four-poster bed dominates the center of the room, its heavy curtains hanging in moth-eaten folds.",
    description = "A massive four-poster bed...",  -- full examine text
}
```

`description` is the detailed text shown when the player looks AT the object.

### Rules for `room_presence`

1. **A complete sentence.** Capitalised, punctuated.
2. **No references to other movable objects.** "A nightstand sits beside the bed" is wrong because the bed might be gone. "A nightstand crusted with candle wax sits against the wall" is right.
3. **Position relative to permanent features** — walls, corners, floor, ceiling, alcoves.
4. **Convey scale and character.** This is the player's first impression.
5. **Separate from `description`.** They may share language but are independent fields.

### Fallback

An object with no `room_presence` renders as:

```
"There is {name} here."
```

Authored objects should have `room_presence`.

### Hidden and Carried Objects

Objects with `hidden = true` do not contribute to the room view, and neither do objects the player is carrying. Identical presence sentences are printed once.

---

## 5. Exits

Each room declares its exits, normally as thin portal references:

```lua
exits = {
    north = { portal = "bedroom-hallway-door-north" },
    window = { portal = "bedroom-courtyard-window-out" },
    down = { portal = "bedroom-cellar-trapdoor-down" },
}
```

`look` lists each exit that is not marked `hidden` as `direction: name`. A thin reference has no `name` of its own, so its line shows the direction. Inline exits can add " (locked)" or " (closed)" from their `open` and `locked` fields.

Portal objects are ordinary room contents, so their state appears through `room_presence`: each FSM state supplies its own sentence, and opening a door changes what the next `look` says without rewriting the room file. See [room-exits.md](room-exits.md).

---

## 6. Engine Composition Algorithm

The bare `look` handler in `src/engine/verbs/sensory/look.lua` composes the view:

```
if vision is blocked by a worn item → say so
if it is dark → room name, "too dark to see", time
otherwise:
    dim-light preamble (when light is dim)
    room.description
    presences of visible objects in room.contents (joined into one paragraph)
    creature presences
    "Exits:" list
    time of day
```

- **Order matters.** Objects appear in `room.contents` order.
- **Concatenation.** Presences are joined with spaces, so they read as prose rather than a list.
- **Separation.** Parts are separated by blank lines.
- **No room-level `on_look`.** The engine composes every room view.

---

## 7. Visibility and Occlusion

Players can't see what is inside a sack without looking in the sack, or under something without looking under it.

### Layer 1: Room-Level Visibility

Only objects directly in `room.contents` appear in the room view. Objects on or inside other objects (on the nightstand, in the wardrobe) are not shown.

### Layer 2: Surface Visibility

Examining an object calls its `on_look` if it has one; otherwise the engine lists the contents of its accessible surfaces. Each surface's `accessible` flag gates it:

| Surface | Player reaches it by |
|---|---|
| `top` | Examining the object |
| `inside` | Opening the object, then examining or "look in" |
| `underneath` | "look under [object]" |
| `behind` | "look behind [object]" |

### Layer 3: Container Occlusion

Contents of closed, opaque containers are not listed. A wardrobe's FSM state sets whether its `inside` surface is accessible.

### Layer 4: Hidden Objects

Objects with `hidden = true` are invisible:
- Not shown in the room view
- Not resolved by keyword
- Visible once an interaction clears `hidden`

A trap door under a rug is the example: the rug declares `covering`, and moving the rug reveals the door. See [spatial-relationships.md](../meta/spatial-relationships.md).

### Layer 5: Depth of Examination

**Each interaction reveals one layer.**

- `look` → room description + top-level objects + exits
- `examine bed` → bed's detailed description
- `look under bed` → what is underneath
- `look in sack` → sack contents
- `examine pillow` → the pillow's detailed description

Players peel the onion rather than receiving every object and sub-object at once.

---

## 8. Object Ordering

The order of objects in the room determines the order of presences. Author them by visual prominence:

1. **Dominant feature first** (the bed).
2. **Supporting features next** — furniture and fixtures that define the room's character.
3. **Background details last** (chamber pot).

This is an authoring convention.

---

## 9. State Changes and `room_presence`

When an object changes state, its `room_presence` changes with it:

```lua
states = {
    closed = {
        room_presence = "A towering wardrobe lurks in the corner like a dark sentinel, its doors firmly shut.",
    },
    open = {
        room_presence = "A towering wardrobe stands open in the corner, its carved doors flung wide like wings.",
    },
}
```

The next `look` picks up the new sentence. A code mutation works the same way: the replacement is registered under the same ID, so the room still lists it.

---

## 10. For Authors

### Room Authors

1. **`description`** = permanent features only.
2. **`instances`** = ordered, most prominent first.
3. **Exits** = `{ portal = "object-id" }` references.

### Object Authors

1. **Add `room_presence`** to every object that can appear in a room.
2. **Never reference other movable objects** in it.
3. **`description`** is the detailed examine text.
4. **`on_look`** reveals surface contents according to the visibility layers.
5. **Each state** has its own `room_presence` when its appearance differs.
