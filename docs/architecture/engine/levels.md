# Level Architecture

Levels group rooms into a gameplay experience with its own identity, membership and boundaries. A level is a **data layer**: pure Lua metadata that engine, UI and tooling can read without special-case code.

## Two Complementary Sources

1. **Room-level field:** each room file carries `level = { number, name }`.
2. **Level definition file:** `src/meta/worlds/<world>/levels/level-NN.lua` describes the level as a whole.

The room field is cheap to read at runtime, so the status bar can show the level without loading the level file. The level file answers structural questions: which rooms belong to the level, where play starts, which exits lead out. The duplication is deliberate, and the level file is the authority if the two disagree.

## Room-Level Field

```lua
return {
    guid = "...",
    template = "room",
    id = "start-room",
    name = "The Bedroom",
    level = { number = 1, name = "The Awakening" },
    ...
}
```

`status.get_level(room)` in `src/engine/ui/status.lua` reads it and renders `Lv 1: The Awakening — THE BEDROOM`. A room without the field falls back to a small lookup table in the same module.

## Level Definition File

```lua
return {
    guid = "...",
    template = "level",

    number = 1,
    name = "The Awakening",
    description = "...",

    intro = {
        title = "...",
        subtitle = "...",
        narrative = { "You wake with a start. The darkness is absolute.", ... },
        help = "Type 'help' for commands.",
    },

    rooms = { "start-room", "cellar", ... },
    start_room = "start-room",

    completion = {
        { type = "reach_room", room = "hallway", from = "deep-cellar", message = "..." },
        { type = "reach_room", room = "hallway", from = "courtyard",   message = "..." },
    },

    boundaries = {
        entry = { "start-room" },
        exit  = { { room = "hallway", exit_direction = "north", target_level = 2 } },
    },

    restricted_objects = {},
}
```

| Field | Meaning |
|-------|---------|
| `guid`, `template` | Identity; `template` is `"level"` |
| `number`, `name`, `description` | Match the room-level field; description is for authors and tools |
| `intro` | Opening text shown by the terminal and web entry points |
| `rooms`, `start_room` | Membership, in narrative order, and where play begins |
| `completion` | Ways to finish the level; any one is enough |
| `boundaries` | Entry rooms, and exits that lead to another level |
| `restricted_objects` | Object IDs that must not carry into the next level |

Of these, the running engine consumes `intro`. The other fields are declarative descriptions of the level; the engine does not evaluate completion or enforce boundaries.

## Design Principles

1. **Data over code:** levels are metadata, not engine logic (Principle 8).
2. **Completion is declarative:** the level states *what* finishes it, independently of how it is checked.
3. **Removal is diegetic:** if an object must not leave a level, a puzzle or task destroys, consumes or takes it before the player can exit. The engine never silently strips inventory; `restricted_objects` records the intent. See [level design considerations](../../design/levels/level-design-considerations.md).
