# Text Presentation

How game state becomes text.

## Dynamic composition

A room's text is assembled when the player looks, so it never describes an object that has moved.

| Part | Source |
|------|--------|
| Permanent features | `room.description`: walls, floor, fixtures, atmosphere |
| Objects | Each visible object's `room_presence`, otherwise "There is X here." |
| Creatures | Their current state's `room_presence` |
| Exits | Direction, name and `(locked)` or `(closed)` |
| Time | The game clock; time of day when the room has `sky_visible` |

Hidden objects, carried objects, objects named in `room.embedded_presences` and hidden exits are left out. `room.description` must not mention anything the player can move or change.

```
> look
**The Bedroom**

<permanent features>

<object presences>

Exits:
  <direction>: <name> (locked)

<time>
```

`**...**` marks a room title. The browser renders it bold; the terminal prints the asterisks.

## First visit and revisit

Entering a room for the first time shows the full view. Later visits show the title and `short_description`, keeping backtracking quick. `look` always shows everything. Visited rooms are kept in `player.visited_rooms`.

## Light and vision

`presentation.get_light_level(ctx)` returns:

| Level | When |
|-------|------|
| `lit` | A light source (`casts_light`) is in the room or carried; or it is daytime and something admits daylight (`allows_daylight`); or `room.light_level` is 2 or more |
| `dim` | Daytime through something that `filters_daylight`, or `room.light_level` is 1 |
| `dark` | Otherwise |

`look` then behaves as follows:

| Condition | Output |
|-----------|--------|
| Worn item blocks vision (`wear.blocks_vision`) | "You can't see a thing -- X is covering your eyes." |
| Dark | Title, "It is too dark to see. You need a light source. Try 'feel' to explore by touch.", time |
| Dim | The full view after a line about dim light |
| Lit | The full view |

Examining an object in the dark falls back to what it feels like.

## Senses

Sight needs light and unblocked eyes. Touch, smell, hearing and taste work in the dark: every object has `on_feel`, and may add `on_smell`, `on_listen` and `on_taste`. Taste can be fatal, so smell serves as the safe warning. See [player sensory rules](../player/player-sensory.md).

## Object descriptions

Descriptions follow FSM state: each state may override `description`, `name`, `room_presence` and the sensory fields. `on_look` may be a function for descriptions computed from live contents.

```lua
states = {
    unlit = { description = "The wick is dark." },
    lit   = { description = "The wick burns with a steady flame.", casts_light = true },
}
```

## Feedback

A success message says what happened and what changed. A refusal names the constraint:

| Constraint | Example |
|------------|---------|
| Physical | Too heavy, too large, fixed in place |
| State | Container closed, door locked, object broken |
| Capability | No fire source, no sewing skill |
| Sensory | Too dark, eyes covered |
| Inventory | Hands full |

Planned prerequisite actions narrate each step, so a chain such as lighting a candle reads as prose.

## Word wrapping

`src/engine/display.lua` wraps output at `display.WIDTH` (78, or the UI window's width). It keeps newlines and leading indentation, and moves a word down rather than leave a very short last line. `display.install()` replaces `print`, so handlers wrap without doing anything; with the terminal UI active, output goes to its scrollback.

## Status bar

`src/engine/ui/status.lua` formats both the terminal and browser status bars:

| Side | Content |
|------|---------|
| Left | `Lv N: <level name> — ROOM NAME  2:15 AM` |
| Right | `Health: x/max` when hurt, and the stress level when there is one |

The level comes from `room.level`, with a built-in table as fallback.

## Game clock

The game starts at 2 AM and runs at 24 times real time, so a game day takes a real hour. Daytime is 6 AM to 6 PM. Actions such as sleeping and searching add to the clock through `ctx.time_offset`.
