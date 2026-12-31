# Player Plans Moved from Architecture Docs

Plans, unbuilt designs and checklists removed from `docs/architecture/player/`, in their original wording. Each top-level heading is the source path. Code samples are design sketches, not current code.

---

# docs/architecture/player/README.md

## Subsystems

| Subsystem | Doc | Status |
|---|---|---|
| **Player Model** | player-model.md | ✅ Implemented |
| **Movement** | player-movement.md | ✅ Implemented |
| **Sensory** | player-sensory.md | ✅ Implemented |
| **Health** | health.md | 🔷 Designed |
| **Injuries** | injuries.md | 🔷 Designed |
| **Inventory** | inventory.md | 🔷 Designed |
| **Appearance** | appearance-subsystem.md | 🔷 Designed |
| **Consciousness** | consciousness-state.md | 🔷 Designed |

## Player Entity Structure

```lua
    -- Inventory — first-class nested array of carried objects
    -- Nested because containers hold items (bag contains bandage contains nothing)
    inventory = {
        "brass-key",
        "oil-lantern",
        { id = "leather-bag", contents = { "bandage", "antidote-nightshade" } },
    },

    -- Active Effects (buffs, debuffs, environmental modifiers)
    effects = {},
```

---

# docs/architecture/player/inventory.md

## Overview

Inventory is a **first-class nested array** in `player.lua`. Objects the player is carrying are stored directly in this array. The engine mutates this array on pickup/drop. There is no external inventory system — the `inventory` array in `player.lua` IS the inventory.

**Core invariant:** The engine interacts with `player.lua` only. Inventory is part of the player's canonical mutable state, alongside injuries, effects, and visited rooms.

## Data Structure

```lua
player = {
    inventory = {
        -- Simple items: string IDs
        "brass-key",
        "oil-lantern",

        -- Containers: tables with id + contents (nested)
        {
            id = "leather-bag",
            contents = {
                "bandage",
                "antidote-nightshade",
            },
        },

        -- Containers can nest further
        {
            id = "backpack",
            contents = {
                "rope",
                {
                    id = "pouch",
                    contents = { "gold-coin", "silver-coin" },
                },
            },
        },
    },
}
```

### Entry Types

| Type | Format | Example |
|---|---|---|
| **Simple item** | `string` (object ID) | `"brass-key"` |
| **Container** | `table` with `id` and `contents` | `{ id = "leather-bag", contents = { ... } }` |

### Nesting Rules

- Containers have a `contents` array that can hold simple items or other containers.
- Nesting depth is theoretically unlimited but practically constrained by container definitions (a coin purse doesn't hold a sword).
- Container capacity and allowed categories are defined in the container object's `.lua` metadata (see containment system in [Object Core Principles](../../docs/architecture/meta/core-principles.md)).

## Engine Mutations

The engine mutates `player.inventory` directly. All inventory changes go through the engine — there is no intermediary system.

### Pickup (add to inventory)

When the player picks up an object from a room:

```lua
function engine.pickup(player, object_id, room)
    -- 1. Validate object exists in room
    local obj = room_find_object(room, object_id)
    if not obj then
        print("You don't see that here.")
        return false
    end

    -- 2. Validate player can carry it (weight, capacity, hands)
    if not can_carry(player, obj) then
        print("You can't carry that.")
        return false
    end

    -- 3. Remove from room
    room_remove_object(room, object_id)

    -- 4. Add to player inventory
    if obj.contents then
        -- Container: add as table with contents
        player.inventory[#player.inventory + 1] = {
            id = obj.id,
            contents = obj.contents or {},
        }
    else
        -- Simple item: add as string ID
        player.inventory[#player.inventory + 1] = obj.id
    end

    return true
end
```

### Drop (remove from inventory)

When the player drops an object:

```lua
function engine.drop(player, object_id, room)
    -- 1. Find in inventory (may be at top level or inside a container)
    local item, parent, index = inventory_find(player.inventory, object_id)
    if not item then
        print("You're not carrying that.")
        return false
    end

    -- 2. Remove from inventory array
    table.remove(parent, index)

    -- 3. Place in room
    room_add_object(room, object_id)

    return true
end
```

### Put In (move item into container)

```lua
function engine.put_in(player, item_id, container_id)
    -- 1. Find both in inventory
    local item, item_parent, item_index = inventory_find(player.inventory, item_id)
    local container = inventory_find_container(player.inventory, container_id)

    if not item then
        print("You're not carrying that.")
        return false
    end
    if not container then
        print("You don't have that container.")
        return false
    end

    -- 2. Validate container can hold this item
    local container_def = load_object_definition(container_id)
    if not container_allows(container_def, item_id) then
        print("That won't fit in there.")
        return false
    end

    -- 3. Move: remove from current location, add to container contents
    table.remove(item_parent, item_index)
    container.contents[#container.contents + 1] = item

    return true
end
```

### Take Out (remove item from container)

```lua
function engine.take_out(player, item_id, container_id)
    local container = inventory_find_container(player.inventory, container_id)
    if not container then
        print("You don't have that container.")
        return false
    end

    -- Find item inside container
    local item, parent, index = inventory_find(container.contents, item_id)
    if not item then
        print("That's not in there.")
        return false
    end

    -- Move to top-level inventory
    table.remove(parent, index)
    player.inventory[#player.inventory + 1] = item

    return true
end
```

## Inventory Traversal

Because inventory is nested, finding an item requires recursive search:

```lua
function inventory_find(inventory, target_id)
    for i, entry in ipairs(inventory) do
        if type(entry) == "string" and entry == target_id then
            return entry, inventory, i
        elseif type(entry) == "table" and entry.id == target_id then
            return entry, inventory, i
        elseif type(entry) == "table" and entry.contents then
            -- Recurse into container
            local found, parent, index = inventory_find(entry.contents, target_id)
            if found then return found, parent, index end
        end
    end
    return nil
end
```

### Finding containers specifically

```lua
function inventory_find_container(inventory, container_id)
    for _, entry in ipairs(inventory) do
        if type(entry) == "table" and entry.id == container_id and entry.contents then
            return entry
        elseif type(entry) == "table" and entry.contents then
            local found = inventory_find_container(entry.contents, container_id)
            if found then return found end
        end
    end
    return nil
end
```

## The `inventory` Verb

The `inventory` verb reads directly from `player.inventory` and renders a human-readable list:

```lua
function verb_inventory(player)
    if #player.inventory == 0 then
        print("You are carrying nothing.")
        return
    end

    print("You are carrying:")
    render_inventory(player.inventory, 1)
end

function render_inventory(items, depth)
    local indent = string.rep("  ", depth)
    for _, entry in ipairs(items) do
        if type(entry) == "string" then
            local obj_def = load_object_definition(entry)
            print(indent .. "- " .. obj_def.name)
        elseif type(entry) == "table" then
            local obj_def = load_object_definition(entry.id)
            print(indent .. "- " .. obj_def.name)
            if entry.contents and #entry.contents > 0 then
                print(indent .. "  (containing:)")
                render_inventory(entry.contents, depth + 1)
            end
        end
    end
end
```

**Example output:**

```
You are carrying:
  - a brass key
  - an oil lantern
  - a leather bag
    (containing:)
      - a clean linen bandage
      - a vial of nightshade antidote
```

## Integration with Other Systems

### Healing (Inventory → Injury System)

Healing items are carried in inventory. When a healing verb fires, the engine:

1. Finds the healing object in `player.inventory` (via `inventory_find`).
2. Reads the object's `.lua` metadata for `cures` field.
3. Calls `injury_system.try_heal()` with the object.
4. If consumable, removes the item from inventory.

```lua
-- Example: player uses "antidote-nightshade" from inventory
local item, parent, index = inventory_find(player.inventory, "antidote-nightshade")
if item then
    local obj_def = load_object_definition("antidote-nightshade")
    local healed = injury_system.try_heal(player, obj_def, "drink")
    if healed and obj_def.on_drink.consumable then
        table.remove(parent, index)  -- Remove consumed item
    end
end
```

### Cloud Persistence

`player.inventory` is persisted with the rest of `player.lua` each turn. On load, inventory is restored exactly as it was — including nested container structures.

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-INV001 | Inventory is a first-class array in player.lua | Single source of truth. Engine mutates one file. No external inventory system. |
| D-INV002 | Containers are nested tables with `contents` | Natural representation of "bag contains items." Recursive traversal is simple. |
| D-INV003 | Simple items are string IDs, containers are tables | Minimal representation. Strings are lightweight; tables only needed for nesting. |
| D-INV004 | Engine mutates inventory directly | No intermediary system. Pickup/drop are array insert/remove operations on player.lua. |

---

# docs/architecture/player/player-model.md

## Hand System

- Player can manually switch grip (LEFT/RIGHT commands, future)

## Wearable System

4. **Protection:** Armor reduces damage (Phase 2+)
5. **Tool Provision:** Gloves might provide grip bonus (Phase 2+)

## Skills System

**Skill Discovery:**
- Found manual, read it → learn skill
- NPC teaching → learn skill
- Puzzle solve with proper sequence → learn skill
- Practice (future): repeated tool use might grant skill (Phase 2+)

## Player State in Game State

**What's Persisted:**
- Player's hands and worn items
- Player's skills (learned state)
- Player's current room
- All mutated to cloud storage on each turn

**What's NOT Player-Specific:**
- Object definitions (shared across players in multi-player scenarios)
- Room layout (shared)
- Time (global clock)

## Design Rationale

5. **Cloud Persistence:** Player state survives cross-device play; enables analytics on character evolution

---

# docs/architecture/player/player-movement.md

## Exit System

**Exit Accessibility:**
- **One-Way Exits:** Can be traversable only from one direction (future)

---

# docs/architecture/player/appearance-subsystem.md

## Purpose

Technical specification for the player appearance composition engine — transforms player state into natural language descriptions for mirrors, multiplayer `look at`, and any future system that needs to describe what a player looks like.

## Output

A single composed string suitable for display. Example:

```
In the mirror, you see a pale figure in dented iron armor. A deep gash
runs along your left arm, partially wrapped in a bloodied bandage. Your
right hand grips a brass key. Your boots are caked with dried mud.
```

## Layer Architecture

| Order | Layer | Renderer Function | Examines |
|-------|-------|-------------------|----------|
| 4 | Hands | `render_hands(player)` | `player.hands[1]`, `player.hands[2]`, hand injuries, gloves |
| 5 | Legs | `render_legs(player)` | Leg injuries, worn leg armor (future) |
| 6 | Feet | `render_feet(player)` | `worn.feet`, foot injuries |

### Layer Registration (Extensibility)

The layer list is a plain Lua table. Adding a new body region (e.g., `render_back` for cloaks/backpacks) means appending a function to the table. No engine changes required.

## Object Metadata for Appearance

```lua
    appearance = {
        worn_description = "a battered iron helmet sits on your head",
        damaged_description = "a cracked iron helmet, its visor bent",
    },
```

## Injury Rendering Pipeline

### Stage 3: Treatment Check

If `injury.treatment` exists, the phrase includes the treatment:

| Treatment State | Phrase Fragment |
|----------------|-----------------|
| No treatment | (injury only) |
| `treatment.type == "bandage"`, injury still active | "wrapped in a bloodied bandage" |
| `treatment.type == "bandage"`, injury treated | "neatly bandaged" |
| Injury `_state == "treated"` | "a healing wound" |
| Injury `_state == "healed"` (terminal) | (skipped — injury will be removed) |

### Injury Type Metadata for Appearance

Injury definitions in `src/meta/injuries/` can declare optional appearance fields:

```lua
-- src/meta/injuries/bleeding.lua (appearance-relevant fields)
return {
    id = "bleeding",
    name = "Bleeding Wound",

    -- Appearance subsystem reads these
    appearance_noun = "gash",           -- used in composed phrase
    appearance_active = "bleeding freely",
    appearance_treated = "bound with cloth",
}
```

**Fallback:** If no appearance fields exist, the renderer uses `name` and generic phrasing.

## Integration Points

### Integration 2: `look at <player>` (Future — Multiplayer)

The same subsystem answers "what does another player look like?" by passing the target player's state:

```lua
-- Future multiplayer verb handler:
local appearance = require("engine.player.appearance")
local description = appearance.describe(target_player)
print("You see " .. target_player.name .. ". " .. description)
```

**Design for this now, implement later.** The subsystem takes ANY player state table — it doesn't assume "self." This is the key architectural decision that makes it reusable.

### Integration 3: Status/Health Command

The `health` / `status` verb can optionally call `appearance.describe()` to include visual state alongside injury listing. This is a future integration point — the appearance subsystem provides the "what you look like" complement to the injury system's "what's wrong with you."

## Natural Language Composition

**Target (natural):**
```
A battered iron helmet sits on your head, and a deep gash runs above
your right eye. Your torso is wrapped in bloodied leather armor.
```

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-APP001 | Appearance is an engine subsystem, not object logic | Reusable across mirrors, multiplayer, status commands. Objects just set the `is_mirror` flag. |
| D-APP004 | Subsystem takes any player state table | Future-proofs for multiplayer — same function describes self or another player. |

---

# docs/architecture/player/consciousness-state.md

## State Machine

| State | Player Can Act? | Injuries Tick? | Time Advances? | Description |
|-------|:---------------:|:--------------:|:--------------:|-------------|
| `waking` | ❌ No (transitional) | ❌ No | ❌ No | Brief narration state. Immediately transitions to `conscious`. |

### No Intermediate "Dazed" State

Per Wayne's design decision (2026-03-22 §4): binary conscious/unconscious only. No dazed, groggy, or semi-conscious state. Clean transitions. This may be revisited for multiplayer but is firm for single-player.

## Forced Tick (Unconscious Turn Processing)

### Tick Rate During Unconsciousness

**UI consideration:** The loop should include a brief delay between unconscious ticks (e.g., 500ms) so the player can read injury messages scrolling by. Without delay, 5 ticks would flash past instantly.

## Sleep + Injury Interaction

### Unified Inactivity Model

The only differences are:
- **Trigger:** Unconsciousness is forced (injury); sleep is voluntary (verb).
- **Duration:** Unconsciousness is turn-based (5-10 turns); sleep is time-based (hours).
- **Narration:** Different wake-up and death messages.
- **Interruption:** Sleep could be interrupted by events (future); unconsciousness always waits for timer.

## Wake-Up Event and Narration

### Wake-Up Flow

```
1. wake_timer reaches 0
2. consciousness.state = "waking"
3. handle_wake_up() runs:
   a. Compute time elapsed since unconscious_since
   b. Select narration based on cause
   c. Print wake-up text
   d. Print time-passage text
   e. Set consciousness.state = "conscious"
   f. Clear consciousness fields (cause, timer, unconscious_since)
4. Next loop iteration: normal gameplay resumes
```

### Wake-Up Narration

```lua
    -- Time passage
    if elapsed then
        print(string.format("About %s has passed.", format_duration(elapsed)))
    end
```

### Narration Quality

Wake-up text must be **cause-aware** and **state-aware**:
- If the player has active bleeding: mention blood
- If health is low: mention weakness
- If it's now a different time of day: mention light changes
- If the room changed (future — dragged by NPC): describe new surroundings

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-CONSC002 | No dazed/intermediate state | Wayne directive (2026-03-22). Binary conscious/unconscious. Clean transitions. Revisit for multiplayer. |

---

# docs/architecture/player/health.md

## Health Computation

### Rules

- `max_health` can be temporarily reduced by effects (e.g., disease caps max at 60). Derived health recomputes accordingly.

### Player.lua Structure (Health-Related Fields)

```lua
    effects = {},
```

## Death

### Behavior

Death is handled by the `on_death` engine hook (see [event handlers](../../docs/architecture/engine/event-handlers/README.md)):

1. All active injuries become irrelevant (player is dead).
2. The engine emits a death message (contextual to the cause).
3. Game over or respawn — determined by game mode configuration.

### Death Messages

If no specific death message is provided, the engine uses a generic fallback: `"You have died."`

## Status Bar

The terminal UI status bar computes health on read:

```
Health: 75/100 | Room: Kitchen | Injuries: bleeding (active), poisoned-nightshade (active)
```

## Cloud Persistence

Player injuries, inventory, effects, and `max_health` are persisted to cloud storage each turn. Health is NOT persisted — it is recomputed on load from the injury array.

---

# docs/architecture/player/injuries.md

## File Structure

```
src/meta/injuries/
├── bleeding.lua                  -- Laceration / open wound
├── poisoned-nightshade.lua       -- Nightshade poison (specific)
├── poisoned-spider-venom.lua     -- Spider venom (specific)
├── bruise.lua                    -- Blunt force trauma
├── burn.lua                      -- Thermal damage
├── infection.lua                 -- Wound infection (degenerative)
├── fracture.lua                  -- Broken bone
└── ...                           -- Extensible per game content
```

## Injury Types

### Type 3: Degenerative Damage

Damage accumulation accelerates over time. Each turn, `damage_per_tick` increases. Untreated, this kills faster and faster.

**Examples:** untreated infection, spreading disease, venom

```lua
-- src/meta/injuries/infection.lua
return {
    id = "infection",
    name = "Infection",
    category = "disease",
    damage_type = "degenerative",

    initial_state = "active",

    on_inflict = {
        initial_damage = 5,
        message = "The wound feels hot. Something is wrong.",
    },

    degenerative = {
        base_damage = 2,               -- Starting damage per tick
        increment = 1,                 -- Added to damage_per_tick each turn
        max_damage = 25,               -- Cap on per-tick accumulation rate
    },

    states = {
        active = {
            name = "infected wound",
            description = "The wound festers. Red lines spread from it.",
            on_feel = "Hot to the touch. Throbbing pain.",

            damage_per_tick = 2,       -- Starts low, scales via degenerative rules

            timed_events = {
                { event = "transition", delay = 10800, to_state = "severe" },
            },
        },

        severe = {
            name = "severe infection",
            description = "Fever. Chills. The infection is spreading fast.",

            damage_per_tick = 10,      -- Jumps on state change

            timed_events = {
                { event = "transition", delay = 3600, to_state = "fatal" },
            },
        },

        treated = {
            name = "treated infection",
            description = "Medicine fights the infection. Fever is breaking.",
            damage_per_tick = 0,

            timed_events = {
                { event = "transition", delay = 7200, to_state = "healed" },
            },
        },

        fatal = {
            name = "sepsis",
            description = "Organ failure. The infection has won.",
            terminal = true,
        },

        healed = {
            name = "cleared infection",
            description = "The infection is gone.",
            terminal = true,
        },
    },

    transitions = {
        {
            from = "active", to = "treated",
            verb = "use",
            requires_item_cures = "infection",
            message = "The medicine takes effect. The fever begins to break.",
            mutate = { damage_per_tick = 0 },
        },
        {
            from = "active", to = "severe",
            trigger = "auto",
            condition = "timer_expired",
            message = "The infection worsens dramatically.",
            mutate = { damage_per_tick = 10 },
        },
        {
            from = "severe", to = "treated",
            verb = "use",
            requires_item_cures = "infection",
            message = "Powerful medicine fights the severe infection.",
            mutate = { damage_per_tick = 0 },
        },
        {
            from = "severe", to = "fatal",
            trigger = "auto",
            condition = "timer_expired",
            message = "Sepsis. Your body gives out.",
        },
        {
            from = "treated", to = "healed",
            trigger = "auto",
            condition = "timer_expired",
            message = "The infection has cleared completely.",
        },
    },

    healing_interactions = {
        medicine        = { transitions_to = "treated", from_states = { "active" } },
        strong_medicine = { transitions_to = "treated", from_states = { "active", "severe" } },
    },
}
```

## Integration with Engine Systems

### FSM Engine Reuse

Injury FSMs use the **same FSM engine** as object FSMs. The `fsm.tick()`, `fsm.transition()`, `fsm.start_timer()`, and `fsm.tick_timers()` functions work on injury instances identically to object instances.

The only difference: injury instances live in `player.injuries[]` instead of the object registry. The engine loop iterates both.

### Engine Hook: `on_death`

When an injury reaches a `fatal` terminal state, or when accumulated injury damage makes derived health ≤ 0, the `on_death` engine hook fires (see [event handlers](../../docs/architecture/engine/event-handlers/README.md)).

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-INJURY004 | Injury FSM reuses object FSM engine | No duplicate state machine code. Same `fsm.tick()`, same timer system, same transition format. |
| D-INJURY006 | Fatal injury state triggers death independently of health | Even if derived health > 0, a fatal state (e.g., sepsis) is game over. Belt and suspenders. |

---

# docs/architecture/player/injury-targeting.md

## 2. Dual Binding: Bandage ↔ Injury

### On Apply (clean → applied)

```lua
    -- 5. Bandage stays in inventory but is marked in-use
    -- (engine skips in-use items for other APPLY commands)
```

### Engine Loop Integration

Each tick, the engine checks injury treatment status:

```lua
--- Called each tick for every active injury.
--- If injury has treatment with healing_boost, accelerate heal timer.
--- @param injury table — injury instance from player.injuries[]
--- @param elapsed number — seconds elapsed this tick (360)
function injury_system.tick_injury(injury, elapsed)
    -- Accumulate damage (0 if treated)
    injury.damage = injury.damage + (injury.damage_per_tick or 0)

    -- Tick heal timer (if injury has one)
    if injury._timer and not injury._timer.paused then
        local boost = 1
        if injury.treatment then
            boost = injury.treatment.healing_boost or 1
        end
        injury._timer.remaining = injury._timer.remaining - (elapsed * boost)

        if injury._timer.remaining <= 0 then
            -- Trigger timed auto-transition (e.g., treated → healed)
            injury_system.auto_transition(injury)
        end
    end
end
```

**Key:** `healing_boost = 2` means the heal timer counts down at 2× speed. A 40-turn heal becomes 20 turns with a bandage applied.

## 3. Removal: Unbinding Treatment

### Edge Cases

| Scenario | Behavior |
|---|---|
| Injury healed while bandage applied | Bandage auto-transitions to `soiled`. `applied_to` cleared. Injury removed from array. |
| Player drops bandage while applied | **Blocked.** Engine rejects DROP for items with `applied_to ~= nil`. |
| Player has two bandages on two wounds | Each bandage tracks its own `applied_to`. Removal targets the specified bandage. |
| Remove without specifying which bandage | If player has one applied bandage, auto-target. If multiple, disambiguate. |

## 4. Accumulation Damage Math

### Worked Examples

**Example 3: Bandage applied with healing_boost**

```
max_health = 100
injuries:
  bleeding-a7f3:
    damage = 20
    damage_per_tick = 0  (treated)
    treatment = { type = "bandage", healing_boost = 2 }
    _timer = { remaining = 14400 }  (40 turns to heal normally)

Each tick, timer decrements by: 360 seconds × healing_boost(2) = 720 effective seconds
Actual turns to heal: 14400 / 720 = 20 turns (half the normal time)

When timer expires → treated → healed (terminal)
Engine removes injury from player.injuries[]
health rises: 100 - 0 = 100 (injury damage gone)
Bandage auto-transitions to soiled (applied_to cleared)
```

## 5. Integration Checklist for Bart

### New Functions Required in `src/engine/injuries.lua`

| Function | Purpose |
|---|---|
| `injury_targeting.resolve(player, target_str, cures_list)` | Resolve player text → injury instance |
| `injury_targeting.format_options(treatable)` | Disambiguation prompt for multiple matches |
| `injury_treatment.apply(player, treatment_obj, injury)` | Dual-bind treatment to injury |
| `injury_treatment.remove(player, treatment_obj)` | Unbind treatment, transition bandage to soiled |
| `injury_system.compute_total_drain(player)` | Sum damage_per_tick across all injuries |
| `injury_system.tick_injury(injury, elapsed)` | Per-injury tick with healing_boost support |

### Verb Handler Changes

| Verb | Handler Change |
|---|---|
| `apply` / `use` | Call `injury_targeting.resolve()`, then `injury_treatment.apply()` |
| `remove` / `unwrap` | Find applied treatment in inventory, call `injury_treatment.remove()` |
| `wash` / `clean` | Check `requires_tool = "water_source"`, transition soiled → clean |
| `drop` | Block if `treatment_obj.applied_to ~= nil` |

### Data Flow Diagram

```
Player: "apply bandage to bleeding wound"
  │
  ├─ Parser → verb="apply", object="bandage", target="bleeding wound"
  │
  ├─ Engine: inventory_find(player.inventory, "bandage")
  │   └─ Found: bandage instance, _state = "clean"
  │
  ├─ Engine: injury_targeting.resolve(player, "bleeding wound", {"bleeding", "minor-cut"})
  │   └─ Found: bleeding-a7f3 in player.injuries[]
  │
  ├─ Engine: Validate bandage.cures contains injury.type ("bleeding" ∈ {"bleeding", "minor-cut"})
  │   └─ Pass
  │
  ├─ Engine: injury_treatment.apply(player, bandage, bleeding-a7f3)
  │   ├─ bandage.applied_to = "bleeding-a7f3"
  │   ├─ bandage._state = "applied"
  │   ├─ injury.treatment = { type="bandage", item_id="bandage", healing_boost=2 }
  │   ├─ injury._state = "treated"
  │   └─ injury.damage_per_tick = 0
  │
  └─ Output: "You press the bandage firmly against the wound and wrap it tight."
```

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-TARGET005 | `healing_boost` is a timer multiplier, not damage reduction | Accelerates healing time without changing the damage model. Clean separation of concerns. |
| D-TARGET007 | Drop blocked for applied treatments | Prevents "drop bandage" from silently orphaning the injury reference. Player must remove first, then drop. |

---

# docs/architecture/player/injury-template-example.md

## Canonical Example: `bleeding.lua`

```lua
        active = {
            -- Capability restrictions (engine checks these)
            restricts = {
                climb = true,           -- Cannot climb while actively bleeding
            },
        },

        worsened = {
            restricts = {
                climb = true,
                run = true,             -- Fever prevents running
            },
        },

        critical = {
            restricts = {
                climb = true,
                run = true,
                fight = true,           -- Too weak
            },
        },

        fatal = {
            terminal = true,
            -- Engine checks derived health; if <= 0, triggers on_death
            -- Fatal terminal state ALSO triggers death independently (D-INJURY006)
        },
```

## Quick-Start: Creating a New Injury Type

1. **Design doc first** — Create `docs/design/injuries/<name>.md` following the design template
2. **Generate GUID** — Use `[guid]::NewGuid()` in PowerShell (wrap in `{...}`)
3. **Create `.lua` file** — `src/meta/injuries/<name>.lua` following this canonical format
4. **Define FSM** — States, transitions, timers. Draw the state diagram first.
5. **Define healing** — Which objects cure this? Add to `healing_interactions`. Update those objects' `cures` fields too.
6. **Cross-validate** — Every object in `healing_interactions` must also declare `cures = "<this-injury-id>"` in its own `.lua` file.
