# Search Module Design

| File | Responsibility |
|------|----------------|
| `src/engine/search/init.lua` | Public API, search state, clock advance |
| `src/engine/search/traverse.lua` | Queue building, matching, one step of the walk |
| `src/engine/search/containers.lua` | Container, lock and open checks; opening |
| `src/engine/search/narrator.lua` | Prose for steps, containers and discoveries |
| `src/engine/search/goals.lua` | "Something that can..." queries |
| `src/engine/verbs/sensory/search.lua` | `search` and `find` verb handlers |

The module keeps the walk out of the verb handlers and the game loop. Handlers start a search; the loop only asks whether one is running and ticks it. Objects describe themselves through metadata, so the walk has no object-specific code.

## init.lua

| Function | Purpose |
|----------|---------|
| `search(ctx, target, scope, part_surface)` | Start a search. `target` nil means a sweep; `scope` is an object id; `part_surface` restricts the walk to one surface |
| `find(ctx, target, scope)` | `search` with a required target |
| `tick(ctx)` | Run one step; returns `true` while more remain |
| `is_searching()` | Whether a search is running |
| `abort(ctx)` | Print `[Search interrupted]` and discard the search |
| `set_on_tick(fn)` | Register `fn(ctx, step, entry)`, called after each step |

`MINUTES_PER_STEP` is 1. Each tick adds that much game time to `ctx.time_offset`.

## traverse.lua

| Function | Purpose |
|----------|---------|
| `get_proximity_list(room)` | `room.proximity_list`, otherwise `room.contents` |
| `build_queue(room, scope, target, registry, part_surface)` | Ordered queue entries |
| `step(ctx, entry, target, is_goal_search, goal_type, goal_value)` | Returns `{ found, item, continue, narrative }` |

## containers.lua

| Function | Result |
|----------|--------|
| `is_container(obj)` | `is_container` or `container` is `true`, or `categories` includes `container` |
| `is_locked(obj)` | `is_locked` or `locked` is `true` |
| `is_open(obj)` | `is_open`, then `open`; a container with neither is closed |
| `can_auto_open(obj)` | An unlocked, closed container |
| `open(ctx, obj)` | Sets `is_open`, `open` and `accessible`, and applies the FSM `open` state |
| `get_contents(obj, registry)` | Ids from `contents` and `contains` |

Search peeks rather than opens: it calls `open` and then restores `is_open`, `open` and `_state`.

## narrator.lua

The narrator chooses wording by sense: sight when the room's `light_level` is above 0, touch otherwise. Surface contents are phrased as "On top of the..." or "Inside the...", using a part name such as `drawer` when the object defines one. Duplicate items are grouped ("a couple of...", "several...").

## goals.lua

| Function | Purpose |
|----------|---------|
| `parse_goal(query)` | Returns `{ type, value, context }` or `nil` |
| `matches_goal(obj, type, value, registry)` | Tests an object's properties |

Goal matching reads object properties directly. It does not plan with the [goal planner](../parser/parser-tier-4-goap.md).

| Query | Goal type | An object matches when |
|-------|-----------|------------------------|
| `something that can light the candle` | `action` | The action is in `actions` or `verbs`; for `light`, `ignite` and `burn`, `fire_source` also counts |
| `something sharp` | `property` | `is_sharp` or `sharp` is `true` |
