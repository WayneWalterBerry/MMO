# Creature and Combat Engine Plans Moved From Architecture Docs

Plans, stages and unbuilt designs removed from `docs/architecture/engine/`, in their original wording. Each section is headed with its source path.

---

## Source: docs/architecture/engine/armor-system.md

### 5.3 Shattered Armor

Once armor reaches the `shattered` state, it provides zero protection. Designers may choose:
1. Make it unwearable (the object remains but cannot be worn)
2. Make it drop/disappear (transition to a "fragments" state, then remove from inventory)
3. Make it permanently damaged (the shattered state applies permanently; regenerating armor is future design)

**Default behavior:** A shattered armor item is still worn but provides 0 protection. Designers can override by adding an `on_shatter` transition in the armor object's FSM that removes it from play.

### 6.3 What the Engine Derives

The engine **automatically calculates** these properties at wear-time; objects should NOT declare them:

- `provides_armor` (legacy, removed)
- `reduces_damage` (legacy, removed)
- `reduces_unconsciousness` (legacy, removed)
- `impact_resistance` (any ad-hoc armor metric)

These should be **purged from all armor objects**. The engine reads `material` and `wear` only. Everything else is derived.

### 9.2 Instance Overrides

Objects MAY override individual material properties via fields like `fragility_override`:

```lua
return {
    id = "enchanted-steel-helmet",
    material = "steel",
    fragility_override = 0.0,  -- This steel helm never breaks (enchanted)
    wear = { slot = "head", layer = "outer" },
}
```

**Rule:** Instance overrides should be documented as exceptions and justified (e.g., "enchanted", "reinforced", "masterwork"). They should not become the default; they should remain rare and intentional.

### 12. Phase A1 Completion Checklist

This architecture document covers:

- [x] How protection is derived from material properties (formulas using hardness, flexibility, density)
- [x] How the before-effect interceptor queries worn items by injury location
- [x] Slot-to-location mapping (head slot → head injuries, etc.)
- [x] Degradation model (fragility → crack → shatter FSM states)
- [x] Armor template specification (what objects declare vs what engine derives)
- [x] Integration diagram: materials.lua ↔ effects.lua ↔ injuries.lua ↔ wear system
- [x] Cross-references to existing docs (effects-pipeline.md, material-properties-system.md)

**Next phases:**
- **Phase A2:** Design doc (CBG) — designer-facing examples, material × damage type matrix, degradation narratives
- **Phase A3:** Unit tests (Nelson) — armor reduces damage, location matching, material degradation
- **Phase A4:** Implementation (Smithers) — armor interceptor in effects.lua
- **Phase A6:** Equipment event hooks (Bart + Smithers) — on_wear, on_remove_worn callbacks

---

## Source: docs/architecture/engine/butchery-system.md

### 6. Testing Strategy

#### Test Coverage (WAVE-1 deliverables)

**File:** `test/butchery/test-butcher-verb.lua`
- ✅ Resolve wolf corpse by noun
- ✅ `butcher wolf` without knife → error: "You need a knife"
- ✅ `butcher wolf` with knife → products appear
- ✅ Product instantiation verified (3 meat, 2 bone, 1 hide in room)
- ✅ Corpse removed (if `removes_corpse = true`)
- ✅ Verb aliases work: `carve wolf`, `skin wolf`
- ✅ Non-butcherable objects: `butcher rat` → error (rat is small-item, cookable, not reshaped)

**File:** `test/butchery/test-butchery-products.lua`
- ✅ Wolf products instantiate with correct properties
- ✅ Wolf-meat can be cooked (inherits cooked-rat-meat FSM pattern)
- ✅ Spider products instantiate (1 meat, 1 silk-bundle)
- ✅ Tool capability check: knife has "butchering" capability
- ✅ Time advances by 5 minutes during butchery

### 7. Implementation Checklist (WAVE-1)

- [ ] **Smithers:** Implement `verbs.butcher()` in `src/engine/verbs/crafting.lua`
  - Tool capability check: `player:find_tool_with_capability(requires_tool)`
  - Product instantiation: loop over `products` array
  - Time advancement: `context.game:advance_time(300)` for 5 minutes
  - Corpse removal: conditional deregister if `removes_corpse = true`

- [ ] **Flanders:** Add `butchery_products` to wolf `death_state` in `src/meta/creatures/wolf.lua`
  - 3 wolf-meat, 2 wolf-bone, 1 wolf-hide
  - Tool: "butchering"
  - Duration: "5 minutes"

- [ ] **Flanders:** Add `butchery_products` to spider `death_state` in `src/meta/creatures/spider.lua`
  - 1 spider-meat, 1 silk-bundle

- [ ] **Flanders:** Create `src/meta/objects/wolf-meat.lua` (small-item, cookable, nutrition 35)
  - FSM: `raw` → `cooked` (via cook verb)
  - Mutation target: `cooked-wolf-meat.lua`

- [ ] **Flanders:** Create `src/meta/objects/wolf-bone.lua` (small-item, improvised weapon, blunt force 3)

- [ ] **Flanders:** Create `src/meta/objects/wolf-hide.lua` (small-item, crafting material for armor)

- [ ] **Flanders:** Create `src/meta/objects/butcher-knife.lua` (tool, capabilities: `butchering`, `cutting`)

- [ ] **Smithers:** Update `src/engine/parser/embedding-index.json` with butcher verb aliases: `carve`, `skin`, `fillet`

- [ ] **Nelson:** Write `test/butchery/test-butcher-verb.lua` (~3 tests)

- [ ] **Nelson:** Write `test/butchery/test-butchery-products.lua` (~3 tests)

### 10. Known Limitations & Future Extensions

| Limitation | Status | Notes |
|-----------|--------|-------|
| Corpse must exist as furniture | By design | Small creatures (rat) are cookable directly, not butcherable. This is intentional. |
| No partial butchery | Deferred | "Butcher one cut" produces one meat. Full implementation in Phase 5+. |
| No tool wear/durability | Deferred | Phase 5+ scope: knife degrades with use. |
| No skill progression | Deferred | Phase 5+: butchery speed/yield improves with practice. |
| No creature-specific narration | Deferred | All creatures use same "carving" message. Phase 5+: custom narration per creature type. |

---

## Source: docs/architecture/engine/creature-death-reshape.md

### 5.2 Gradual Migration

Content authors can migrate creatures incrementally:
- **Phase 3 creatures** (rat, cat, wolf, spider, bat): Add full `death_state` blocks
- **Future creatures**: Include `death_state` in the template from day one
- **Legacy creatures**: Leave as-is; they work with old FSM dead state

### 7. Testing Strategy (WAVE-1)

| Test Suite | Coverage |
|-----------|----------|
| `test/creatures/test-creature-death-reshape.lua` | Kill each creature type → instance reshapes correctly, template switches, sensory text updates, GUID preserved |
| `test/creatures/test-reshaped-corpse-properties.lua` | Reshaped corpses: portable/non-portable as expected, sensory text complete, creature metadata cleared |
| `test/food/test-corpse-spoilage.lua` | Spoilage FSM: fresh → bloated → rotten → bones, timer-driven transitions |

**Critical gates:**
- Kill rat → rat instance template changes from "creature" to "small-item"
- Same GUID throughout
- Creature deregistered from tick system (no longer ticks)
- Registered as room object (findable via search)
- All creature metadata cleared (behavior, drives, reactions = nil)
- Backward compat: creature without death_state stays in dead FSM state

### 8. Implementation Checklist (for WAVE-1)

- [ ] `reshape_instance(instance, death_state, registry, room)` function in `src/engine/creatures/init.lua`
- [ ] Death handler calls `reshape_instance()` when creature health ≤ 0 and `death_state` present
- [ ] Creature deregister call confirms instance no longer ticks
- [ ] Room registration confirms instance findable in room
- [ ] All 5 creature files (rat, cat, wolf, spider, bat) have `death_state` blocks
- [ ] `meat.lua` material defined
- [ ] Narration API wired: print `reshape_narration` if present
- [ ] Byproducts array processed: spider silk instantiated to room floor
- [ ] All WAVE-1 tests pass
- [ ] No regressions in Phase 2 tests

---

## Source: docs/architecture/engine/creature-inventory.md

### 3. Death Drop Instantiation Pipeline

If designer wants the dropped items to end up **inside** the corpse (not on floor), that's a WAVE-3 design choice (food placement) — not automatic.

### 4. Meta-Lint Validation Rules

Meta-lint verifies all creature inventory declarations at build time. Rules use codes `INV-01` through `INV-04`:

#### 4.1 INV-01: Hands Capacity

**Rule:** `inventory.hands` array has max 2 items.

```lua
-- ✅ Valid
inventory.hands = {}                -- empty OK
inventory.hands = { "sword-01" }    -- 1 item OK
inventory.hands = { "sword-01", "shield-01" }  -- 2 items OK

-- ❌ Invalid
inventory.hands = { "sword-01", "shield-01", "torch-01" }  -- 3 items → LINT ERROR
```

**Error message:** `INV-01: creature {id} has {n} items in hands; max is 2`

#### 4.2 INV-02: Worn Slots

**Rule:** `inventory.worn` keys are exactly one of: `head`, `torso`, `arms`, `legs`, `feet`.

```lua
-- ✅ Valid
inventory.worn = {
    head = nil,
    torso = "armor-chainmail",
    arms = "gloves-leather",
    legs = nil,
    feet = "boots-steel",
}

-- ❌ Invalid (extra slot)
inventory.worn = {
    head = nil,
    torso = "armor",
    back = "backpack-01",          -- "back" is not a valid slot
    arms = nil,
    legs = nil,
    feet = nil,
}
```

**Error message:** `INV-02: creature {id} has invalid worn slot '{slot}'; valid slots are: head, torso, arms, legs, feet`

#### 4.3 INV-03: GUID Resolution

**Rule:** Every GUID in `inventory.hands`, `inventory.worn`, `inventory.carried` must resolve to an object in the registry.

```lua
-- ✅ Valid (GUIDs exist in registry)
inventory = {
    hands = { "{valid-sword-guid}" },
    worn = { head = "{valid-helmet-guid}" },
    carried = { "{valid-potion-guid}" },
}

-- ❌ Invalid (GUID doesn't exist)
inventory = {
    hands = { "{nonexistent-guid-12345}" },  -- Not in registry → LINT ERROR
}
```

**Error message:** `INV-03: creature {id} inventory references non-existent GUID {guid}`

#### 4.4 INV-04: Size Constraints

**Rule:** Carried/worn items respect size constraints defined in creature.

```lua
-- Example: wolf with size_limit = 3 (can carry items up to "small" size)
-- ✅ Valid (item fits)
inventory.carried = { "tiny-potion-guid" }  -- potion size = "tiny" OK

-- ❌ Invalid (item too large)
inventory.carried = { "large-sword-guid" }  -- sword size = "large" exceeds wolf limit → LINT ERROR
```

**Error message:** `INV-04: creature {id} carries item {item_id} (size {item_size}) exceeds size limit {creature_limit}`

### 5. Phase 3 Creature Inventory Assignments

| Creature | Inventory | Rationale |
|----------|-----------|-----------|
| **rat** | empty | Rats carry nothing; loot comes later (Phase 4) |
| **cat** | empty | Cats are hunters but don't carry prey (Phase 4 feature) |
| **wolf** | `carried = { "gnawed-bone-01" }` | Wolves carry prey remains |
| **spider** | (none) | Silk is death byproduct, not inventory (see creature-death-reshape.md §6.2) |
| **bat** | empty | Bats carry nothing |

On wolf death, this object instantiates to room floor. Player can pick it up, examine it, cook it (Phase 3), or break it down further (Phase 4 butchery).

### 7. Testing Strategy (WAVE-2)

| Test Suite | Coverage |
|-----------|----------|
| `test/creatures/test-creature-inventory.lua` | Load inventory metadata, validate wolf carries bone, hands/worn/carried arrays parse correctly |
| `test/creatures/test-death-drops.lua` | Kill wolf → gnawed-bone appears on room floor as independent object, kill spider → silk appears, can take dropped items |
| `test/creatures/test-inventory-edge-cases.lua` | Empty inventory, over-hand-limit validation, GUID resolution failure, size constraint violation |
| `test/meta-lint/test-inv-rules.lua` | INV-01 through INV-04 pass/fail on test creatures |

**Critical gates:**
- Wolf dies → gnawed-bone appears on room floor
- Dropped item is an independent object (can take, examine, drop, etc.)
- Meta-lint INV-01–INV-04 catch all constraint violations
- Reshaped corpse container works (can open, search, take from)

### 8. Backward Compatibility

Existing Phase 2 creatures can be updated incrementally:
- **Phase 3 creatures:** Include full `inventory` blocks
- **Future creatures:** Include `inventory` from day one
- **Legacy creatures:** Leave as-is; they work (just with no drops)

### 9. Future Extensions (Phase 4+)

#### 9.1 Loot Tables

Phase 3 uses direct GUID references. Phase 4+ could add loot tables:

```lua
-- Phase 4 pattern (not Phase 3)
inventory = {
    loot_table = "wolf-prey-table",  -- name → { weight, items[] }
}
```

Engine would weight-roll the table to decide what drops. This keeps Phase 3 simple (direct GUIDs only).

#### 9.2 Wear Effects

Phase 3 creatures wear items but it's cosmetic (visible in description). Phase 4+ could add:

```lua
-- Phase 4 pattern (not Phase 3)
worn = {
    head = {
        item = "helmet-01",
        effect = "armor_rating_5",  -- passive defense bonus
    }
}
```

For now (Phase 3), worn items are just worn (appear in description, drop on death, can be looted).

### 10. Implementation Checklist (for WAVE-2)

- [ ] `inventory` metadata block added to wolf.lua (with gnawed-bone reference)
- [ ] `gnawed-bone.lua` object created with GUID
- [ ] Death drop handler in `src/engine/creatures/init.lua` (~40 LOC)
- [ ] Drop handler called from reshape_instance() or death pathway
- [ ] Dropped items registered as room objects (findable, takeable)
- [ ] INV-01 meta-lint rule (hands max 2)
- [ ] INV-02 meta-lint rule (worn slots valid)
- [ ] INV-03 meta-lint rule (GUIDs resolve)
- [ ] INV-04 meta-lint rule (size constraints)
- [ ] All WAVE-2 tests pass
- [ ] No regressions in WAVE-1 + Phase 2 tests

---

## Source: docs/architecture/engine/creature-system.md

### Movement

- Creature picks random valid exit (wander) or farthest from threat (flee, Phase 2+)

### Performance Characteristics

**Profiling:** After GATE-2, measure wall-clock `creature_tick()` on known test fixture. Tune decay rates and wander_chance if >50ms observed.

### Stimulus Emission Points

Creatures should emit stimuli at:

1. **Player movement verb** — `player_enters` when creature's room gains player
2. **Player attack** — `player_attacks` when combat initiates (Phase 2+)
3. **Loud effects** — `loud_noise` from weapons, spells, machinery
4. **Lighting changes** — `light_change` when dark→lit or lit→dark

**Example:**
```lua
-- In a verb handler (Smithers or others)
creatures.emit_stimulus(player_room_id, "loud_noise", { source = "sword_clash" })
```

### No Combat in Phase 1

**Design decision (D-COMBAT-NPC-PHASE-SEQUENCING):**

Creature tick in Phase 1 does NOT execute an `attack` action. Combat FSM, body_tree, and damage resolution are deferred to Phase 2+.

**Phase 1 scope:** Creatures move, react, and vocalize. They exist autonomously but do not initiate combat.

Rats bite only when grabbed by the player (via simple `injuries.inflict()` in a catch/grab verb, not via creature tick autonomy).

### Object Metadata Contract

- `awareness` table (sight_range, sound_range, smell_range for future phases)

### Testing

**Test location:** `test/creatures/test-creature-tick.lua` (Nelson, TDD)

**Must cover:**
1. Drive decay: hunger increases, fear decreases per tick
2. Stimulus processing: fear spikes on player_enters, clamped to max
3. Action scoring: wander score includes curiosity × 0.3
4. Movement: creature relocates to target room, old room.contents updated
5. Exit validation: closed door blocks walk unless can_open_doors
6. BFS distance: adjacent room reactions at 50% scale
7. Distant room: creatures beyond distance 1 ignore stimuli
8. State transitions: idle → wander → idle cycles smoothly
9. Dead creatures: skip ticks, ignore stimuli

---

## Source: docs/architecture/engine/loot-tables.md

### 8. Testing Strategy

#### Test Coverage (WAVE-2 deliverables)

**File:** `test/loot/test-loot-engine.lua`
- ✅ `weighted_select()` with 3 options, weights 20/30/50 → correct distribution over 100 rolls
- ✅ Weight normalization: weights 1/2/7 same as 10/20/70 → identical probabilities
- ✅ `weighted_select()` with single option → always returns that option
- ✅ `weighted_select()` with all zero weights → returns nil
- ✅ `roll_loot_table()` with only `always` block → returns guaranteed items
- ✅ `roll_loot_table()` with only `on_death` block → returns one item or nil
- ✅ `roll_loot_table()` with `variable` block → quantity within [min, max]
- ✅ Deterministic seed: `math.randomseed(42)` → same 10-roll sequence each run

**File:** `test/loot/test-loot-integration.lua`
- ✅ Kill wolf with deterministic seed → drops appear in room
- ✅ Gnawed-bone always present
- ✅ on_death weighted distribution: 100 kills, verify coin/cloth ratio ≈ 20:30:50
- ✅ Variable quantity: 100 kills, verify copper coins in [0, 3]
- ✅ Conditional (fire_kill): kill wolf with fire → charred-hide appears
- ✅ Conditional (poison_kill): kill wolf with poison → tainted-meat appears
- ✅ Loot not in corpse container (on room floor)
- ✅ No regression in Phase 3 creature tests

### 9. Meta-Lint Rules

#### LOOT Validation Suite

**Location:** `scripts/meta-lint/rules/loot.lua`

##### LOOT-001: Loot table structure
- ✅ If `loot_table` exists, must be a table
- ✅ Sections (always, on_death, variable, conditional) are tables or nil
- ✅ Error if: malformed array in any section

##### LOOT-002: Weight validation
- ✅ All `on_death` items must have `weight > 0`
- ✅ At least one weight must exist in `on_death` if section present
- ✅ Warn if: single item with weight 100 (always same result)

##### LOOT-003: Template reference validation
- ✅ All `template` references resolve to existing object files
- ✅ Error if: `template = "nonexistent-object"`
- ✅ Warn if: template is creature (should be object)

##### LOOT-004: Quantity bounds
- ✅ `variable.min` ≤ `variable.max`
- ✅ Both are ≥ 0
- ✅ Error if: min > max

##### LOOT-005: Conditional key validation
- ✅ All `conditional` keys (fire_kill, poison_kill) match known kill methods
- ✅ Warn if: unknown method names

### 10. Integration Points

#### 2. Creature File Updates

**WAVE-2 assignments:**
- **Flanders:** Replace `inventory` GUIDs with `loot_table` block in `src/meta/creatures/wolf.lua`
- **Flanders:** Replace inventory with `loot_table` block in `src/meta/creatures/spider.lua`
  - Always: silk-bundle
  - On_death: 10% spider-fang
- **Flanders:** Create `src/meta/objects/spider-fang.lua` (poison weapon component)

### 11. Implementation Checklist (WAVE-2)

- [ ] **Bart:** Create `src/engine/creatures/loot.lua` (~100 LOC)
  - `weighted_select(options)` function
  - `roll_loot_table(creature, death_context)` function
  - `instantiate_drops(drops, registry)` function

- [ ] **Bart:** Integrate loot engine into `src/engine/creatures/death.lua`
  - Call `roll_loot_table()` after death reshape
  - Instantiate drops and place in room

- [ ] **Flanders:** Replace wolf inventory with `loot_table` in `src/meta/creatures/wolf.lua`
  - Always: gnawed-bone
  - On_death: 20% silver-coin, 30% torn-cloth, 50% nothing
  - Variable: 0-3 copper-coins

- [ ] **Flanders:** Replace spider inventory with `loot_table` in `src/meta/creatures/spider.lua`
  - Always: silk-bundle
  - On_death: 10% spider-fang

- [ ] **Flanders:** Create `src/meta/objects/spider-fang.lua` (small-item, poison component)

- [ ] **Nelson:** Write `test/loot/test-loot-engine.lua` (~4 tests, deterministic seed)

- [ ] **Nelson:** Write `test/loot/test-loot-integration.lua` (~4 integration tests)

- [ ] **Nelson:** Create `scripts/meta-lint/rules/loot.lua` (LOOT-001 through LOOT-005)

### Why Separate Loot Engine (Not Inline in Death)?

**Rationale:**
- Reusability: loot engine used by death, butchery, creature-created-objects (Phase 4)

### 12. Related Systems

#### Creature Inventory (`creature-inventory.md`)
Loot tables **replace** fixed inventory (Phase 3). Phase 4: no more fixed GUID drops. Phase 5+: can add butchery drops to loot tables.

#### Tool Capability System
Loot tables are **passive** — no tool requirements. Future: "blessed weapons drop more often" (conditional on player state).

### 14. Known Limitations & Future Extensions

| Limitation | Status | Notes |
|-----------|--------|-------|
| Only one weighted roll per death | Deferred | Could support "roll twice" (e.g., always coin AND always cloth). Phase 5+. |
| Weights cannot exceed 2^31 | By design | Lua number precision. No practical impact for game balancing. |
| No kill-method-specific quantity | Deferred | `variable.min/max` same regardless of kill method. Phase 5: conditional quantity ranges. |
| No player-level-based drops | Deferred | Loot independent of player stats. Phase 5: scaling difficulty → better drops. |
| No "epic" or "legendary" drop rates | Deferred | All weights are flat probabilities. Phase 5: rarity tiers. |

---

## Source: docs/architecture/engine/stimulus-system.md

### Architecture: Four Emission Points

Stimuli are emitted from four locations in the game loop and verb system:

#### 1. Movement Verbs

When the player enters a room, emit `player_enters` stimulus.

**Pseudo-code (Smithers implements in verb handlers):**
```lua
-- Example: go verb (move to adjacent room)
if player_room ~= new_room then
    creatures.emit_stimulus(old_room_id, "player_leaves")
    creatures.emit_stimulus(new_room_id, "player_enters", { source = "player" })
end
```

**Phase 1 triggers:**
- `player_enters` — Player moves to a room with creatures
- `player_leaves` — Player exits a room

#### 2. Effect System (Sound, Light, Fire)

When an effect propagates (fire spreads, loud noise emitted, light changes), emit corresponding stimulus.

**Pseudo-code (effects.lua or effects handlers):**
```lua
-- Loud sound effect
creatures.emit_stimulus(room_id, "loud_noise", {
    intensity = effect.volume,
    source = "explosion",
})

-- Light change (fire ignites)
creatures.emit_stimulus(room_id, "light_change", {
    transition = "dark_to_lit",
    source = "fire",
})
```

**Phase 1 triggers:**
- `loud_noise` — Weapon swing, machinery, explosion
- `light_change` — Darkness→light or light→darkness

#### 3. FSM Transitions

When a creature's FSM transitions (e.g., rat enters "alive-flee" state), emit a stimulus to inform other creatures.

**Pseudo-code (fsm engine, future phase):**
```lua
-- When creature transitions to flee state
if old_state ~= "alive-flee" and new_state == "alive-flee" then
    creatures.emit_stimulus(creature_room_id, "creature_fled", {
        creature_id = creature.id,
        from_room = creature_room_id,
    })
end
```

**Phase 2+ triggers:**
- `creature_fled` — Creature enters flee state
- `creature_attacked` — Creature initiates attack (Phase 2+)
- `creature_injured` — Creature takes damage (Phase 2+)
- `creature_died` — Creature dies (Phase 2+)

#### 4. Combat System (Phase 2+)

When combat resolves (Phase 2 integration), emit combat-specific stimuli.

**Pseudo-code (combat/init.lua, Phase 2):**
```lua
if defender_is_creature then
    creatures.emit_stimulus(combat_room_id, "creature_attacked", {
        attacker_id = attacker.id,
        defender_id = defender.id,
        damage = resolved_damage,
    })
end
```

**Phase 2+ triggers:**
- `creature_attacked` — Creature is the target of an attack
- `creature_injured` — Creature sustains injury
- `creature_died` — Creature health → 0

### Well-Known Stimulus Types

| Type | Phase | Source | Creatures Usually React |
|------|-------|--------|------------------------|
| `player_enters` | 1 | Movement verb | Fear spike (evaluate) |
| `player_leaves` | 1 | Movement verb | Fear decline (calm) |
| `loud_noise` | 1 | Effect system (weapons, machinery) | Fear spike (flee) |
| `light_change` | 1 | Effect system (fire, light) | Fear spike (evaluate) |
| `creature_fled` | 2 | FSM (creature state change) | (Herd behavior, Phase 3+) |
| `creature_attacked` | 2 | Combat system | Fear spike (defensive) |
| `creature_injured` | 2 | Combat system | Aggression increase |
| `creature_died` | 2 | Combat system | Fear spike (alarm) |

### Testing

**Test location:** `test/creatures/test-stimulus-system.lua` (Nelson, TDD)

**Must cover:**
1. Emit and consume: stimulus added to queue, creature reacts, queue cleared
2. Distance 0 (same room): Full perception, message emitted
3. Distance 1 (adjacent): Attenuated perception (50%), no message
4. Distance >1 (distant): No reaction
5. Multiple creatures: All react to same stimulus
6. BFS: Distance calculation via room.exits traversal
7. Unknown stimulus type: Creature skips (no reaction defined)
8. Missing reactions table: No crash, creature skips processing
9. PCaLL guard: Malformed creature doesn't crash tick
10. Queue draining: Second tick starts clean
