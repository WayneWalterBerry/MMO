# Combat Plans Moved from Architecture Docs

Plans, unbuilt designs and open items removed from `docs/architecture/combat/`, in their original wording. Each top-level heading is the source path. Code samples are design sketches, not current code.

---

# docs/architecture/combat/combat-fsm.md

## Interrupt Detection

Signals the combat loop to pause and re-prompt when:

1. **Weapon breaks** — Material failure during penetration
2. **Armor fails** — Tissue layer fully compromised
3. **Stance ineffective** — 2+ consecutive DEFLECT results
4. **Creature flees** — Morale break detected
5. **Critical health** — Health drops below 30%

---

# docs/architecture/combat/body-zone-system.md

## Overview

- **Damage consequences** (optional: movement penalties, weapon drop effects)

## Zone Examples

#### Arms (Both)
- **Damage consequence:** `"weapon_drop"` (severe arm damage drops held weapon), `"reduced_attack"` (broken arm reduces force)

#### Legs (Both)
- **Damage consequence:** `"reduced_movement"` (broken leg slows movement), `"prone"` (critical leg damage causes falling)

## Zone Targeting

### Accuracy Scaling

- **Weapons with force < 7:** 60% accuracy (default, subject to player skill in Phase 2)

## Zone Damage Consequences

When a zone takes significant damage, optional consequences are applied:

### Consequence Types

| Consequence | Effect | Trigger |
|-------------|--------|---------|
| `weapon_drop` | Player drops held weapon in favoring hand | Arm damage (severity ≥ SEVERE) |
| `reduced_attack` | Arm damage reduces attack force (pending Phase 2 injury system) | Arm damage (severity ≥ HIT) |
| `reduced_movement` | Leg damage slows movement speed (pending Phase 2 injury system) | Leg damage (severity ≥ SEVERE) |
| `prone` | Critical leg damage causes fall (pending Phase 2 injury system) | Leg damage (severity = CRITICAL) |
| `balance_loss` | Tail damage affects balance (creature-specific) | Tail damage (severity ≥ HIT) |

**Implementation (Phase 2):** Consequences are stored in the `result` table but enforcement happens via the injury system in `engine/injuries.lua`.

## Size Modifiers

- **Huge attacker:** Force is 8× (giant, if added in Phase 2)

---

# docs/architecture/combat/damage-resolution.md

## Tissue Penetration Algorithm

Hmm, the constants seem tuned so that lighter weapons don't penetrate easily. Let me check against the plan...

Actually, the plan states: "Steel dagger vs. unarmored rat = CRITICAL (instant kill)" (GATE-5 test case). This suggests the math should result in organ penetration. The system is designed to allow high-force weapons to reach organs.

**Corrected understanding:**
- The `THICKNESS` constant and material hardness create resistance
- Weapons with high `force` and good `max_edge` can still penetrate multiple layers
- A high-force weapon (force ≥ 7) achieves 100% accuracy and better penetration

## Accuracy Scaling

**High-force weapons:**
- Steel dagger (force=5): 60% accuracy
- Heavy club (force=8): 100% accuracy (if exists)

## Test Cases

### Test 1: Dagger vs Rat (Instant Kill)

**Setup:** Player with silver dagger attacks rat's body zone  
**Expected:** CRITICAL severity → 10 damage → rat dies  
**Weapon:** silver dagger (force=5, type=edged, material=steel)  
**Zone:** body (tissue: hide→flesh→bone→organ)

### Test 2: Rat Bite vs Player (HIT)

**Setup:** Rat bites player's arm  
**Expected:** HIT severity → 3 damage  
**Weapon:** rat bite (force=2, type=pierce, material=tooth_enamel)  
**Zone:** arms (tissue: skin→flesh→bone)

### Test 3: Dodge Success

**Setup:** Player dodges (40% success chance)  
**Expected:** DEFLECT severity → 0 damage  
**Defense:** dodge  
**Roll result:** success (< 0.4)

### Test 4: Block Modifier

**Setup:** Player blocks with shield  
**Expected:** Defense multiplier 0.3×  
**Result:** Reduced severity (e.g., HIT → GRAZE)

---

# docs/architecture/combat/combat-narration.md

## Variety Guarantees

### Design Intent

Narration should **never repeat the exact same string** across multiple combats. Each generation picks a random template, ensuring variety even in identical situations.

### Test Requirement (GATE-5, C7)

"Run 3 combat exchanges with fixed seed (`math.randomseed(42)`). Assert ≥3 unique narration templates across exchanges."

This ensures that even with deterministic seeding, the system produces different strings for different severity levels and combinations.

---

# docs/architecture/combat/npc-combat.md

## active_fights Tracking

The engine tracks **ongoing multi-combatant fights** in `context.active_fights`:

```lua
context.active_fights = {
    [fight_id] = {
        id = "forest-1_cat_rat_0",     -- Unique ID (room + participants + seed)
        combatants = { cat, rat },     -- Ordered by turn_order()
        room_id = "forest-1",
        round = 1,
        narration_budget = 6,          -- Lines remaining this round
        narration_used = 0,
    }
}
```

### Fight Lifecycle

**Create** — When NPC attacks NPC:
```lua
local fight = {
    id = room_id .. "_" .. math.random(10000),
    combatants = turn_order({ attacker, defender }),
    room_id = attacker.location or defender.location,
    round = 1,
    narration_budget = 6,
    narration_used = 0,
}
context.active_fights[fight.id] = fight
context.combat_active = true  -- Signal to creatures.tick() to suppress wander
```

**Round Loop** — Each game tick executes one exchange per combatant pair (or subset for 3+ combatants):
1. `attacker = combatants[next_priority]`
2. `defender = combatants[(next_priority % #combatants) + 1]`
3. `result = combat.resolve_exchange(attacker, defender, ...)`
4. Emit narration if budget allows, update morale
5. Check death/flee → prune combatant list
6. If `#combatants <= 1`, **resolve fight**

**Resolve** — When fight ends (all dead or fled):
```lua
context.active_fights[fight.id] = nil
context.combat_active = nil  -- Allow wander again
```

## Witness Narration Tiers

Combat text is **locality-aware** and **light-dependent**:

### Tier 1: Same Room + Light
**Condition:** Player in same room as fight, light available  
**Output:** Visual, third-person, action-heavy  
**Example:**  
```
"The cat pounces on the rat, fangs sinking into its flank."
"The rat shrieks and writhes, blood streaming from the wound."
```

### Tier 2: Same Room + Dark
**Condition:** Player in same room but dark  
**Output:** Audio-only, sensation + sound, no visual details  
**Example:**  
```
"You hear a wet crack and a sharp scream in the darkness."
"In the dark: a thrashing sound, then sudden silence."
```

### Tier 3: Adjacent Room (Any Light)
**Condition:** Player within 1 room distance  
**Output:** Distant echo, 1 line max, muted severity  
**Example:**  
```
"Distant sounds of conflict drift from the north."
"A faint cry echoes from the other side of the door."
```

### Tier 4: Out of Range
**Condition:** Player 2+ rooms away  
**Output:** Nothing (narration suppressed)

## Narration Budget Protocol

To prevent **witness narration spam** (the CBG blocker), each round has a **6-line cap**:

```lua
function narration.emit(text, context, fight)
    if fight.narration_used >= fight.narration_budget then
        if not text:match("CRITICAL") and not text:match("dies") then
            -- Defer GRAZE/DEFLECT; keep HIT/CRITICAL/DEATH always
            return
        end
    end
    
    print(text)
    fight.narration_used = fight.narration_used + 1
end
```

### Exemptions

- **Player's own action:** Always shown (not counted against cap)
- **Death narration:** Always shown, counts toward cap
- **Critical hits (HIT/CRITICAL severity):** Always shown
- **Morale break narration:** Counts toward cap (1 line each)
- **GRAZE/DEFLECT in grazes:** Deferred to next round with marker *"[The melee continues...]"*

### Budget Reset

At the start of each new round:
```lua
fight.narration_used = 0
fight.narration_budget = 6
```

## Integration with Other Systems

### Creature Stimulus

```lua
-- After attack resolves
creatures.emit_stimulus(room_id, "creature_attacked", {
    attacker_id = attacker.id,
    defender_id = defender.id,
    attacker_name = attacker.name,
    defender_name = defender.name,
})
```

Nearby creatures in adjacent rooms react via `creature.reactions` table (fear drive delta).
