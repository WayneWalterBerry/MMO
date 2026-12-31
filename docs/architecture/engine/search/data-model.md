# Search Data Model

## Search state

A single module-local table in `src/engine/search/init.lua`. It is volatile: nothing about a search is saved, and searching an object again walks it again.

| Field | Meaning |
|-------|---------|
| `active` | A search is running |
| `target` | Words searched for; `nil` for a sweep |
| `scope` | Object id the search is limited to; `nil` for the room |
| `part_surface` | Surface the search is limited to |
| `queue`, `current_index`, `current_step` | Progress through the walk |
| `found_items` | Ids of discoveries |
| `room_id` | Room being searched |
| `is_goal_search`, `goal_type`, `goal_value`, `goal_context` | Parsed goal query |

## Queue entry

```lua
{
    object_id = "nightstand_top",   -- object id, or "<parent>_<surface>"
    type = "surface",               -- "object" or "surface"
    depth = 0,
    parent_id = "nightstand",       -- surfaces only
    surface_name = "top",           -- surfaces only
    is_container = false,
    is_locked = false,
    is_open = true,
    direct_part_search = nil,       -- true for "search drawer"
}
```

## Fields read from objects

| Field | Use |
|-------|-----|
| `id`, `name`, `keywords`, `categories` | Matching |
| `hidden` | Excluded from the walk and from matching |
| `surfaces.<name>.contents` | Surface entries |
| `surfaces.<name>.accessible` | Whether a surface must be opened first; the current state's `surfaces` override |
| `contents`, `contains` | Container contents |
| `parts` | Scoping to a part (`part.surface`) and part names in narration |
| `container`, `is_container` | Container detection |
| `locked`, `is_locked`, `open`, `is_open` | Lock and open checks |
| `covering` | Keeps the covering object's surfaces hidden |
| `actions`, `verbs`, `fire_source`, `is_<property>` | Goal matching |

A nightstand with a drawer, for example:

```lua
surfaces = {
    top    = { contents = { "candle-holder" } },
    inside = { contents = {}, accessible = false },
},
parts = {
    drawer = { id = "nightstand-drawer", surface = "inside", name = "a small drawer" },
},
```

## Room order

The walk follows `room.proximity_list` when a room defines it, and `room.contents` otherwise.
