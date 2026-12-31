# Search Plans Moved from Architecture Docs

Original wording, copied from `HEAD`. These were design-phase documents.

# Source: docs/architecture/engine/search/README.md

# Search/Find Engine Architecture

**Module:** `src/engine/search/`  
**Status:** Design Phase  

## Overview

The search/find engine is a progressive room traversal system that transforms discovery from an instant database query into a time-bound, interruptible, narratively-rich exploration mechanic.

**Core Philosophy:** Discovery is not instant; it's a time commitment with narrative pacing that makes exploration feel real.

## Key Features

- **Progressive Traversal** — Step-by-step room exploration (not instant results)
- **Turn Cost** — Each search step costs one game turn (injuries tick, clock advances)
- **Interruptible** — Player can abort mid-search with any command
- **Auto-Open Containers** — Unlocked containers open automatically during search
- **Persistent State** — Opened containers stay open (realistic)
- **Discovery vs Acquisition** — Finding announces but doesn't auto-pickup
- **Context Setting** — Found objects become targets for follow-up commands
- **Sensory Adaptation** — Narration adapts to light (vision) vs dark (touch)
- **Goal-Oriented Search** — "find something that can light" (GOAP or property matching, TBD)

## Design Decisions (16 Total)

| # | Decision | Answer |
|---|----------|--------|
| 1 | Turn cost | Each step = 1 game turn (injuries tick, clock advances) |
| 2 | Interruptible | Yes — any command aborts the search |
| 3 | Proximity | Closest furniture first (room metadata ordering) |
| 4 | Auto-open | Unlocked containers opened, locked skipped with note |
| 5 | Container state | Stays open after search (realistic) |
| 6 | On find | Announce only — don't auto-pickup. Target set as context for bare "pick up" |
| 7 | Goal search | TBD — unit tests to decide GOAP vs property matching |
| 8 | Room boundaries | Same room only — never crosses rooms |
| 9 | Failed search | Full narration one object per turn, summary on completion |
| 10 | Scoped search | "search nightstand" = just that object + contents |
| 11 | Scoped cost | Per-surface (nightstand top + drawer = 2 turns) |
| 12 | Darkness speed | Same speed, different narration (touch vs vision) |
| 13 | Search memory | Remembers what's been searched, skips on re-search |
| 14 | Surfaces included | Yes — tops, undersides, shelves all searched |
| 15 | Object ordering | Surfaces FIRST, then nested containers (recursive depth-first) |
| 16 | Separate module | `src/engine/search/` — own module, thin verb handler |

## Syntax Patterns

### Basic Search
- `search` — Undirected room sweep
- `search for [target]` — Room-wide targeted search
- `search [scope]` — Scoped sweep ("search nightstand")
- `search the room` — Explicit full sweep

### Basic Find
- `find [target]` — Targeted discovery
- `find [target] in [scope]` — Scoped targeted search

### Compound Patterns
- `search [scope] for [target]` — "search the nightstand for the matchbox"
- `find [target] in [scope]` — "find the matchbox in the nightstand"
- Fuzzy matching: "matches" finds "match" inside "matchbox" inside drawer
- Chained: "search for a match, light it and light the candle"

### Goal-Oriented (TBD Implementation)
- `find something that can [action]` — "find something that can light the candle"
- `find something [property]` — "find something sharp"

## Architecture Documents

1. **[module-design.md](#search-module-design)** — Module structure and component responsibilities
2. **[state-machine.md](#search-state-machine)** — Search state machine and transitions
3. **[data-model.md](#search-data-model)** — Data structures and persistence
4. **[parser-integration.md](#search-parser-integration)** — Parser syntax handling and context

## Module Structure

```
src/engine/search/
├── init.lua          ← Public API: search(), find(), abort(), is_searching()
├── traverse.lua      ← Walk algorithm: proximity ordering, step machine
├── containers.lua    ← Container open/close/lock detection during search
├── narrator.lua      ← Narrative generation (dark vs light, sense selection)
└── goals.lua         ← Goal-oriented matching (GOAP or property-based TBD)
```

## Integration Points

### Verb Handlers
- `verbs/init.lua` — Thin handlers that parse and delegate to search module
- Parse syntax patterns → extract scope/target → call `search.search()` or `search.find()`

### Game Loop
- `loop/init.lua` — Calls `search.tick()` once per turn
- Search module manages ALL traverse state internally
- Loop doesn't need to know about search state

### Container System
- Search module queries existing container properties (`is_locked`, `is_open`)
- Reuses container open/close logic — no duplication

### Context System
- Found objects set `ctx.last_noun` for pronoun resolution
- Enables: `find matchbox` → `take it` (without re-specifying)

## Testing Strategy

### Unit Tests Required
1. Proximity ordering respected in traversal
2. Turn cost applied per step
3. Container auto-open (unlocked) and skip (locked)
4. Interruption cleans up state
5. Context set correctly on discovery
6. Goal-oriented search (both approaches for comparison)
7. Sensory narration adapts to light level

### Integration Tests Required
1. Search + take workflow
2. Find + interruption workflow
3. Multiple searches with persistent container state
4. Goal-oriented search with various object types
5. Time pressure scenario (injuries ticking during search)

## Related Systems

- **FSM Engine** — Search steps trigger FSM transitions (container opening)
- **Injury System** — Turn cost causes injuries to tick
- **Time System** — Clock advances during search
- **Verb System** — Search/find verbs delegate to this module
- **Parser** — Handles compound syntax patterns, context chaining

## Design References

- [search-traverse.md](../../docs/design/search-traverse.md) — Original design doc by Brockman
- [search.md](../../docs/verbs/search.md) — Search verb specification
- [verb-system.md](../../docs/design/verb-system.md) — Verb reference

## Future Considerations

- **Partial matches** — Multiple objects qualify for goal-oriented search
- **Learning system** — Player gets faster at searching known locations
- **NPC awareness** — NPCs notice opened containers
- **Search efficiency** — Skill-based speed improvements

# Source: docs/architecture/engine/search/module-design.md

# Search Module Design

**Module Path:** `src/engine/search/`  
**Status:** Design Phase  

## Overview

The search module implements progressive room traversal as a **separate, standalone engine component** following the same pattern as `src/engine/injuries.lua` and `src/engine/traverse_effects.lua`.

**Design Principle:** Verb handlers in `verbs/init.lua` stay **thin** — they parse syntax and delegate to the search module. The search module owns ALL traverse state and logic.

## Module Structure

```
src/engine/search/
├── init.lua          ← Public API and state coordination
├── traverse.lua      ← Walk algorithm and proximity ordering
├── containers.lua    ← Container interaction during search
├── narrator.lua      ← Narrative generation system
└── goals.lua         ← Goal-oriented matching (TBD)
```

---

## init.lua — Public API & State Coordination

### Purpose
Provides the public interface for the search system and coordinates between sub-modules.

### Public API

```lua
-- Start a search operation
search.search(ctx, target, scope)
  -- target: string or nil (nil = undirected sweep)
  -- scope: object ID or nil (nil = full room)
  -- Returns: nil (operates through game loop)

-- Start a find operation (alias for search with target)
search.find(ctx, target, scope)
  -- target: string (required)
  -- scope: object ID or nil
  -- Returns: nil

-- Check if a search is currently active
search.is_searching()
  -- Returns: boolean

-- Abort current search (called by any new command)
search.abort(ctx)
  -- Returns: nil

-- Process one search step (called by game loop)
search.tick(ctx)
  -- Returns: boolean (true if search continues, false if complete)

-- Check if an object has been searched before
search.has_been_searched(room_id, object_id)
  -- Returns: boolean

-- Mark an object as searched
search.mark_searched(room_id, object_id)
  -- Returns: nil
```

### State Owned

```lua
_state = {
  active = false,           -- Is a search currently running?
  target = nil,             -- What are we searching for? (nil = sweep)
  scope = nil,              -- Where are we searching? (nil = full room)
  queue = {},               -- Proximity-ordered list of objects to visit
  current_index = 1,        -- Where we are in the queue
  current_step = 0,         -- Turn counter for this search
  found_items = {},         -- Objects discovered so far
  room_id = nil,            -- Which room is being searched
  is_goal_search = false,   -- Is this a goal-oriented search?
  goal_type = nil,          -- Goal property or action (if goal search)
}
```

### Dependencies
- `traverse.lua` — Builds queue, processes steps
- `containers.lua` — Handles container interactions
- `narrator.lua` — Generates output prose
- `goals.lua` — Matches goal-oriented queries

### Events Fired
- None (operates through context and output system)

### Integration with Game Loop

```lua
-- In loop/init.lua
function loop.tick(ctx)
  -- ... existing code ...
  
  -- If search is active, process one step
  if search.is_searching() then
    local continue = search.tick(ctx)
    if not continue then
      -- Search completed or interrupted
      return
    end
  end
  
  -- ... rest of loop ...
end
```

---

## traverse.lua — Walk Algorithm

### Purpose
Implements the proximity-ordered traversal algorithm and step machine.

### Public API

```lua
-- Build a search queue from room proximity list
traverse.build_queue(room, scope, target)
  -- room: room object
  -- scope: object ID or nil
  -- target: search target or nil
  -- Returns: ordered list of objects to visit

-- Process one step of traversal
traverse.step(ctx, queue, index, target)
  -- ctx: game context
  -- queue: list of objects
  -- index: current position
  -- target: what we're looking for
  -- Returns: {
  --   found: boolean,
  --   item: object or nil,
  --   continue: boolean,
  --   narrative: string
  -- }

-- Get proximity-ordered list for a room
traverse.get_proximity_list(room)
  -- room: room object
  -- Returns: ordered list of object IDs

-- Expand an object into searchable surfaces
traverse.expand_object(object, registry)
  -- object: object to expand
  -- registry: object registry
  -- Returns: list of {surface_id, is_container, depth}
```

### State Owned
None (stateless utility functions)

### Dependencies
- `containers.lua` — Checks container properties
- Room metadata (`proximity_list`)
- Registry (for object lookup)

### Algorithm

**Step 1: Build Queue**
1. Get room's `proximity_list` from metadata
2. If `scope` provided, filter to just that object + contents
3. For each object in proximity order:
   - Add surfaces first (top, shelves, undersides)
   - Then add nested containers (drawer, compartments)
   - Recurse depth-first into containers
4. Return ordered queue

**Step 2: Process Step**
1. Get current object from queue
2. Check if it's a container:
   - If locked → skip with narrative note
   - If unlocked and closed → open it (via containers.lua)
3. Check if target found (if targeted search)
4. Generate narrative (via narrator.lua)
5. Return result

**Step 3: Surface Ordering**
Surfaces are always searched before nested containers:
- Nightstand top → Nightstand drawer
- Dresser top → Dresser drawer 1 → Dresser drawer 2
- Bookshelf shelves → Bookshelf compartment

---

## containers.lua — Container Interaction

### Purpose
Handles container detection, opening, locking, and state changes during search.

### Public API

```lua
-- Check if object is a container
containers.is_container(object)
  -- Returns: boolean

-- Check if container is locked
containers.is_locked(object)
  -- Returns: boolean

-- Check if container is open
containers.is_open(object)
  -- Returns: boolean

-- Open a container (if unlocked)
containers.open(ctx, object)
  -- Returns: {success: boolean, narrative: string}

-- Check if container can be auto-opened during search
containers.can_auto_open(object)
  -- Returns: boolean (unlocked and not already open)

-- Get container contents
containers.get_contents(object, registry)
  -- Returns: list of object IDs
```

### State Owned
None (queries and modifies object state directly)

### Dependencies
- Container system (`engine/containers/` if it exists, or object properties)
- FSM engine (for state transitions when opening)

### Reuse Strategy
This module **reuses existing container logic** — it doesn't duplicate container behavior. It's a thin wrapper around existing container systems.

```lua
-- Example: delegates to existing system
function containers.open(ctx, object)
  if object.is_locked then
    return {
      success = false,
      narrative = "It's locked."
    }
  end
  
  -- Reuse existing container open logic
  object.is_open = true
  fsm.apply_state(object, "open", registry)
  
  return {
    success = true,
    narrative = "You open it."
  }
end
```

---

## narrator.lua — Narrative Generation

### Purpose
Generates sensory-appropriate prose for search actions based on light level, object type, and discovery type.

### Public API

```lua
-- Generate narrative for a search step
narrator.step_narrative(ctx, object, found_target, sense)
  -- ctx: game context
  -- object: current object being searched
  -- found_target: was the target found? (boolean)
  -- sense: primary sense being used (vision/touch/hearing)
  -- Returns: string (prose output)

-- Generate narrative for container open
narrator.container_open(ctx, container, is_locked)
  -- Returns: string

-- Generate narrative for search completion
narrator.completion(ctx, found_items, target)
  -- found_items: list of discovered objects
  -- target: what was being searched for
  -- Returns: string

-- Generate narrative for search interruption
narrator.interruption(ctx, steps_taken)
  -- Returns: string

-- Determine primary sense for current conditions
narrator.get_primary_sense(ctx, room)
  -- Returns: "vision" | "touch" | "hearing" | "smell"
```

### State Owned
None (stateless narrative generator)

### Dependencies
- Room light level (`room.light_level` or similar)
- Player sense capabilities (if implemented)

### Narrative Templates

**Step Narrative (Nothing Found)**
- Vision: "Your eyes scan the {object} — nothing notable."
- Touch: "You feel the {object} — nothing there."
- Hearing: "You listen near the {object} — silence."

**Step Narrative (Target Found)**
- Vision: "You turn toward the {object} and spot: {target}."
- Touch: "Your fingers find: {target}."
- Hearing: "You hear a faint {sound} — you locate: {target}."

**Container Open (Unlocked)**
- "The {object} has a drawer..."
- "You notice it's slightly ajar. You pull it open."
- "Inside, your fingers find: {contents}."

**Container Open (Locked)**
- "You spot a locked {object}. You can't open it without a key."

**Completion (Found)**
- "You have found: {object name}."

**Completion (Exhausted)**
- "You finish searching. No {target} found."

**Interruption**
- "[Search interrupted]"

### Sensory Selection Algorithm

```lua
function narrator.get_primary_sense(ctx, room)
  if room.light_level and room.light_level > 0 then
    return "vision"
  elseif ctx.can_hear_objects then  -- if implemented
    return "hearing"
  else
    return "touch"
  end
end
```

---

## goals.lua — Goal-Oriented Matching (TBD)

### Purpose
Matches objects against goal-oriented search queries ("find something that can light").

**Status:** TBD — Unit tests will determine GOAP vs property matching approach.

### Public API

```lua
-- Check if object matches goal
goals.matches_goal(object, goal_type, goal_value, registry)
  -- object: object to check
  -- goal_type: "action" | "property"
  -- goal_value: e.g., "light" | "sharp"
  -- registry: for GOAP resolution if needed
  -- Returns: boolean

-- Parse goal-oriented query
goals.parse_goal(query)
  -- query: e.g., "something that can light the candle"
  -- Returns: {type: "action", value: "light", context: "candle"}
  --       or {type: "property", value: "sharp"}
```

### State Owned
None (stateless matcher)

### Dependencies
- GOAP planner (if GOAP approach chosen)
- Object property system (if property approach chosen)

### Two Implementation Approaches

#### Option A: Property Matching (Simpler, Faster)
```lua
function goals.matches_goal(object, goal_type, goal_value)
  if goal_type == "property" then
    return object["is_" .. goal_value] == true
  end
  return false
end

-- Example object:
knife = {
  id = "knife",
  name = "kitchen knife",
  is_sharp = true,
  is_cutting_tool = true,
  fire_source = false,
}
```

#### Option B: GOAP-Driven (More Flexible, Heavier)
```lua
function goals.matches_goal(object, goal_type, goal_value, registry)
  if goal_type == "action" then
    -- Use GOAP to check if object can achieve action
    local plan = goap.plan(ctx, {[goal_value] = true}, object)
    return plan ~= nil
  end
  return false
end

-- Example: "find something that can light"
-- → GOAP checks if object has "light" action or prerequisite chain
```

### Testing Strategy
Wayne wants **unit tests to decide** the best approach:

```lua
-- Property-based test
test("find something sharp finds knife", function()
  knife.is_sharp = true
  assert(goals.matches_goal(knife, "property", "sharp") == true)
end)

-- GOAP-based test
test("find something that can cut finds scissors", function()
  scissors.actions = {"cut"}
  assert(goals.matches_goal(scissors, "action", "cut", registry) == true)
end)

-- Performance comparison
test("benchmark goal matching performance", function()
  -- Measure both approaches
  -- Compare response time
  -- Evaluate player experience
end)
```

---

## Verb Handler Integration

Verb handlers in `verbs/init.lua` stay **thin** — just parse and delegate:

```lua
-- In verbs/init.lua
handlers["search"] = function(ctx, args)
  local target = args.target  -- from parser
  local scope = args.scope    -- from parser
  
  -- Delegate to search module
  search.search(ctx, target, scope)
end

handlers["find"] = function(ctx, args)
  local target = args.target  -- required
  local scope = args.scope    -- optional
  
  -- Delegate to search module
  search.find(ctx, target, scope)
end
```

All logic lives in the search module, not in verb handlers.

---

## Testing Requirements

### Unit Tests

**traverse.lua:**
- `test_build_queue_full_room` — Proximity order respected
- `test_build_queue_scoped` — Scope filtering works
- `test_expand_object_surfaces_first` — Surfaces before containers
- `test_expand_object_recursive` — Nested containers expanded

**containers.lua:**
- `test_auto_open_unlocked` — Unlocked containers open
- `test_skip_locked` — Locked containers skipped
- `test_container_stays_open` — State persists after search

**narrator.lua:**
- `test_vision_narrative` — Light prose generated
- `test_touch_narrative` — Dark prose generated
- `test_completion_found` — Found message correct
- `test_completion_exhausted` — Not found message correct

**goals.lua:**
- `test_property_matching` — Property-based goals work
- `test_goap_matching` — GOAP-based goals work (if implemented)
- `test_goal_parsing` — Query parsing correct

### Integration Tests

**Full search workflows:**
- `test_search_find_take` — Search → find → take sequence
- `test_search_interruption` — Command interrupts search cleanly
- `test_nested_container_search` — Drawer inside nightstand works
- `test_turn_cost` — Each step advances turn counter
- `test_injury_ticking` — Injuries worsen during search
- `test_search_memory` — Repeated searches skip visited objects

---

## Performance Considerations

### Queue Building
- Proximity lists are **pre-computed** in room metadata
- No dynamic distance calculation at runtime
- Queue building is O(n) where n = objects in room

### Container Expansion
- Recursive depth-first traversal
- Maximum depth should be limited (e.g., 5 levels)
- Prevents infinite loops from circular containment

### Narrative Generation
- Templates are pre-defined strings
- No LLM calls at runtime
- Fast string interpolation only

---

## Future Extensions

### Search Memory System
Track what's been searched to skip on re-search:

```lua
-- In data-model.md's search_memory structure
search.mark_searched(room_id, object_id)
search.has_been_searched(room_id, object_id)
```

### Learning System
Player gets faster at searching known locations:

```lua
-- Reduce turn cost based on familiarity
if player.search_count[object_id] > 5 then
  turn_cost = 0.5  -- Half speed for familiar objects
end
```

### NPC Awareness
NPCs notice opened containers:

```lua
-- After container opened
events.fire("container_opened", {
  object = container,
  opener = player,
  room = room
})
```

# Source: docs/architecture/engine/search/state-machine.md

# Search State Machine

**Module:** `src/engine/search/`  
**Status:** Design Phase  

## Overview

The search system operates as a **state machine** that processes one step per game turn. The game loop calls `search.tick()` each turn, and the search module manages all state transitions internally.

**Key Principle:** Search is interruptible — any new player command immediately aborts the current search and transitions back to idle.

---

## State Diagram

```
                    ┌─────────────────────────────────┐
                    │                                 │
                    ▼                                 │
              ┌──────────┐                           │
         ┌───│   IDLE   │◄──────────────────┐       │
         │    └──────────┘                   │       │
         │         │                         │       │
         │         │ search() or find()      │       │
         │         │ called                  │       │
         │         ▼                         │       │
         │    ┌──────────────┐               │       │
         │    │ INITIALIZING │               │       │
         │    └──────────────┘               │       │
         │         │                         │       │
         │         │ queue built            │       │
         │         ▼                         │       │
         │    ┌──────────────┐               │       │
         └───►│  SEARCHING   │               │       │
              └──────────────┘               │       │
                   │                         │       │
       ┌───────────┼───────────┐             │       │
       │           │           │             │       │
       │ tick()    │           │ abort()     │       │
       │           │           │ (new cmd)   │       │
       ▼           ▼           ▼             │       │
  ┌────────┐  ┌────────┐  ┌──────────────┐  │       │
  │  STEP  │  │ FOUND  │  │ INTERRUPTED  │──┘       │
  └────────┘  └────────┘  └──────────────┘          │
       │           │                                 │
       │           │                                 │
       │           └─────────────────────────────────┘
       │                                             
       │ queue exhausted?                           
       ▼                                             
  ┌──────────────┐                                   
  │  EXHAUSTED   │───────────────────────────────────┘
  └──────────────┘
```

---

## States

### IDLE
**Description:** No search is active. Engine is waiting for a search/find command.

**Properties:**
- `_state.active = false`
- No queue exists
- No narrative output

**Entry Conditions:**
- System startup
- Search completion (FOUND, EXHAUSTED, INTERRUPTED)

**Exit Conditions:**
- `search()` or `find()` called by verb handler

---

### INITIALIZING
**Description:** Building the search queue based on room proximity list and parameters.

**Properties:**
- `_state.active = true`
- `_state.target` and `_state.scope` set
- Queue being built

**Actions:**
1. Get current room
2. Build proximity-ordered queue via `traverse.build_queue()`
3. Set `current_index = 1`
4. Set `current_step = 0`
5. Output initial message: "You begin searching..."

**Exit Conditions:**
- Queue built → transition to SEARCHING

**Duration:** Instantaneous (same turn as command)

---

### SEARCHING
**Description:** Active search in progress. Waiting for game loop to call `tick()`.

**Properties:**
- `_state.active = true`
- Queue populated
- `current_index` points to next object

**Actions:**
- Wait for game loop to call `tick()`

**Exit Conditions:**
- `tick()` called → transition to STEP
- `abort()` called (new command) → transition to INTERRUPTED

**Duration:** Between turns (waiting for next tick)

---

### STEP
**Description:** Processing one step of the search (examining one object).

**Properties:**
- Examining `queue[current_index]`
- Turn cost applied (1 turn)
- Injuries tick
- Clock advances

**Actions:**
1. Get current object from queue
2. Check if it's a container:
   - If locked → generate "locked" narrative, skip
   - If unlocked and closed → open it via `containers.open()`
3. Check object's surfaces and contents
4. If targeted search:
   - Check if target found
   - If yes → transition to FOUND
5. Generate step narrative via `narrator.step_narrative()`
6. Output narrative
7. Mark object as searched in search memory
8. Increment `current_index`
9. Increment `current_step`
10. Apply turn cost (1 turn)

**Exit Conditions:**
- Target found → transition to FOUND
- Queue exhausted (`current_index > #queue`) → transition to EXHAUSTED
- Not done → transition back to SEARCHING

**Duration:** 1 game turn

---

### FOUND
**Description:** Target has been found. Search complete.

**Properties:**
- `_state.active = false` (about to be)
- Target object identified

**Actions:**
1. Generate completion narrative: "You have found: {target}."
2. Set context: `ctx.last_noun = target_object.id`
3. Add to `_state.found_items`
4. Output completion message
5. Clean up state
6. Transition to IDLE

**Exit Conditions:**
- Immediately transitions to IDLE after actions complete

**Duration:** End of current turn

**Context Setting:**
```lua
-- After found
ctx.last_noun = target_object.id
-- Enables follow-up commands:
-- > find matchbox
-- > take it  ← "it" resolves to matchbox
-- > light it ← still resolves to matchbox
```

---

### EXHAUSTED
**Description:** Search completed but target not found (or undirected search finished).

**Properties:**
- `_state.active = false` (about to be)
- Queue fully traversed

**Actions:**
1. If targeted search:
   - Generate failure narrative: "You finish searching. No {target} found."
2. If undirected sweep:
   - Generate summary: "You finish searching the room."
   - List discovered items (if any)
3. Clean up state
4. Transition to IDLE

**Exit Conditions:**
- Immediately transitions to IDLE after actions complete

**Duration:** End of current turn

---

### INTERRUPTED
**Description:** Player issued a new command mid-search. Abort cleanly.

**Properties:**
- `_state.active = false` (immediately)
- Turn cost applied only for completed steps

**Actions:**
1. Output interruption message: "[Search interrupted]"
2. Apply turn cost for `current_step` (steps already taken)
3. Clean up state (clear queue, reset counters)
4. Transition to IDLE
5. Allow new command to process

**Exit Conditions:**
- Immediately transitions to IDLE

**Duration:** Instantaneous (same turn as interruption)

**Design Note:** Only completed steps cost turns. If interrupted during step 3, player pays for 2 completed steps, not 3.

---

## State Transitions

### Transition Table

| From State    | Event               | To State     | Turn Cost | Notes |
|---------------|---------------------|--------------|-----------|-------|
| IDLE          | `search()` called   | INITIALIZING | 0         | Same turn |
| IDLE          | `find()` called     | INITIALIZING | 0         | Same turn |
| INITIALIZING  | Queue built         | SEARCHING    | 0         | Same turn |
| SEARCHING     | `tick()` called     | STEP         | 1         | Each step = 1 turn |
| STEP          | Target found        | FOUND        | 0         | Completes this turn |
| STEP          | Queue exhausted     | EXHAUSTED    | 0         | Completes this turn |
| STEP          | More to search      | SEARCHING    | 0         | Continue next turn |
| SEARCHING     | New command         | INTERRUPTED  | 0         | Immediate abort |
| STEP          | New command         | INTERRUPTED  | 0         | Immediate abort |
| FOUND         | (automatic)         | IDLE         | 0         | Same turn |
| EXHAUSTED     | (automatic)         | IDLE         | 0         | Same turn |
| INTERRUPTED   | (automatic)         | IDLE         | 0         | Same turn |

---

## Game Loop Integration

### Loop Structure

```lua
-- In loop/init.lua
function loop.tick(ctx)
  -- 1. Check for player input
  local input = io.read()
  
  -- 2. If search is active and new input arrives, interrupt it
  if search.is_searching() and input then
    search.abort(ctx)
    -- Fall through to process new command
  end
  
  -- 3. Process search step if active and no new input
  if search.is_searching() and not input then
    local continue = search.tick(ctx)
    if not continue then
      -- Search finished this turn
      return
    end
  end
  
  -- 4. Process new command if present
  if input then
    local verb, args = parser.parse(input)
    handlers[verb](ctx, args)
  end
  
  -- 5. Tick injuries, clock, FSMs, etc.
  injuries.tick(ctx)
  time.tick(ctx)
  fsm.tick_all(ctx)
end
```

### Interruption Detection

The loop checks for new player input **before** calling `search.tick()`. If input exists and search is active:
1. Call `search.abort(ctx)` immediately
2. Search transitions to INTERRUPTED → IDLE
3. New command processes normally

---

## State Data Structure

```lua
-- In init.lua
_state = {
  active = false,              -- Is search currently running?
  target = nil,                -- What we're looking for (nil = sweep)
  scope = nil,                 -- Where we're searching (nil = full room)
  queue = {},                  -- Ordered list of {object_id, depth, is_container}
  current_index = 1,           -- Current position in queue
  current_step = 0,            -- Number of steps taken (turn counter)
  found_items = {},            -- Objects discovered so far
  room_id = nil,               -- Which room is being searched
  is_goal_search = false,      -- Goal-oriented search?
  goal_type = nil,             -- "action" | "property" (if goal search)
  goal_value = nil,            -- e.g., "light" | "sharp" (if goal search)
}
```

### State Cleanup

When transitioning to IDLE, all state is reset:

```lua
function _reset_state()
  _state.active = false
  _state.target = nil
  _state.scope = nil
  _state.queue = {}
  _state.current_index = 1
  _state.current_step = 0
  _state.found_items = {}
  _state.room_id = nil
  _state.is_goal_search = false
  _state.goal_type = nil
  _state.goal_value = nil
end
```

---

## Example: Full Search Workflow

### Scenario: "search for matchbox" in dark bedroom

**Turn 0: IDLE → INITIALIZING → SEARCHING**
```
> search for matchbox
You begin searching for the matchbox...

[State: INITIALIZING]
- Build queue: [bed, nightstand_top, nightstand_drawer, vanity, wardrobe]
- target = "matchbox"
- current_step = 0

[State: SEARCHING]
- Waiting for first tick
```

**Turn 1: SEARCHING → STEP → SEARCHING**
```
[State: STEP]
- Examine bed
- Not a container
- No matchbox found
- current_step = 1

[Output:]
You feel the edge of a large four-poster bed. Nothing there.

[State: SEARCHING]
- current_index = 2 (nightstand_top next)
```

**Turn 2: SEARCHING → STEP → SEARCHING**
```
[State: STEP]
- Examine nightstand_top (surface)
- Check for matchbox
- Not found on surface
- current_step = 2

[Output:]
You reach out to a small nightstand. Nothing on top.

[State: SEARCHING]
- current_index = 3 (nightstand_drawer next)
```

**Turn 3: SEARCHING → STEP → FOUND → IDLE**
```
[State: STEP]
- Examine nightstand_drawer (container)
- is_locked = false, is_open = false
- Call containers.open()
- Check contents: ["matchbox", "candle"]
- Target found!
- current_step = 3

[Output:]
It has a drawer... you pull it open.
Inside, your fingers find: a small matchbox.

You have found: a small matchbox.

[State: FOUND]
- ctx.last_noun = "matchbox"
- Output completion message

[State: IDLE]
- _reset_state() called
- Ready for next command
```

**Result:**
- 3 turns elapsed
- Injuries ticked 3 times
- Clock advanced 3 times
- Nightstand drawer now permanently open
- Player can now type "take it" or "pick up" (references matchbox)

---

## Example: Interrupted Search

**Turn 0-1: Start search**
```
> search for torch
You begin searching for the torch...

[Turn 1: STEP]
You feel the edge of a bed — nothing there.
```

**Turn 2: Player interrupts**
```
> look
[Search interrupted]

[State: INTERRUPTED]
- current_step = 1 (only completed step 1)
- Apply turn cost: 1 turn
- _reset_state()
- Transition to IDLE

[State: IDLE]
- Process "look" command normally
```

**Result:**
- Only 1 turn elapsed (1 completed step)
- Injuries ticked 1 time
- Clock advanced 1 time
- Search memory: bed marked as searched
- Player in full control again

---

## Turn Cost Accounting

### During Normal Search
Each STEP state costs **1 turn**:
- Injuries tick
- Clock advances
- NPCs act (if implemented)
- Weather changes (if implemented)

### During Interruption
Only **completed steps** cost turns:
- If interrupted during step 3, pay for steps 1-2 (not 3)
- Step currently being processed is NOT charged

### On Completion
No additional turn cost beyond steps taken:
- FOUND state: 0 turns
- EXHAUSTED state: 0 turns
- Turn cost = number of STEP states entered

---

## State Persistence

### Within a Session
Search state is volatile — stored in module-local `_state` variable:
- Lives only while game is running
- Cleared on game exit

### Across Sessions
Search state is NOT persisted:
- Cannot save mid-search
- If player saves during search, search is aborted
- On load, system starts in IDLE

### Search Memory Persistence
**Search memory** (what's been searched) IS persisted:
- Stored on room object: `room.searched_objects = {bed = true, nightstand = true}`
- Saved to disk with room state
- Allows "you've already searched here" optimization

---

## Error Handling

### Invalid State Transitions
If an unexpected state transition is attempted:
```lua
function _transition(from_state, to_state)
  if not _valid_transition(from_state, to_state) then
    error("Invalid search state transition: " .. from_state .. " -> " .. to_state)
  end
  _state.current = to_state
end
```

### Empty Queue
If queue is empty after initialization:
```lua
-- In INITIALIZING state
if #queue == 0 then
  output("There's nothing to search here.")
  _transition("INITIALIZING", "IDLE")
  return
end
```

### Circular Containment
Traverse depth is limited to prevent infinite loops:
```lua
-- In traverse.expand_object()
if depth > 5 then
  warn("Max search depth exceeded for " .. object.id)
  return {}  -- Stop recursion
end
```

---

## Testing Requirements

### State Transition Tests
- `test_idle_to_searching` — Normal search start
- `test_searching_to_found` — Target found mid-search
- `test_searching_to_exhausted` — Queue fully traversed
- `test_searching_to_interrupted` — Player aborts mid-search
- `test_interrupted_turn_cost` — Only completed steps charged

### Turn Cost Tests
- `test_turn_cost_per_step` — Each step = 1 turn
- `test_injury_ticking` — Injuries worsen during search
- `test_clock_advance` — Time moves forward
- `test_interrupted_partial_cost` — Partial turn cost on abort

### Context Setting Tests
- `test_found_sets_context` — last_noun set correctly
- `test_context_persists` — Context survives until next noun
- `test_pronoun_resolution` — "it" resolves to found object

### Edge Case Tests
- `test_empty_room_search` — No objects to search
- `test_all_locked_containers` — Can't open anything
- `test_rapid_commands` — Multiple searches in sequence
- `test_search_during_search` — Start new search mid-search (should abort first)

# Source: docs/architecture/engine/search/data-model.md

# Search Data Model

**Module:** `src/engine/search/`  
**Status:** Design Phase  

## Overview

This document defines all data structures used by the search/find engine, including search queue format, search memory, active search state, and room metadata requirements.

---

## Active Search State

**Location:** Module-local variable in `src/engine/search/init.lua`  
**Persistence:** Volatile (not saved to disk)  
**Scope:** Single active search at a time (global to search module)

```lua
_state = {
  -- Core flags
  active = false,              -- Is a search currently running?
  
  -- Search parameters
  target = nil,                -- What we're looking for (string or nil)
                               -- nil = undirected sweep
                               -- "matchbox" = targeted search
  
  scope = nil,                 -- Where we're searching (object ID or nil)
                               -- nil = full room
                               -- "nightstand" = scoped to that object
  
  -- Queue and position
  queue = {},                  -- Ordered list of search queue entries
                               -- (see SearchQueueEntry below)
  
  current_index = 1,           -- Current position in queue (1-indexed)
  
  current_step = 0,            -- Number of steps taken this search
                               -- (used for turn cost on interruption)
  
  -- Results
  found_items = {},            -- List of discovered object IDs
                               -- (accumulated during sweep)
  
  -- Location
  room_id = nil,               -- Which room is being searched
                               -- (validates we don't cross rooms)
  
  -- Goal-oriented search (TBD)
  is_goal_search = false,      -- Is this a goal-oriented search?
  goal_type = nil,             -- "action" | "property"
  goal_value = nil,            -- e.g., "light", "sharp", "cut"
  goal_context = nil,          -- Additional context (e.g., "the candle")
}
```

### Field Details

**active** (boolean)
- `true` when search is in SEARCHING or STEP state
- `false` when IDLE, FOUND, EXHAUSTED, INTERRUPTED
- Used by `is_searching()` to determine if search is running

**target** (string | nil)
- `nil` for undirected sweep: "search" or "search the room"
- String for targeted search: "search for matchbox"
- Matched against object IDs, names, and aliases

**scope** (string | nil)
- `nil` for full room search
- Object ID for scoped search: "search nightstand"
- Queue builder filters to just this object and its contents

**queue** (list of SearchQueueEntry)
- Built during INITIALIZING state
- Ordered by proximity (closest to farthest)
- Each entry represents one searchable location (surface or container)

**current_index** (integer)
- 1-indexed position in queue
- Incremented after each STEP
- When `current_index > #queue`, search is exhausted

**current_step** (integer)
- Count of completed steps (turn counter)
- Used to calculate turn cost on interruption
- Reset to 0 when search starts

**found_items** (list of strings)
- Accumulates discovered object IDs during sweep
- Used for summary output on EXHAUSTED state
- Empty for targeted search (stops on first match)

**room_id** (string)
- Set during INITIALIZING from `ctx.current_room`
- Validates we don't accidentally cross rooms
- Search never leaves the starting room

**is_goal_search** (boolean)
- `true` for "find something that can light"
- `false` for literal searches
- Triggers goal matcher instead of name matching

**goal_type** (string | nil)
- `"action"` for "find something that can [verb]"
- `"property"` for "find something [adjective]"
- Determines which goal matching strategy to use

**goal_value** (string | nil)
- The action or property being sought
- e.g., "light", "cut", "sharp", "flammable"

**goal_context** (string | nil)
- Additional context from query
- e.g., "find something that can light the candle" → goal_context = "candle"
- May be used by GOAP planner (if implemented)

---

## SearchQueueEntry

**Format:** Each entry in the search queue

```lua
{
  object_id = string,          -- Object identifier (e.g., "nightstand_top")
  
  type = string,               -- "surface" | "container" | "object"
                               -- Determines search behavior
  
  depth = integer,             -- Nesting depth (0 = room level, 1 = inside furniture, 2 = drawer in furniture, etc.)
                               -- Max depth should be limited (5?)
  
  parent_id = string | nil,    -- Parent object ID (nil for room-level objects)
                               -- Used for narrative context
  
  is_container = boolean,      -- Does this entry have contents to search?
  
  is_locked = boolean,         -- Is it locked? (containers only)
                               -- If true, skip with narrative note
  
  is_open = boolean,           -- Is it already open? (containers only)
                               -- If false, auto-open during search
  
  surface_name = string | nil, -- For surfaces: "top", "shelf", "underside"
                               -- Used in narrative generation
}
```

### Example Queue

For a bedroom with bed, nightstand (with drawer), and vanity:

```lua
queue = {
  -- Room-level objects (depth 0)
  {
    object_id = "bed",
    type = "object",
    depth = 0,
    parent_id = nil,
    is_container = false,
    is_locked = false,
    is_open = false,
    surface_name = nil,
  },
  
  -- Nightstand surfaces come first (depth 0)
  {
    object_id = "nightstand_top",
    type = "surface",
    depth = 0,
    parent_id = "nightstand",
    is_container = false,
    is_locked = false,
    is_open = false,
    surface_name = "top",
  },
  
  -- Then nightstand containers (depth 1)
  {
    object_id = "nightstand_drawer",
    type = "container",
    depth = 1,
    parent_id = "nightstand",
    is_container = true,
    is_locked = false,
    is_open = false,
    surface_name = "drawer",
  },
  
  -- Vanity (depth 0)
  {
    object_id = "vanity",
    type = "object",
    depth = 0,
    parent_id = nil,
    is_container = false,
    is_locked = false,
    is_open = false,
    surface_name = nil,
  },
}
```

---

## Room Proximity Metadata

**Location:** Room definition in `src/meta/rooms/`  
**Persistence:** Static (defined in room files)  
**Purpose:** Defines search order for objects (closest to farthest)

```lua
-- Example: bedroom.lua
return {
  id = "bedroom",
  name = "Master Bedroom",
  description = "A spacious bedroom with morning light filtering through curtains.",
  
  -- REQUIRED for search/find functionality
  proximity_list = {
    "bed",           -- Player is likely on this (closest)
    "nightstand",    -- Right beside bed
    "vanity",        -- Across from bed
    "wardrobe",      -- Corner of room
    "dresser",       -- Against wall
    "bookshelf",     -- Far corner (farthest)
  },
  
  -- Furniture objects
  furniture = {
    bed = { /* ... */ },
    nightstand = {
      -- Nightstand HAS surfaces and containers
      surfaces = {"top", "shelf"},
      containers = {"drawer"},
      -- Container properties
      drawer = {
        is_container = true,
        is_locked = false,
        is_open = false,
        contains = {"matchbox", "candle"},
      },
    },
    vanity = { /* ... */ },
    wardrobe = { /* ... */ },
    dresser = { /* ... */ },
    bookshelf = { /* ... */ },
  },
  
  -- Other room properties...
}
```

### Proximity List Format

**Type:** Ordered list of object IDs (strings)

**Rules:**
1. **Designer-defined** — Order is a design decision, not calculated
2. **Closest to farthest** — Start with objects player is near/on
3. **All searchable objects** — Must include all furniture with contents
4. **Room-relative** — Order may differ by room even for same furniture type
5. **Fixed** — Does not change during gameplay

**Design Intent:**
- Allows designers to shape discovery narrative
- Predictable for players (learn room layouts)
- Optimizes performance (no runtime distance calculation)

---

## Object Searchable Metadata

**Location:** Object definitions in `src/meta/objects/`  
**Purpose:** Defines how objects are searched (surfaces, containers, parts)

```lua
-- Example: nightstand.lua
return {
  id = "nightstand",
  name = "small nightstand",
  
  -- Surfaces (searched first, in order)
  surfaces = {
    "top",        -- Searched first
    "shelf",      -- Then shelf
  },
  
  -- Nested containers (searched after surfaces, in order)
  containers = {
    "drawer",     -- Then drawer
  },
  
  -- Drawer properties
  drawer = {
    id = "nightstand_drawer",
    name = "nightstand drawer",
    is_container = true,
    is_locked = false,
    is_open = false,
    
    -- Drawer contents (visible when opened)
    contains = {"matchbox", "candle"},
  },
  
  -- ... other properties ...
}
```

### Surface Types

Common surface types (narrative-friendly):
- `"top"` — Top surface of object
- `"shelf"` | `"shelves"` — Horizontal storage planes
- `"underside"` — Bottom of object (e.g., under table)
- `"ledge"` — Narrow horizontal surface

### Container Properties

Required for containers:
- `is_container` — Boolean flag
- `is_locked` — Can search auto-open?
- `is_open` — Current state
- `contains` — List of object IDs (or empty list)

---

## Search Memory

**Location:** Stored on room object  
**Persistence:** Saved to disk with room state  
**Purpose:** Track what's been searched to optimize re-searches

```lua
-- On room object
room.search_memory = {
  -- Map of object_id -> boolean (has been searched)
  bed = true,
  nightstand_top = true,
  nightstand_drawer = true,
  vanity = false,  -- Not yet searched
  
  -- Timestamp of last full room search (optional)
  last_full_search = 1678900000,
  
  -- Search count per object (for learning system, optional)
  search_counts = {
    bed = 3,
    nightstand_drawer = 5,
  },
}
```

### API

```lua
-- Check if object has been searched
search.has_been_searched(room_id, object_id)
  -- Returns: boolean

-- Mark object as searched
search.mark_searched(room_id, object_id)
  -- Modifies room.search_memory[object_id] = true

-- Clear search memory for room (optional)
search.clear_memory(room_id)
  -- Resets room.search_memory = {}
```

### Design Intent

**Optimization:**
- Skip already-searched objects on re-search
- "You've already searched the bed" message

**Player learning:**
- Track search counts per object
- Could reduce turn cost for familiar locations (future feature)

**Realism:**
- Player doesn't re-search same location every time
- "I already looked there" behavior

---

## Goal-Oriented Query Structure

**Format:** Parsed from natural language query

```lua
-- Example: "find something that can light the candle"
{
  type = "action",             -- "action" | "property"
  value = "light",             -- Action verb or property name
  context = "candle",          -- Optional target context
  original_query = "find something that can light the candle",
}

-- Example: "find something sharp"
{
  type = "property",
  value = "sharp",
  context = nil,
  original_query = "find something sharp",
}
```

### Parsing Rules

**Action-based:**
- Pattern: "something that can [verb]"
- Extract: verb → goal_value

**Property-based:**
- Pattern: "something [adjective]"
- Extract: adjective → goal_value

**With context:**
- Pattern: "something that can [verb] [noun]"
- Extract: verb → goal_value, noun → context

---

## Object Property Schema (for Goal Matching)

**Option A: Property-Based Matching**

Objects define boolean properties:

```lua
-- Example: knife.lua
{
  id = "knife",
  name = "kitchen knife",
  
  -- Properties for goal matching
  is_sharp = true,
  is_cutting_tool = true,
  is_weapon = true,
  fire_source = false,
  is_writing_tool = false,
}

-- Example: matchbox.lua
{
  id = "matchbox",
  name = "small matchbox",
  
  fire_source = true,
  is_container = true,
  is_sharp = false,
  can_light = true,
}
```

**Option B: GOAP-Based Matching**

Objects define available actions (existing system):

```lua
-- Example: matchbox.lua
{
  id = "matchbox",
  name = "small matchbox",
  
  actions = {"open", "close", "light"},  -- Existing GOAP actions
}
```

Goal matcher uses GOAP planner to determine if object can achieve goal.

---

## Container State Persistence

**Important:** Containers opened during search **stay open**.

### Before Search
```lua
nightstand.drawer = {
  is_open = false,
  contains = {"matchbox", "candle"},
}
```

### After Search (drawer opened)
```lua
nightstand.drawer = {
  is_open = true,  -- ← CHANGED
  contains = {"matchbox", "candle"},
}
```

### Persistence
Container state is saved with room:
```lua
-- When saving room state
save_room(room)
  -- Includes all furniture states
  -- includes container is_open flags
```

On reload, drawers remain open if they were opened during search.

---

## Performance Considerations

### Queue Size
- Typical room: 5-10 furniture pieces
- Each piece: 1-3 surfaces + 0-2 containers
- Expected queue size: 15-30 entries
- Max depth: 5 levels (to prevent infinite recursion)

### Memory Usage
- Active search state: ~1 KB
- Search memory per room: ~500 bytes (50 objects × 10 bytes per entry)
- Proximity metadata per room: ~200 bytes (20 objects × 10 bytes per ID)

### Disk Persistence
Only search memory is persisted:
- Stored in room state file
- Updated on search completion
- Small enough to save frequently

---

## Example: Full Data Flow

### Initial State
```lua
-- Player is in bedroom
ctx.current_room = "bedroom"

-- Search state is idle
_state.active = false

-- Room has proximity list
rooms["bedroom"].proximity_list = {"bed", "nightstand", "vanity"}

-- Room has no search memory yet
rooms["bedroom"].search_memory = {}
```

### Command: "search for matchbox"
```lua
-- Verb handler calls search module
search.find(ctx, "matchbox", nil)

-- INITIALIZING state
_state = {
  active = true,
  target = "matchbox",
  scope = nil,
  queue = {
    {object_id = "bed", type = "object", depth = 0, ...},
    {object_id = "nightstand_top", type = "surface", depth = 0, ...},
    {object_id = "nightstand_drawer", type = "container", depth = 1, ...},
    {object_id = "vanity", type = "object", depth = 0, ...},
  },
  current_index = 1,
  current_step = 0,
  room_id = "bedroom",
  found_items = {},
  is_goal_search = false,
}

-- Transition to SEARCHING
```

### Turn 1: First Step
```lua
-- Game loop calls search.tick()

-- STEP state
-- Examine queue[1] = bed
-- No matchbox found
-- Mark as searched

rooms["bedroom"].search_memory["bed"] = true

-- Increment
_state.current_index = 2
_state.current_step = 1

-- Output: "You feel the edge of a bed. Nothing there."

-- Back to SEARCHING
```

### Turn 3: Found
```lua
-- STEP state
-- Examine queue[3] = nightstand_drawer
-- is_container = true, is_locked = false, is_open = false
-- Call containers.open()
-- Check contents: ["matchbox", "candle"]
-- Match found!

-- Update container state
nightstand.drawer.is_open = true

-- Update search memory
rooms["bedroom"].search_memory["nightstand_drawer"] = true

-- Set context
ctx.last_noun = "matchbox"

-- Output:
-- "It has a drawer... you pull it open."
-- "Inside, your fingers find: a small matchbox."
-- "You have found: a small matchbox."

-- Transition to FOUND → IDLE
_state.active = false
_reset_state()
```

### Final Persistent State
```lua
-- Room state (saved to disk)
rooms["bedroom"].search_memory = {
  bed = true,
  nightstand_top = true,
  nightstand_drawer = true,
}

-- Container state (saved to disk)
nightstand.drawer.is_open = true

-- Context (volatile, not saved)
ctx.last_noun = "matchbox"
```

---

## Testing Requirements

### Data Structure Tests
- `test_queue_entry_format` — Valid queue entries created
- `test_proximity_list_required` — Error if room missing proximity_list
- `test_search_memory_persistence` — Memory saved with room state
- `test_container_state_persistence` — Opened containers stay open

### Data Validation Tests
- `test_invalid_scope` — Error on non-existent scope
- `test_max_depth_limit` — Queue stops at depth 5
- `test_circular_containment` — No infinite loops

### Performance Tests
- `test_large_room_queue_size` — 50+ objects handled efficiently
- `test_deep_nesting` — 5 levels of containers
- `test_search_memory_overhead` — Memory usage reasonable

# Source: docs/architecture/engine/search/parser-integration.md

# Search Parser Integration

**Module:** `src/engine/search/` + `src/engine/parser/`  
**Status:** Design Phase  

## Overview

This document describes how the parser pipeline handles search/find syntax patterns and feeds them into the search engine module.

**Key Principle:** Verb handlers stay **thin** — they parse syntax and delegate to `search.search()` or `search.find()`. All logic lives in the search module.

---

## Syntax Patterns

### Basic Patterns

| Pattern | Example | Type | Target | Scope |
|---------|---------|------|--------|-------|
| `search` | "search" | sweep | nil | nil |
| `search around` | "search around" | sweep | nil | nil |
| `search the room` | "search the room" | sweep | nil | nil |
| `search for [target]` | "search for matchbox" | targeted | "matchbox" | nil |
| `find [target]` | "find matchbox" | targeted | "matchbox" | nil |
| `search [scope]` | "search nightstand" | scoped sweep | nil | "nightstand" |

### Compound Patterns

| Pattern | Example | Type | Target | Scope |
|---------|---------|------|--------|-------|
| `search [scope] for [target]` | "search the nightstand for the matchbox" | scoped targeted | "matchbox" | "nightstand" |
| `find [target] in [scope]` | "find the matchbox in the nightstand" | scoped targeted | "matchbox" | "nightstand" |
| `search [scope] for [target]` | "search nightstand for matches" | scoped targeted | "matches" | "nightstand" |

### Goal-Oriented Patterns (TBD)

| Pattern | Example | Type | Goal Type | Goal Value |
|---------|---------|------|-----------|------------|
| `find something that can [action]` | "find something that can light the candle" | goal-action | "action" | "light" |
| `find something [property]` | "find something sharp" | goal-property | "property" | "sharp" |
| `find something to [verb]` | "find something to write with" | goal-action | "action" | "write" |

---

## Parser Pipeline

### Tier 1: Preprocessor

**Location:** `src/engine/parser/preprocess.lua`

**Normalizations:**
- `"search around"` → `"search"`
- `"look for X"` → `"find X"` (semantic mapping: visual → general search)
- `"search the room"` → `"search"`
- Strip articles: `"the matchbox"` → `"matchbox"`

```lua
-- In preprocess.lua
function preprocess(input)
  local normalized = input:lower()
  
  -- Normalize search variants
  normalized = normalized:gsub("search around", "search")
  normalized = normalized:gsub("search the room", "search")
  
  -- Map "look for" to "find"
  normalized = normalized:gsub("look for ", "find ")
  
  -- Strip articles
  normalized = normalized:gsub(" the ", " ")
  normalized = normalized:gsub(" a ", " ")
  normalized = normalized:gsub(" an ", " ")
  
  return normalized
end
```

### Tier 2: Pattern Matching

**Location:** `src/engine/parser/init.lua`

Extract verb, target, and scope from normalized input:

```lua
-- In parser/init.lua
function parse_search_command(input)
  local verb, target, scope
  
  -- Pattern: "search [scope] for [target]"
  verb, scope, target = input:match("^(search) (%S+) for (.+)$")
  if verb then
    return {verb = "search", target = target, scope = scope}
  end
  
  -- Pattern: "find [target] in [scope]"
  verb, target, scope = input:match("^(find) (%S+) in (.+)$")
  if verb then
    return {verb = "find", target = target, scope = scope}
  end
  
  -- Pattern: "search for [target]"
  verb, target = input:match("^(search) for (.+)$")
  if verb then
    return {verb = "search", target = target, scope = nil}
  end
  
  -- Pattern: "find [target]"
  verb, target = input:match("^(find) (.+)$")
  if verb then
    return {verb = "find", target = target, scope = nil}
  end
  
  -- Pattern: "search [scope]"
  verb, scope = input:match("^(search) (.+)$")
  if verb then
    return {verb = "search", target = nil, scope = scope}
  end
  
  -- Pattern: "search" (bare)
  verb = input:match("^(search)$")
  if verb then
    return {verb = "search", target = nil, scope = nil}
  end
  
  return nil  -- Not a search command
end
```

### Tier 3: Goal-Oriented Parsing (TBD)

Extract goal type and value from natural language:

```lua
-- In parser/goals.lua (NEW)
function parse_goal_query(target)
  -- Pattern: "something that can [action]"
  local action = target:match("something that can (%w+)")
  if action then
    return {type = "action", value = action}
  end
  
  -- Pattern: "something that can [action] [context]"
  local action, context = target:match("something that can (%w+) (.+)")
  if action then
    return {type = "action", value = action, context = context}
  end
  
  -- Pattern: "something [property]"
  local property = target:match("something (%w+)")
  if property then
    return {type = "property", value = property}
  end
  
  -- Pattern: "something to [verb]"
  local verb = target:match("something to (%w+)")
  if verb then
    return {type = "action", value = verb}
  end
  
  return nil  -- Not a goal query
end
```

---

## Scope Resolution

**Purpose:** Convert scope string into object ID or validate it exists.

```lua
-- In verbs/init.lua or parser/init.lua
function resolve_scope(ctx, scope_str)
  if not scope_str then
    return nil  -- Full room search
  end
  
  -- Find object in current room
  local room = registry.get(ctx.current_room)
  local object = find_visible(ctx, scope_str)
  
  if not object then
    output("You don't see a " .. scope_str .. " here.")
    return false  -- Error
  end
  
  return object.id
end
```

### Scope Examples

| Input | Scope String | Resolved ID | Notes |
|-------|--------------|-------------|-------|
| "search nightstand" | "nightstand" | "nightstand" | Direct match |
| "search the small nightstand" | "nightstand" | "nightstand" | After article stripping |
| "search bed" | "bed" | "bed" | Simple match |
| "search drawer" | "drawer" | "nightstand_drawer" | Finds nested container |

---

## Target Resolution

**Purpose:** Convert target string into search parameter (literal or fuzzy).

### Exact Matching
Target matches object ID or name exactly:
```lua
-- "matchbox" → finds object with id="matchbox" or name="matchbox"
```

### Fuzzy Matching
Target matches objects that **contain** the target:
```lua
-- "matches" → finds "matchbox" which contains "match" objects
-- "match" → finds "match" inside "matchbox" inside "drawer"
```

### Fuzzy Resolution Algorithm

```lua
-- In search/traverse.lua
function matches_target(object, target, registry)
  -- Exact ID match
  if object.id == target then
    return true
  end
  
  -- Exact name match
  if object.name == target then
    return true
  end
  
  -- Substring match in name
  if object.name:find(target) then
    return true
  end
  
  -- If object is container, check contents
  if object.is_container then
    for _, child_id in ipairs(object.contains or {}) do
      local child = registry.get(child_id)
      if matches_target(child, target, registry) then
        return true
      end
    end
  end
  
  return false
end
```

**Example:**
- Target: "matches"
- Drawer contains: ["matchbox", "candle"]
- Matchbox contains: ["match", "match", "match", ...]
- Result: Drawer matches target (fuzzy match through nested contents)

---

## Context Setting

**Purpose:** Found objects become the target for follow-up commands.

### Context Variable
```lua
ctx.last_noun = object_id
```

### Follow-Up Resolution
After finding an object, bare commands resolve to it:

```lua
-- Sequence:
> find matchbox
You have found: a small matchbox.

[ctx.last_noun = "matchbox"]

> take it
[Parser resolves "it" → ctx.last_noun → "matchbox"]
You take the matchbox.

> open it
[Still resolves to "matchbox"]
You open the matchbox.
```

### Context Persistence
Context persists until:
1. New object found (replaces `last_noun`)
2. Player moves to different room (clears context)
3. Player examines different object (updates `last_noun`)

---

## Multi-Command Chaining

**Purpose:** Search results feed into subsequent commands in a chain.

### Parser Support
Multi-command separator: `,` or `and`

```lua
-- Example: "search for a match, light it and light the candle"
-- Parses into:
[
  {verb = "search", target = "match", scope = nil},
  {verb = "light", target = "it", scope = nil},  -- "it" = match
  {verb = "light", target = "candle", scope = nil},
]
```

### Context Flow
1. First command (`search for a match`) executes
   - Sets `ctx.last_noun = "match"`
2. Second command (`light it`) resolves `"it"` to `ctx.last_noun`
   - Lights the match
3. Third command (`light candle`) uses explicit target
   - Uses lit match (held) to light candle

### Example Workflow

**Input:** `"search for a match, take it, light it, light the candle"`

**Parsed:**
```lua
commands = {
  {verb = "search", target = "match"},
  {verb = "take", target = "it"},
  {verb = "light", target = "it"},
  {verb = "light", target = "candle"},
}
```

**Execution:**
```
Turn 1-3: Search for match (3 steps)
  → Found match in matchbox in drawer
  → ctx.last_noun = "match"

Turn 4: Take it
  → Resolves "it" → "match"
  → Take match from matchbox

Turn 5: Light it
  → Resolves "it" → "match"
  → Light match (now lit_match)
  → ctx.last_noun = "lit_match"

Turn 6: Light candle
  → Explicit target: "candle"
  → Use held match (fire_source) to light candle
```

**Total turns:** 6 (3 for search, 1 for each subsequent command)

---

## Verb Handler Implementation

### handlers["search"]

```lua
-- In verbs/init.lua
handlers["search"] = function(ctx, args)
  local target = args.target  -- May be nil (sweep)
  local scope = args.scope    -- May be nil (full room)
  
  -- Resolve scope if provided
  if scope then
    scope = resolve_scope(ctx, scope)
    if scope == false then
      return  -- Error already output
    end
  end
  
  -- Delegate to search module
  search.search(ctx, target, scope)
end
```

### handlers["find"]

```lua
-- In verbs/init.lua
handlers["find"] = function(ctx, args)
  local target = args.target  -- REQUIRED
  local scope = args.scope    -- Optional
  
  -- Validate target
  if not target or target == "" then
    output("Find what?")
    return
  end
  
  -- Check for goal-oriented query
  local goal = parse_goal_query(target)
  if goal then
    -- Goal-oriented search (TBD)
    search.find_goal(ctx, goal, scope)
    return
  end
  
  -- Resolve scope if provided
  if scope then
    scope = resolve_scope(ctx, scope)
    if scope == false then
      return
    end
  end
  
  -- Delegate to search module
  search.find(ctx, target, scope)
end
```

---

## Error Handling

### Missing Target (Find)
```lua
> find
Find what?
```

### Invalid Scope
```lua
> search the unicorn
You don't see a unicorn here.
```

### Meaningless Query
```lua
> find something
Find what? Be more specific.
```

### Empty Room
```lua
> search
There's nothing to search here.
```

---

## Parser Integration Points

### 1. Preprocessor
- Normalize search variants
- Strip articles
- Map "look for" → "find"

### 2. Pattern Matching
- Extract verb, target, scope
- Handle compound patterns
- Parse goal-oriented queries

### 3. Scope Resolution
- Convert scope string → object ID
- Validate object exists in room
- Handle nested containers

### 4. Target Resolution
- Exact matching
- Fuzzy matching (recursive)
- Goal matching (TBD)

### 5. Context Setting
- Set `ctx.last_noun` on discovery
- Enable pronoun resolution ("it", "them")
- Persist across commands

### 6. Multi-Command Chaining
- Parse comma-separated commands
- Pass context between commands
- Handle turn cost per command

---

## Testing Requirements

### Pattern Matching Tests
- `test_parse_search_bare` — "search"
- `test_parse_search_for_target` — "search for matchbox"
- `test_parse_find_target` — "find matchbox"
- `test_parse_search_scope_for_target` — "search nightstand for matchbox"
- `test_parse_find_target_in_scope` — "find matchbox in nightstand"
- `test_parse_search_scope` — "search nightstand"

### Scope Resolution Tests
- `test_resolve_scope_valid` — "nightstand" → "nightstand"
- `test_resolve_scope_invalid` — "unicorn" → error
- `test_resolve_scope_nested` — "drawer" → "nightstand_drawer"

### Target Resolution Tests
- `test_exact_match` — "matchbox" finds matchbox
- `test_fuzzy_match` — "matches" finds matchbox containing matches
- `test_recursive_fuzzy` — "match" finds match inside matchbox inside drawer

### Goal Parsing Tests
- `test_parse_goal_action` — "something that can light" → {type="action", value="light"}
- `test_parse_goal_property` — "something sharp" → {type="property", value="sharp"}
- `test_parse_goal_with_context` — "something that can light the candle" → includes context

### Context Setting Tests
- `test_found_sets_context` — Search sets `ctx.last_noun`
- `test_pronoun_resolution` — "it" resolves to `ctx.last_noun`
- `test_context_persists` — Context survives multiple commands
- `test_context_replaced` — New find replaces old context

### Multi-Command Tests
- `test_chain_search_take` — "search for X, take it"
- `test_chain_search_light` — "find match, light it, light candle"
- `test_chain_turn_cost` — Each command in chain costs turns correctly

---

## Integration with Existing Systems

### Verb System
- Search/find verbs registered in `handlers` table
- Thin handlers that delegate to search module
- Reuse existing verb dispatch infrastructure

### Parser System
- Extends pattern matching with search-specific patterns
- Reuses existing preprocessor
- Adds goal-oriented parsing (new)

### Context System
- Uses existing `ctx.last_noun` for pronoun resolution
- Reuses existing noun resolution logic
- Extends with fuzzy matching

### GOAP System (if goal-oriented search uses GOAP)
- Query GOAP planner to check if object can achieve goal
- Reuse existing GOAP action definitions
- No duplication of action metadata

---

## Performance Considerations

### Pattern Matching
- Sequential pattern matching is O(n) where n = number of patterns
- Keep pattern list short (~10 patterns)
- Most specific patterns first

### Scope Resolution
- O(1) for exact ID match
- O(n) for name search where n = objects in room
- Expected: n < 20 in typical room

### Target Fuzzy Matching
- O(n*m) where n = queue size, m = avg nesting depth
- Expected: n < 30, m < 5
- Total operations: < 150 per search

### Goal Parsing
- O(1) for regex matching
- No performance concerns

---

## Future Extensions

### Natural Language Questions
Support question syntax:
```
> where is the matchbox?
[Internally: "find matchbox"]
```

### Preposition Variations
Handle spatial prepositions:
```
> search under the bed
> search on top of the nightstand
> search inside the drawer
```

### Partial Result Suggestions
When goal-oriented search finds multiple matches:
```
> find something that can light
You found several things:
- A matchbox
- A candle (but it needs to be lit first)
- A lighter
Which did you mean?
```

---

## Example: Full Parser Flow

**Input:** `"search the nightstand for matches"`

**Step 1: Preprocessor**
```
"search the nightstand for matches"
→ strip "the"
→ "search nightstand for matches"
```

**Step 2: Pattern Matching**
```
Pattern: "search [scope] for [target]"
Match: verb="search", scope="nightstand", target="matches"
```

**Step 3: Scope Resolution**
```
resolve_scope(ctx, "nightstand")
→ find_visible(ctx, "nightstand")
→ object_id = "nightstand"
```

**Step 4: Delegate to Search Module**
```lua
search.search(ctx, "matches", "nightstand")
```

**Step 5: Search Module Builds Queue**
```
Scope = "nightstand"
→ Filter room proximity list to nightstand subtree
→ Queue: ["nightstand_top", "nightstand_drawer"]
```

**Step 6: Traverse**
```
Turn 1: Check nightstand_top → no match
Turn 2: Check nightstand_drawer → open it → contains matchbox → matchbox contains matches → MATCH!
```

**Step 7: Set Context**
```
ctx.last_noun = "matchbox"  -- Or "match" depending on resolution
Output: "You have found: a small matchbox."
```

**Result:**
- 2 turns elapsed
- Drawer opened (persistent)
- Context set for follow-up command
- Player can now "take it" or "open it"
