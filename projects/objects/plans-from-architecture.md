# Object Plans Moved from Architecture Docs

Plans, stages, unbuilt designs, and checklists copied in their original wording from `docs/architecture/`.

---

## Source: `docs/architecture/meta/core-principles.md`

**Future Perspective:** The architecture does not preclude persistence (save/load to disk or cloud). However, that remains a future concern. The current principle is: **objects are temporary instances derived from eternal source code**. When you quit, you dissolve back to the source.

- **Has a unique GUID:** Enables future downloading from a web service and caching

- **Multiple instances can derive from the same base object:** The same candle base object can spawn many candle instances in a room (future work: instancing system)

---

## Source: `docs/architecture/meta/core-principles.md`

### Instance GUID vs Base Object GUID

**Base Object GUID:** The identifier for the source template.
- Example: `match` base object GUID = `550e8400-e29b-41d4-a716-446655440000`
- Stored in source code: `return { id = "match", type_id = "550e8400-...", ... }`
- Used for: Distribution, caching, version tracking
- **Not** used for runtime disambiguation

**Instance GUID:** The runtime identifier assigned when an instance is created.
- Example: Match #3 instance GUID = `6b4e1a9d-88f2-4c7a-9b1e-2a3d4e5f6g7h`
- Generated at room load time: `registry:create_instance("match", parent_id, position)`
- Used for: Querying, referencing, disambiguating multiple instances
- The engine uses instance GUIDs to answer: "Which specific match do you mean?"

### Player-Facing Disambiguation

When the player types "get match" and there are 6 matches in the matchbox, the parser must disambiguate. The system provides multiple layers:

1. **Sensory description per state:** "a lit match" vs "a spent match" — the engine can distinguish matches by their state.
2. **Ordinal reference:** "get the third match" or "get the first unlit match"
3. **Adjective-based selection:** "get the burning match" (FSM state = `lit`) vs "get the fresh match" (FSM state = `unlit`)
4. **Instance GUID as last resort:** If ambiguity persists, the engine internally uses instance GUID to track which specific object was referenced.

Example:
```
> get match
Which match do you mean?
  1. a lit match
  2. a spent match
  3. an unlit match
  ...
```

Or, with smarter parsing:
```
> get lit match
You take the lit match.
```

### The Generic Instancing Algorithm

When a composite object with multiple inner instances is loaded:

1. **Parse the composite object** (e.g., `matchbox.lua`)
2. **Iterate the `contains` array** (or nested table of instances)
3. **For each inner instance:**
   - Assign a unique instance GUID: `uuid.generate()`
   - Record the parent relationship: `instance.parent_id = matchbox_guid`
   - Record position/index: `instance.location = matchbox_guid` (inside container)
   - Register in the object registry under instance GUID
   - Initialize FSM state from `_state` field
   - Initialize timers from `timers` array

4. **Store parent-child relationship** in a mapping table:
   ```lua
   registry.containment[matchbox_guid] = {
       [1] = { instance_guid = "8f2a1b4c-...", object_id = "match" },
       [2] = { instance_guid = "7c9d3e2f-...", object_id = "match" },
       ...
   }
   ```

5. **On extraction** (player removes a match):
   - Remove from parent's `contains` array
   - Update instance location: `instance.location = player.location`
   - Update containment mapping: remove from parent, add to player inventory

---

## Source: `docs/architecture/meta/core-principles.md`

### The Critical Insight: Stats Override Base Descriptions

As Wayne noted: **"Stats might override a sense, like a burning candle."** The sensory system respects hierarchical overrides:

1. **Base object sensory data** (fallback defaults, defined in base object)
2. **State-specific sensory data** (override if FSM state declares it)
3. **Environmental modifiers** (light level, temperature, weather affect perception)
4. **Player stat modifiers** (future: a blind player has no visual perception; a deaf player has no auditory perception)

Example: A candle in `lit` state is perceivable through **all** senses. But if the player is blind (future mechanic), the LOOK/EXAMINE verbs still work — they return *alternative* sensory fallbacks (touch, smell, sound). The engine never says "you can't look at that." It says "you're blind, but here's what you can touch/smell/hear."

### Environmental Conditions & Sensory Filters

Environmental conditions act as **sensory filters**, not object properties:

- **Darkness** blocks visual perception (LOOK returns "It is too dark to see") but does NOT block touch, smell, or sound.
- **Silence** (future mechanic) blocks auditory perception but not other senses.
- **Odorless air** (future mechanic) blocks smell but not other senses.

2. **Accessibility foundation:** Blind players (future) can fully experience the world through non-visual senses. The architecture supports this from the ground up.

6. **Debugging clarity:** Every perception query is logged. The engine tracks which sense was used, which state was active, and what description was returned. Sensory bugs are easy to trace.

---

## Source: `docs/architecture/meta/core-principles.md`

### Runtime Property Resolution

When the engine needs a physical property (e.g., "is this object fragile?"), it resolves it as follows:

1. **Look up the object's material:** `obj.material` (e.g., `"wax"`)
2. **Fetch material properties:** `materials.get("wax")`
3. **Use the property:** Apply fragility, flammability, hardness, etc. in gameplay logic
4. **No hard-coded fallbacks:** Every object MUST have a valid material

Example in engine logic:

```lua
local obj = registry:get(obj_id)
local mat = materials.get(obj.material)

if mat.fragility > 0.7 then
    -- Object is fragile; handle breaking on impact
end

if mat.flammability > 0.5 and is_burning then
    -- Object ignites easily; apply fire damage
end

local weight = mat.density * obj.volume
-- Weight is derived from material density
```

### The Exception: Instance Overrides

**Object instances CAN override material properties when needed**, but this is the exception, not the rule. The material provides defaults; the instance override is the override.

```lua
-- Instance in a room, overriding the wax fragility
{
    id = "candle-special",
    type_id = "{guid-candle}",
    material = "wax",
    fragility_override = 0.1,  -- This specific candle is reinforced
}
```

Instance overrides are documented explicitly so they're visible during debugging. They should be rare and purposeful (e.g., a magically hardened candle, a weighted toy arrow that doesn't break).

### Design Consequences

1. **Material declaration is mandatory:** If an object has no `material` property, the engine errors at load time.
2. **Material must exist in the registry:** References to unknown materials fail validation.
3. **Material properties are immutable per material:** The registry is the single source of truth; individual objects don't redefine material properties.
4. **Override-driven tuning:** If an object needs different properties than its material provides, use an instance override, not a code change.
5. **Future: Composite materials:** Multi-part objects can declare different materials for different parts (e.g., a wooden hilt with an iron blade).

---

## Source: `docs/architecture/meta/deep-nesting-syntax.md`

**When parent is moved/removed:**
- Items on top come with the parent OR fall to the room floor (design choice per object)
- If parent is picked up (portable furniture), surface items transfer to parent's inventory or spill

**The `hidden = true` flag on children:**
- Items in `underneath` are hidden by default — the `underneath` key implies concealment
- Adding `hidden = true` explicitly on a child provides **extra** concealment: even after the parent moves, the object may require additional discovery (e.g., a trap door that looks like floor)

---

## Source: `docs/architecture/meta/instance-model.md`

### Mutation in the Instance Model

Mutations change the **instance**, never the base class:

| Action | What changes on the instance |
|---|---|
| Break mirror | `type_id` → broken-mirror GUID |
| Light candle | `type_id` → candle-lit GUID |
| Write on paper | `overrides.written_text = "hello"`, `overrides.description` updated |
| Consume match | Instance removed from matchbox contents and room instances |

The current V1 mutation system still uses source-code-based hot-swap (`engine/mutation/init.lua`). Future versions will use GUID-based mutation: change the instance's `type_id` and re-resolve against the new base class.

### Future: Streaming Model

The instance/base-class split enables a streaming download architecture:

1. Player enters a room → **download room GUID** → get room definition with instances
2. For each instance → check if `type_id` is in local cache
3. **Download missing base GUIDs** → only fetch base classes the client doesn't have
4. Resolve instances locally → game ready

Base classes are shared across rooms and universes. A "wooden chair" base class downloaded for Room A is reused for Room B. Only the room definitions (with their instance overrides) are unique per-universe.

---

## Source: `docs/architecture/meta/spatial-relationships.md`

### 2.4 The `behind` Relationship (Future Extension)

For objects hidden behind furniture (note behind wardrobe, lever behind curtains), use the same pattern:

```lua
-- wardrobe.lua
return {
    id = "wardrobe",
    hiding_behind = {"secret-note"},  -- objects hidden behind this object
    -- Revealed by: "look behind wardrobe" or "move wardrobe"
}

-- secret-note.lua
return {
    id = "secret-note",
    hidden = true,
    discovery_message = "Behind the wardrobe, pressed flat against the stone wall...",
    -- FSM: hidden → revealed (same pattern as trap door)
}
```

The engine treats `hiding_behind` identically to `covering` for visibility purposes — both suppress the hidden object from search results, room descriptions, and sensory verbs. The difference is **which verb reveals them**: `move` for covering, `look behind` or `move` for behind.

---

## Source: `docs/architecture/meta/spatial-relationships.md`

### 3.4 Search/Traverse — THE GAP

**This is the design gap Wayne identified.** The search traversal system (`src/engine/search/traverse.lua`) does NOT check the `hidden` flag:

```lua
-- traverse.lua, expand_object() — NO hidden check
local obj = registry:get(object_id)
if not obj then return {} end
-- Proceeds to add obj to search queue regardless of obj.hidden
```

**Required fix:** `expand_object()` must skip hidden objects:

```lua
local function expand_object(object_id, registry, depth, include_nested_containers, visited)
    -- ... existing cycle/depth checks ...

    local obj = registry:get(object_id)
    if not obj then return {} end

    -- SPATIAL VISIBILITY: skip hidden objects
    if obj.hidden then return {} end

    -- ... rest of expansion ...
end
```

Similarly, `matches_target()` should skip hidden objects:

```lua
local function matches_target(object, target, registry, depth, visited)
    if not object or not target then return false end
    if object.hidden then return false end
    -- ... rest of matching ...
end
```

This ensures that `search nightstand` doesn't accidentally discover the trap door (which is in the room's proximity list but hidden). Hidden objects are ghosts until revealed.

### 5.3 The underneath Surface Problem

The rug has a `surfaces.underneath` with `contents = {"brass-key"}`. Currently, search can discover this surface and its contents even while the rug hasn't been moved. This needs a visibility gate:

**Recommended approach:** The `underneath` surface should be `accessible = false` when the rug hasn't been moved, and `accessible = true` after. The rug's `on_look` function already hints at something beneath — but search should not auto-discover it.

```lua
-- rug.lua — recommended addition
surfaces = {
    underneath = {
        capacity = 3,
        max_item_size = 2,
        contents = {"brass-key"},
        accessible = false,    -- becomes true when rug is moved
    },
},
```

The move handler should set `accessible = true` on the underneath surface when the rug is moved:

```lua
-- In the move handler, after moving a covering object:
if obj.surfaces and obj.surfaces.underneath then
    obj.surfaces.underneath.accessible = true
end
```

### 6.3 What Needs to Change

**traverse.lua** — Add hidden-object filtering (see Section 3.4 above).

**rug.lua** — Add `accessible = false` to the `underneath` surface (see Section 5.3 above). The move handler should set it to `true` when the rug is moved.

No changes needed to:
- `trap-door.lua` — already correct
- `start-room.lua` — already correct
- `verbs/init.lua` reveal logic — already correct

### 8. Implementation Checklist

1. **traverse.lua** — Add `if obj.hidden then return {} end` to `expand_object()` and `if object.hidden then return false end` to `matches_target()`
2. **rug.lua** — Add `accessible = false` to the `underneath` surface
3. **Move handler** — Set `underneath.accessible = true` when moving a covering object
4. **Test** — Verify `search room` doesn't mention trap door while rug is in place; verify it does after `move rug`
5. **Future: `behind` relationship** — Implement `hiding_behind` field following the same pattern as `covering`

---

## Source: `docs/architecture/meta/portal-pattern.md`

| `requires_strength` | number | NO | Strength tier required (1–5; player must have sufficient strength capability) |
| `requires_tool` | table | NO | Tools that can trigger this transition |

### 4. Passage Constraints

Optionally define size/weight limits:

```lua
max_carry_size = 4,        -- Size tier 1–6; player can't carry larger items through
max_carry_weight = 50,     -- Weight limit in game units
player_max_size = 5,       -- Player/creature size tier; creature can't fit if larger
requires_hands_free = true, -- Player must carry items in containers, not hands
```

**Currently informational** — the engine doesn't enforce these yet. Future `src/engine/traversal/init.lua` will validate before allowing traversal. For now, include them for completeness.

### 8. Always-Blocked Portal (Boundary)

A portal that represents an impassable boundary (currently always locked/barred):

```lua
-- vault-door.lua
initial_state = "sealed",
_state = "sealed",

states = {
    sealed = {
        traversable = false,
        description = "An impenetrable vault door of solid steel.",
        blocked_message = "The vault is sealed. You cannot enter.",
    },
},

transitions = {
    -- Currently no transitions; permanently impassable
    -- Future: add a multi-key unlock puzzle here
}
```

No `portal.target` needed (engine won't try to traverse anyway). This is useful for representing locked areas that become accessible later via puzzle solutions.

### 11. Creating a New Portal: Checklist

**Step 1: Generate GUIDs**
- Portal GUID (Windows GUID format)
- Bidirectional ID (if paired) — same GUID on both sides

**Step 2: Choose States and Transitions**
- What are the valid states? (e.g., open, closed, locked, broken)
- Which states allow traversal? Mark with `traversable = true`
- What verbs transition between states? (open, close, break, unbar)

**Step 3: Define Sensory Properties**
- `name` — what is it called?
- `description` — what does it look like? (different per state)
- `on_feel`, `on_smell`, `on_listen`, `on_taste` (at least feel)
- `on_examine`, `on_knock`, `on_push`, `on_pull` (if interactable)

**Step 4: Document Constraints** (even if engine doesn't validate yet)
- `max_carry_size` — what items fit?
- `max_carry_weight` — how heavy?
- `player_max_size` — do only small creatures fit?

**Step 5: Create Portal Files**
- `src/meta/objects/{id}.lua` — create the portal object file
- If paired: `src/meta/objects/{id}-paired}.lua` with matching `bidirectional_id`

**Step 6: Room Integration**
- Add portal instance to room's `instances` list
- Add exit reference to room's `exits` table: `direction = { portal = "object-id" }`
- Ensure destination room exists

**Step 7: Test**
- `look` — verify portal appears in room
- `[verb]` — verify transitions work
- Traversal: verify movement works and opposite portal syncs (if bidirectional)
