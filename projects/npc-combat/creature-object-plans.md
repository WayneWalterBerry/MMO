# Creature Plans Moved from Architecture Docs

Plans, stages, and unbuilt designs copied in their original wording from `docs/architecture/`.

---

## Source: `docs/architecture/meta/core-principles.md`

### Design Consequence

When designing a game feature, ask: **"Is this alive?"** If yes, it's a future NPC/creature system. If no, it belongs in the object system.

**Examples:**
- ✅ A rat that scurries away → **Not an object.** This requires creature AI, pathing, and behavior trees. Defer to NPC system.
- ✅ A rat trap (the device) → **Is an object.** It's a container/tool that sits in space and has states (armed, sprung, empty).
- ✅ A candle → **Is an object.** It has states (lit, unlit, spent) and responds to player actions.
- ✅ A guard → **Not an object.** This requires dialogue, patrol routes, combat AI, and memory. Defer to NPC system.

### Future: NPC System

NPCs, creatures, and living things will eventually have their own architecture:
- **State Machines for AI:** Desire-driven state machines, goal hierarchies, or behavior trees
- **Pathfinding & Spatial Reasoning:** A* pathfinding, obstacle avoidance, territory mapping
- **Dialogue System:** Conversation trees, relationship tracking, dynamic responses
- **Creature Types:** Specific AI profiles for rats, guards, merchants, enemies, etc.

This is **not yet designed or architected**. Do not attempt to model living things using the object system as a workaround.

---

## Source: `docs/architecture/meta/creature-template.md`

### Overview

The **creature template** (`src/meta/templates/creature.lua`) is a specialized object template that enables the creation of animate beings — animals, monsters, and eventually humanoids. Creatures are objects with the `animate = true` flag, which enrolls them in the engine's autonomous **creature tick** phase.

Unlike inanimate objects (which respond only to player actions), creatures have:
- **Autonomous behavior** — they act each turn based on drives, reactions, and FSM state
- **Awareness** — they perceive the player and other creatures at configurable ranges
- **Agency** — they make decisions via metadata-driven behavior evaluation, not hard-coded rules

### Standard State Names

| State | Description | Behavior | Example |
|-------|-------------|----------|---------|
| `alive-idle` | Resting, alert | `default` behavior | Rat sits in corner |
| `alive-wander` | Moving around | `wander` behavior | Rat scurries along wall |
| `alive-flee` | Escaping threat | `flee` behavior | Rat bolts toward exit |
| `alive-hurt` | Damaged but alive | Reduced-action behavior | (Phase 2+ combat) |
| `dead` | Health = 0, inanimate | `animate = false` | Creature corpse (pickupable if small) |

### Standard Behavior Fields

```lua
behavior = {
    default = "idle",           -- fallback action when no drive is urgent
    aggression = 5,             -- 0 = passive, 100 = always attack
    flee_threshold = 30,        -- flee when fear > this value
    wander_chance = 40,         -- 0-100: chance to wander each tick when idle
    settle_chance = 60,         -- 0-100: chance to stop wandering and idle
    territorial = false,        -- does it defend a home room?
    nocturnal = false,          -- more active at night (6 PM - 6 AM)?
    home_room = nil,            -- room ID it considers home (assigned at placement)
},
```

**How the engine uses this:**

1. **Action selection** — Each tick, the engine scores available actions (`idle`, `wander`, `flee`, `hide`, `approach`) using:
   ```
   score = base_utility
         + (hunger_weight × hunger_value)
         + (fear_weight × fear_value)
         + random_jitter(-5, +5)
   ```
   The action with the highest score is executed.

2. **Default behavior** — If no drive is urgent, execute the `default` action (typically `idle`).

3. **Flee threshold** — When `fear_value > flee_threshold`, transition to `alive-flee` state and execute `flee` action.

4. **Wander chance** — Each tick, roll 0-100. If < `wander_chance`, transition from `alive-idle` → `alive-wander`.

### Drive Definition

```lua
        satisfy_action = "eat", -- action that resets this drive
```

### Standard Reactions

| Stimulus | When Fired | Example Reaction |
|----------|-----------|------------------|
| `player_enters` | Player moves into creature's room | Fear +40 |
| `player_leaves` | Player leaves creature's room | Fear -20 |
| `player_attacks` | Player uses attack verb on creature | Fear +80, action = `flee` |
| `loud_noise` | Object breaks, door slams, etc. | Fear +30 |
| `light_change` | Candle lit/extinguished | (Nocturnal creatures respond) |
| `creature_enters` | Another creature enters room | Configurable (territorial?) |
| `food_available` | Food placed in room | Hunger -30 |

### Reaction Definition

```lua
reactions = {
    player_enters = {
        action = "evaluate",        -- re-evaluate behavior
        fear_delta = 40,            -- add 40 to fear
        message = "The rat freezes, beady eyes fixed on you.",
        delay = 0,                  -- react immediately
    },
    player_attacks = {
        action = "flee",            -- execute flee action
        fear_delta = 80,
        message = "The rat squeals and bolts!",
        delay = 0,
    },
},
```

### Movement Rules

The `movement` table defines how creatures traverse the world.

```lua
movement = {
    speed = 1,                  -- rooms per tick (1 = move 1 room per turn)
    can_open_doors = false,     -- can it open closed doors?
    can_climb = false,          -- can it climb obstacles?
    size_limit = "small",       -- can squeeze through exits of this size+
},
```

**Speed mechanics:**
- `speed = 0` — creature cannot move (rooted)
- `speed = 1` — can move to 1 adjacent room per tick
- `speed = 2` — can move up to 2 adjacent rooms per tick

**Exit traversal:**
- Creature can only take exits matching `size_limit` (e.g., a rat cannot climb a rope exit it's not sized for)
- If `can_open_doors = false`, closed doors block the creature

### Awareness System

The `awareness` table defines what creatures can perceive.

```lua
awareness = {
    sight_range = 1,            -- rooms away to detect player visually
    sound_range = 2,            -- rooms away to hear player
    smell_range = 1,            -- rooms away to smell player/food
},
```

**Perception mechanics:**
- **Same room:** Full perception — creature sees, hears, smells the player immediately
- **Adjacent room (1 exit):** Full sensory range activates if `<range> >= 1`
- **Distant (2+ exits):** Tick fidelity reduced (see Tick System documentation)

Example:
- Rat with `sight_range = 1, sound_range = 2` can:
  - See player if in same room or adjacent
  - Hear player up to 2 rooms away
  - Smell player if in same room or adjacent

---

## Source: `docs/architecture/meta/creature-loading.md`

| `awareness` | `table` | Future-phase perception ranges |

---

## Source: `docs/architecture/meta/creatures.md`

### Sound on Death

When `animate = false` is set during reshape, sound hooks (`stop_by_owner`) silence any ambient loops the creature was playing. The dead state's `on_listen` field provides the new (typically silent) sound description.

---

## Source: `docs/architecture/meta/creature-combat-integration.md`

| Field | Engine consumer | Purpose |
|-------|----------------|---------|
| `vital` | Damage resolution | Hits to vital zones can trigger death when health ≤ 0 |
| `tissue` | Damage penetration | Layers checked in order for armor/damage reduction |
| `on_damage` | Status effects | Tags like `"reduced_movement"` applied when zone is damaged |

### How the Engine Resolves Weapons

1. **Weapon selection:** During combat, the engine picks a weapon from `natural_weapons`. Selection may factor in `zone` (damaged zone = weapon disabled).
2. **Force resolution:** `force` is the base damage value. The engine applies modifiers from defender armor, material hardness, and zone tissue layers.

### Natural Armor

```lua
combat = {
    natural_armor = {
        { material = "hide", coverage = { "body", "head" }, thickness = 2 },
    },
}
```

The engine checks if the struck `body_tree` zone is covered by natural armor. If so, armor's `material` and `thickness` reduce incoming damage.

### Combat Behavior Metadata

```lua
combat = {
    behavior = {
        aggression = "territorial",     -- "passive", "on_provoke", "territorial", "hostile"
        flee_threshold = 0.2,           -- flee when health/max_health < this
        attack_pattern = "sustained",   -- "random", "sustained", "hit_and_run", "ambush", "opportunistic"
        defense = "counter",            -- "dodge", "counter", "flee", "block"
        target_priority = "threatening",-- "closest", "weakest", "threatening"
        pack_size = 1,                  -- expected pack size for encounter scaling
    },
}
```

The combat engine reads these declaratively. `flee_threshold` feeds into morale checks; `attack_pattern` influences weapon selection frequency; `target_priority` determines which prey to engage first.

### Butchery: Engine Processing

2. **Duration:** Game time advances by `duration` (or tick count equivalent).
