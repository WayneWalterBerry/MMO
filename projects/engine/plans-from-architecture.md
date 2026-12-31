# Engine Plans Moved From Architecture Docs

Plans, stages and unbuilt designs removed from `docs/architecture/engine/`, in their original wording. Each section is headed with its source path.

---

## Source: docs/architecture/engine/architecture-decisions.md

### D-15: Meta-Code Format: Deferred

#### Context

With the mutation model settled (D-14) and Lua chosen as the engine language (D-16), the question arises: in what format does the engine store and rewrite object definitions? This is the "meta-code" question — the representation of world code as a first-class data structure.

#### Decision

**Deferred.** Not yet formally decided. However, since Lua is the engine language and Lua's native structures are tables and closures, the meta-code representation will most likely be **Lua tables and closures**. This keeps engine code and world definitions in the same language with no serialization boundary.

The decision awaits prototyping to confirm the representation works at the required scale.

#### Rationale

Deferring avoids locking in a format before we understand the constraints prototyping will reveal. The Lua tables/closures path is the natural fit because:

- Lua tables can hold both data *and* functions simultaneously.
- Closures capture environment, enabling stateful behaviors.
- No translation layer needed — the engine and the world speak the same language.

#### Implications

- Prototyping is the gate on this decision.
- The format must support serialization to cloud storage **[D-18]**.
- If Lua tables/closures are confirmed, mutation becomes a matter of replacing a table entry.

#### Open Questions

- Can full object definitions (tables + closures) be serialized to JSON/cloud cleanly?
- What is the unit of mutation — the whole table, or individual fields?
- Is there a need for a human-readable intermediate form for hand-tuning **[D-17]**?

### D-17: Universe Templates: LLM Once at Build Time + Hand-Tuning + Procedural Variation

#### Context

Each player inhabits a unique universe [D-10]. The question was: how are those universes generated? Options ranged from fully hand-crafted content, to per-player LLM generation (expensive), to fully procedural generation (cheap but low quality). We needed an approach that gives players genuinely distinct worlds without per-player AI costs.

#### Decision

Universe generation follows a **three-stage pipeline**:

1. **Build time** — LLM generates a canonical universe template once when the game ships. This is a one-time cost.
2. **Hand-tuning** — Human authors review and improve the template to raise quality above what the LLM produces alone.
3. **Player start** — A procedural variation system generates a unique multiverse instance per player using deterministic seeds and parameter ranges.

**Key constraint:** No per-player LLM token cost. The LLM is a build tool, not a runtime dependency.

#### Rationale

- **Cost model** — LLM calls are expensive at scale. One build-time call is affordable; one per player is not.
- **Quality floor** — The hand-tuning step ensures the template meets quality standards the LLM alone may not achieve.
- **Player uniqueness** — Procedural variation gives players the sense of a world made for them, without bespoke generation.
- **Reproducibility** — Deterministic seeds mean a universe can be recreated exactly from its seed, enabling debugging and analytics.

#### Implications

- Need a **procedural variation system** capable of seeded, parameterized world generation.
- The universe template format must support **variation points** — parameters the procedural system can adjust.
- Template quality becomes a design responsibility, not an LLM dependency.
- The LLM is a content collaborator, not a server cost.
- "The Company" analytics [D-18] observes divergence from the template across players.

#### Connections to Prior Decisions

| Prior Decision | Relationship |
|----------------|--------------|
| [D-8 §8.4] Player-Per-Universe Model | **Implements** — D-17 defines how those universes are created |
| [D-10] Multiverse MMO Architecture | **Refines** — D-17 answers the generation question D-10 left open |

### D-18: Persistence: Cloud Storage

#### Context

A text-based MMO where players' universes are self-modifying programs needs to persist state between sessions. The question was whether to persist locally (SQLite, as suggested in [D-5]), in the cloud, or both. The mutation model [D-14] and "The Company" analytics concept pushed toward cloud.

#### Decision

**Mutated universe state is persisted in cloud storage.** Players can resume across sessions and devices. Cloud persistence also enables **"The Company"** — an in-game meta-entity and analytics pipeline that observes how player worlds evolve over time.

#### Rationale

- **Session continuity** — players resume a living, self-modified world, not a reset.
- **Cross-device access** — cloud storage is the natural persistence model for a non-local game.
- **"The Company"** — cloud storage enables a layer of universe analytics. "The Company" can observe, track, and potentially react to how worlds diverge.
- **Data richness** — mutated world state is a uniquely valuable signal about player behavior and creativity.

#### Implications

- Need a **cloud storage provider** (specific provider TBD).
- Lua object definitions (tables + closures) must be **serializable to cloud format**; this is a hard technical constraint on D-15.
- "The Company" needs an analytics pipeline reading from cloud storage.
- Local SQLite [D-5] is effectively superseded for persistent world state; cloud is primary.
- Serialization format must handle both the template baseline and the accumulated mutations.

#### Connections to Prior Decisions

| Prior Decision | Relationship |
|----------------|--------------|
| [D-5] Modern IF Architecture | **Supersedes** (local SQLite) — cloud storage replaces local-only persistence |
| [D-14] Mutation Model | **Depends on** — mutated definitions must be serialized and stored |
| [D-17] Universe Templates | **Enables analytics** — cloud stores both template and per-player divergence |

### D-19: Parser: NLP or Rich Synonyms

#### Context

Classic IF parsers use simple verb-noun dispatch: tokenize, strip articles, match verb, find object. This was the recommendation in [D-3]. It works, but it produces a parser that feels mechanical. Our game design calls for natural-feeling interaction. The question was whether to invest in NLP or a different approach.

#### Decision

The parser will **not** be simple verb-noun. Two acceptable approaches:

1. **Natural language processing** — full NLP parsing of player input (grammatical analysis, semantic understanding).
2. **Structured commands with rich synonym/alias mapping** — a large, carefully designed synonym table that makes structured commands feel natural.

**LLM-powered parsing** is acceptable *only* if running locally — no per-interaction token cost. A local LLM is a **stretch goal**, not a requirement for ship.

#### Rationale

- **Player experience** — "grab the old rusty key from the chest" should work, not just "take key".
- **Cost discipline** — LLM parsing at runtime is prohibitively expensive per-interaction; local LLM sidesteps this.
- **Rich synonyms are underrated** — a well-designed synonym table with good alias coverage produces a player experience close to NLP without the infrastructure cost.
- **Extensibility** — as Lua objects can define custom verbs [D-8 §8.1], the parser must support object-specific verb registration.

#### Implications

- The synonym/alias table becomes a significant design artifact — breadth matters.
- If NLP is chosen, a local NLP library (not a cloud API) is required.
- The parser must integrate with Lua's object verb registration system [D-16].
- Fallback to rich synonyms is the safe implementation path; NLP and local LLM are enhancements.

### D-20: Ghost Visibility: Fog of War

#### Context

The ghost mechanic [D-13] allows players from one universe to observe or visit another universe as a "ghost." The question was how much of the host universe a ghost can see. Full universe visibility would be information-heavy and complex to stream. Area-limited visibility simplifies both the player experience and the network architecture.

#### Decision

Ghosts see only the **immediate vicinity** — the current room or area — not the whole universe. This is a **fog-of-war model** applied to inter-universe observation. The host universe's full state is not streamed to the ghost; only the current room's state is shared.

#### Rationale

- **Streaming efficiency** — only current room state must be synchronized, not the entire universe.
- **Information management** — ghosts experiencing only their immediate surroundings creates a more focused, atmospheric interaction.
- **Reduced griefing surface** — limited visibility reduces the ghost's ability to scout or map the host's universe.
- **Network simplicity** — room-scoped synchronization is dramatically simpler than universe-scoped.

#### Implications

- Network sync protocol is **room-scoped**, not universe-scoped.
- Ghost transitions between rooms trigger room-state sync events.
- Ghost players cannot see locked rooms, distant areas, or the overall universe shape.
- This pairs well with the no-merge model [D-21] — the ghost's universe is paused, not synced bidirectionally.

#### Connections to Prior Decisions

| Prior Decision | Relationship |
|----------------|--------------|
| [D-13] Ghost Mechanic | **Refines** — D-20 specifies the visibility constraint for ghosts |
| [D-21] Universe Merge: No Merge | **Paired** — fog of war + no-merge define the full interaction model together |

### D-21: Universe Merge: No Merge

#### Context

Earlier multiverse architecture [D-7] included a roadmap for universe merge mechanics — conflict resolution, CRDTs, OT, or last-write-wins strategies for when two universes interact. This was significant complexity. As the design evolved, the question arose whether merge was actually necessary.

#### Decision

When a ghost is **transformed** into a full participant in a host's universe, they **simply join as-is**. Their own universe **pauses** — it does not merge with, blend into, or conflict-resolve against the host universe. The host universe is canonical; the transformed player plays in it. The ghost's home universe is frozen in place and is resumable when they leave.

**No CRDTs. No OT. No last-write-wins. No merge.**

#### Rationale

- **Radical simplification** — merge logic is one of the hardest problems in distributed systems. Eliminating it removes an entire class of complexity.
- **Clear ownership** — host universe is unambiguously canonical. No conflicts can arise.
- **Narrative coherence** — two independent universes blending would break the narrative logic of each. Separate universes stay separate.
- **Player mental model** — "you're visiting their world" is simpler than "our worlds combined."
- **Universe pause is reversible** — the ghost's home universe isn't destroyed; it waits.

#### Implications

- **Universe Pause** state must be tracked per-universe in cloud storage [D-18].
- Network architecture handles one active universe at a time per player session.
- Ghost-to-participant transformation is a session transition, not a data merge operation.
- Any objects or items the ghost "brings" need explicit transfer mechanics (not automatic merge).
- The ghost's paused universe can be examined or resumed independently.

#### Connections to Prior Decisions

| Prior Decision | Relationship |
|----------------|--------------|
| [D-7] Multiverse MMO Architecture | **Supersedes** — D-21 eliminates the merge/conflict resolution roadmap in D-7 |
| [D-13] Ghost Mechanic | **Resolves** — D-21 defines what happens when a ghost goes full participant |
| [D-20] Ghost Visibility: Fog of War | **Paired** — together D-20 and D-21 define the complete inter-universe interaction model |
| [D-18] Persistence: Cloud Storage | **Requires** — universe pause state must be persisted in cloud |

### Deferred / Open Items

| Item | Status | Tracking |
|------|--------|---------|
| Meta-Code Format (D-15) | Deferred — likely Lua tables/closures; awaiting prototyping | [D-15](#d-15-meta-code-format-deferred) |
| Cloud Storage Provider | TBD — specific provider not yet selected | [D-18](#d-18-persistence-cloud-storage) |
| Lua state serialization format | TBD — must be proven compatible with cloud storage | [D-15](#d-15-meta-code-format-deferred), [D-18](#d-18-persistence-cloud-storage) |
| Parser: NLP vs. rich synonyms | Active but detailed approach TBD | [D-19](#d-19-parser-nlp-or-rich-synonyms) |
| Local LLM for parsing | Stretch goal — not required for ship | [D-19](#d-19-parser-nlp-or-rich-synonyms) |
| Ghost-to-participant transfer mechanics | Design work needed | [D-21](#d-21-universe-merge-no-merge) |

---

## Source: docs/architecture/engine/src-structure.md

### Full Tree

```
src/
├── engine/
│   ├── loader/       — sandboxed loadstring() wrapper; turns Lua source into live objects
│   ├── registry/     — tracks every live object in a universe (by id)
│   ├── mutation/     — replaces a live object definition with a new one (the rewrite engine)
│   ├── containment/  — validates item placement against container constraints
│   └── loop/         — main game loop: read input → dispatch → tick → output
│
├── meta/
│   ├── world/        — room graph: canonical room definitions (1 bedroom with 7 surfaces)
│   ├── objects/      — canonical inanimate object definitions (45+ objects: bed, window, curtains, vanity, mirror, wardrobe, nightstand, desk, lamp, candle, match, matchbox, paper, pen, pencil, knife, needle, thread, pin, cloth, rag, blanket, pillow, chamber-pot, poison-bottle, glass-shard, bandage, terrible-jacket, wool-cloak, sack, rug, and variants)
│   ├── creatures/    — canonical creature definitions (animate beings like rats)
│   ├── templates/    — base object templates for inheritance (sheet, furniture, container, small-item)
│   └── npcs/         — NPC definitions (future use)
│
├── parser/
│   └── verbs/        — verb handlers (31 verbs: look, examine, read, search, feel, smell, taste, listen, take, get, pick, grab, drop, open, close, break, smash, shatter, tear, rip, inventory, light, ignite, extinguish, snuff, write, inscribe, cut, slash, sew, stitch, mend, prick, strike, wear, put, place, and 4 meta-verbs: help, quit, x, find)
│
├── multiverse/
│   ├── instancing/   — fork a canonical template into a new player universe
│   ├── ghosts/       — project a player from universe A as a ghost into universe B
│   └── fog/          — fog-of-war: ghosts see only the room they currently occupy
│
├── persistence/
│   ├── serializer/   — dump/restore live registry state to/from a portable format
│   └── cloud/        — cloud provider adapter (read/write player universe snapshots)
│
├── utils/            — shared helpers (string, table, logging, uuid)
└── config/           — constants, feature flags, engine tunables
```

### `multiverse/`
Inter-universe mechanics. Kept entirely separate from the engine because the engine operates on a single universe instance and has no concept of "other universes".

- **instancing/** — forks a canonical meta/ template into a fresh, isolated registry. Applies procedural variation seeds.
- **ghosts/** — reads a foreign universe's registry (read-only) and injects a ghost proxy object into the host universe.
- **fog/** — restricts what a ghost's player can observe to their current room only.

### `persistence/`
Cloud persistence is an adapter concern — the engine doesn't care where state goes.

- **serializer/** — converts a live registry (Lua tables, closures stripped) into a portable snapshot format and back.
- **cloud/** — provider-specific adapter. Swap S3 for Firebase without touching the rest of the engine.

### `utils/`
Cross-cutting helpers with no domain knowledge. String manipulation, UUID generation, structured logging, table deep-copy. No file in `utils/` imports from any other `src/` directory.

### `config/`
Single source of truth for engine-wide constants: tick rate, max universe size, cloud bucket names, feature flags.

### 3. How far are we? Dependency chain.

We are **zero files written** in `src/` today. Here is the dependency chain from zero to "break mirror works":

```
[1] engine/loader        — sandboxed loadstring() wrapper
        ↓
[2] engine/registry      — object store for a universe
        ↓
[3] engine/mutation      — hot-swap using loader + registry
        ↓
[4] engine/containment   — validator for item placement
        ↓
[5] meta/objects/mirror.lua          — intact mirror definition with mutations table
    meta/objects/mirror-broken.lua   — broken mirror definition
        ↓
[6] parser/synonyms      — "smash", "shatter" → "break"
    parser/verbs/break.lua           — resolves noun, reads mutations, fires rewrite
        ↓
[7] engine/loop          — minimal read/eval/print loop
        ↓
[8] meta/rooms/start-room.lua        — one room containing the mirror
```

**Blockers before writing the mirror:**  
None. The mirror definition (`step 5`) can be written *today* without any engine code existing — it's just a Lua table. The engine pieces (steps 1–4) can also be written independently and in parallel with the meta content.

**Realistic sequencing for a minimal prototype:**  
Steps 1 → 2 → 3 → 4 can be written back-to-back in a single session (each is ~20–40 lines of Lua). Steps 5 and 6 follow immediately. Step 7 is a tiny REPL. Step 8 is one room table. A working "break mirror" prototype is **3–4 hours of writing** once the architecture is clear — which it now is.

### 4. Minimal Prototype

The smallest possible thing that works:

```
src/
├── engine/
│   ├── loader/init.lua      (~30 lines) — load(source, env) wrapper
│   ├── registry/init.lua    (~40 lines) — table keyed by id, get/set/list
│   └── mutation/init.lua    (~20 lines) — registry:set(id, loader.load(new_source))
├── meta/
│   ├── world/start-room.lua (~20 lines) — one room, one exit (nowhere), contains mirror
│   ├── objects/mirror.lua   (~15 lines) — intact mirror table
│   └── mutations/
│       └── mirror-break.lua (~15 lines) — broken mirror table
├── parser/
│   ├── synonyms/init.lua    (~10 lines) — { break={smash,shatter,destroy} }
│   └── verbs/break.lua      (~25 lines) — dispatch to mutation
└── engine/loop/init.lua     (~40 lines) — io.read() REPL, routes to verbs
```

Total: ~215 lines of Lua to reach a runnable "break mirror" demo.  
No cloud. No multiverse. No ghosts. Just the mutation engine proving itself.

### What Comes After the Prototype

Once the prototype validates the mutation model, the build-out order is:

1. Expand `meta/objects/` and `meta/mutations/` (content sprint)
2. `parser/` — full synonym tables and verb coverage
3. `persistence/serializer/` — snapshot the registry so a session can be resumed
4. `multiverse/instancing/` — fork universes per player
5. `persistence/cloud/` — connect serializer to cloud
6. `multiverse/ghosts/` + `multiverse/fog/` — inter-universe mechanics last

---

## Source: docs/architecture/engine/versioning.md

### CLI Usage

#### Command

```bash
lua src/main.lua --version
```

#### Output

```
MMO built 2026-03-21 16:45
```

#### Implementation

The build script embeds the timestamp into a generated constant or file that `src/main.lua` reads:

```lua
-- src/main.lua (early, before game loop)

if arg[1] == "--version" then
    local buildTimestamp = "2026-03-21 16:45"  -- Embedded at build time
    print("MMO built " .. buildTimestamp)
    os.exit(0)
end
```

**Alternatively, generate a file at build time:**

```lua
-- src/main.lua
if arg[1] == "--version" then
    -- Read from generated file or constant
    local file = io.open("src/.build-timestamp", "r")
    local timestamp = file:read("*a"):match("^%s*(.-)%s*$")  -- trim
    file:close()
    print("MMO built " .. timestamp)
    os.exit(0)
end
```

**Build script generates `src/.build-timestamp`:**

```powershell
$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm"
Set-Content -Path "src/.build-timestamp" -Value $timestamp
```

### Testing Versions

#### CLI

```bash
# Verify version command
lua src/main.lua --version

# Should output something like:
# MMO built 2026-03-21 16:45

# Verify local CLI test
lua src/main.lua --room start-room --no-ui
# Should work without version errors
```

#### Web

```bash
# Check version messages in browser console
# 1. Load index.html
# 2. Open DevTools (F12)
# 3. Look for "Loading Bootstrapper (2026-03-21 16:45)..." messages
# 4. Verify timestamp matches build time
```

#### Integration

```bash
# Verify CLI shows timestamp
lua -c "
local buildTimestamp = '2026-03-21 16:45'  -- Read from generated file in real implementation
print('Engine built: ' .. buildTimestamp)
"

# Should match the timestamp in web bootstrap messages
```

### Recommendations for Smithers

#### V1 Implementation

1. Create `src/.build-timestamp` file (will be generated at build time)
2. Update build scripts to generate timestamp
3. Add `--version` flag to `src/main.lua` to read `src/.build-timestamp`
4. Test CLI: `lua src/main.lua --version`
5. Wire timestamp into web bootstrapper
6. DELETE `src/version.lua` (no longer needed)

#### Ongoing

- Just run the build script
- Each build automatically captures the timestamp
- No manual version maintenance
- CLI and web both show the same build timestamp

---

## Source: docs/architecture/engine/containment-constraints.md

### Layer 5 — Weight Capacity

Weight is typically a "soft" constraint for gameplay. The game might allow packing a bit over capacity (backpack strain), or offer magical bags. Size and category are "hard" constraints. When weight is exceeded, a reasonable failure message is: *"The \[container\] is too heavy to carry"* or *"The \[container\] sags under the weight."*

### 6. The Authoring Workflow

The LLM's role here is important. When a new object is authored (via the LLM content pipeline), the LLM assigns:

- `size` tier (1–6)
- `categories` list
- `container` table (if the object can hold things), with `max_item_size`, `capacity`, and optional `accepts`/`rejects`

This is the *only* point where LLM judgment enters the containment system. At runtime, everything is deterministic table lookups. The LLM makes the semantic decisions once at authoring time; the engine enforces them mechanically at play time.

**Guidance for LLM authors:**

| Object type | Typical size | Has container? |
|---|---|---|
| Coin, key, ring | 1 (tiny) | No |
| Book, dagger, mirror | 2 (small) | No |
| Sack, sword, lantern | 3 (medium) | Sack: yes |
| Chest, drawer, backpack | 4 (large) | Yes |
| Desk, wardrobe | 5 (huge) | If it has storage: yes |
| Elephant, boulder | 6 (massive) | No (living/inanimate) |

### 7. Edge Cases

**Taking from a nested container:**  
A TAKE from a nested container is the inverse path. The `GET` verb must resolve the full containment path (walk `.location` links), then validate that the item is reachable (not inside a locked container). This is a separate concern from put-validation.

**Living containers (stomach, mouth):**  
For objects like a stomach or bag-of-holding (if the game ever goes there), `container` is simply populated with appropriate values. No special-casing needed. The tier system handles the physics; `accepts`/`rejects` handles the biology ("stomach" accepts "food", "drink"; rejects "metal", "weapon").

---

## Source: docs/architecture/engine/effects-pipeline.md

### 2.3 Shipped Effect Types

**Not yet implemented** (registered when subsystems arrive):

| Effect Type | Subsystem | Use Case |
|-------------|-----------|----------|
| `trigger_event` | event dispatch | Fire named event into game loop |
| `fsm_transition` | `fsm.transition()` | Force state change on another object |
| `spawn_object` | loader + registry | Materialize a new object |
| `destroy_object` | registry | Remove an object from the world |

### 3.4 Narration Integration

For the day-one implementation, the transition message and effect message cover all cases. The `after_effect` narrative hook exists for future atmospheric text (e.g., room reactions to the player's injury).

### 3.8 GOAP Planning Integration

The `warns` field is advisory — the planner can use it for future "avoid danger" goals.

### 4.4 Interceptor Examples (Hypothetical)

**Poison immunity cancels effect (before_effect):**

```lua
effects.add_interceptor("before", function(effect, ctx)
    if effect.type ~= "inflict_injury" then return end
    if not effect.injury_type then return end
    local player = ctx.player
    if player.immunities and player.immunities[effect.injury_type] then
        print("You feel the poison trying to take hold, but your body resists.")
        return "cancel"
    end
end)
```

**Achievement trigger (after_effect):**

```lua
effects.add_interceptor("after", function(effect, ctx)
    if effect.type == "inflict_injury" and effect.injury_type == "poisoned-nightshade" then
        ctx.player.achievements = ctx.player.achievements or {}
        ctx.player.achievements["tasted_death"] = true
    end
end)
```

### 5.1 Adding New Effect Types

New effect types require **zero changes** to the pipeline module. A system registers its handler at startup:

```lua
-- In src/engine/buffs.lua (hypothetical future module)
local effects = require("engine.effects")

effects.register("add_buff", function(effect, ctx)
    ctx.player.buffs = ctx.player.buffs or {}
    ctx.player.buffs[#ctx.player.buffs + 1] = {
        id = effect.buff_type,
        duration = effect.duration or 10,
        magnitude = effect.magnitude or 1,
    }
    if effect.message then print(effect.message) end
end)
```

That's it. Any object can now declare `{ type = "add_buff", buff_type = "strength", duration = 5 }` and the pipeline routes it. No verb handler changes. No pipeline changes.

### 5.2 Future Effect Types

| Effect Type | Subsystem | Use Case | Priority |
|-------------|-----------|----------|----------|
| `heal_injury` | injury system | Antidote application, bandage | High (pairs with inflict) |
| `add_buff` | buff/debuff system | Strength potion, speed boost | Medium |
| `remove_buff` | buff/debuff system | Debuff cure, buff expiration | Medium |
| `environmental_damage` | room hazard system | Fire, flooding, cold | Low |
| `teleport` | room/movement system | Teleportation scroll, trap door | Low |
| `modify_skill` | skill system | Temporary skill boost/penalty | Medium |
| `create_light` | lighting system | Magic illumination | Low |

### 5.4 Multiplayer Considerations

For effects on other players (future MMO feature), the ctx table carries the target. The current `mutate` handler already demonstrates target resolution via `ctx.registry`. The `inflict_injury` handler always targets `ctx.player` today — future combat extends this with `effect.target` resolution.

### 6.2 Migration Phases (Status)

**Phase 1: Create the pipeline** — ✅ COMPLETE
- `src/engine/effects.lua` shipped with `process()`, `normalize()`, `register()`, `unregister()`, `has_handler()`
- Five built-in handlers registered: `inflict_injury`, `narrate`, `add_status`, `remove_status`, `mutate`
- Before/after interceptor infrastructure shipped (empty — zero overhead)

**Phase 2: Refactor verb handlers** — ✅ COMPLETE
- Inline effect checks replaced with `effects.process()` calls
- The `os.exit(0)` bug in the taste handler is eliminated

**Phase 3: Object migration** — ✅ FIRST MIGRATION COMPLETE (poison-bottle)
- `poison-bottle.lua` fully migrated: `effects_pipeline = true`, structured effect tables, `pipeline_effects` array
- Objects using legacy string effects continue working via `normalize()`
- Remaining objects migrate at Flanders's pace

**Phase 4: Register future handlers** — ONGOING
- `add_status` and `remove_status` shipped ahead of schedule
- `mutate` shipped ahead of schedule
- `heal_injury` needed when antidote objects are built

### 6.3 Verb Handler Refactoring (Completed)

| Handler | Previous Pattern | Status |
|---------|-----------------|--------|
| `stab`/`cut`/`hit` | `obj.on_stab` table → direct `injuries.inflict()` | Route through pipeline as needed |

### 6.4 What Did NOT Change

- **Traverse effects** — `traverse_effects.lua` continues to work independently (future: may route through pipeline)

### 7.3 Traverse Effects: Convergence Path

`traverse_effects.lua` is an independent effect processor for exit-traversal effects (wind extinguishes candles). It has its own registry pattern: `traverse_effects.register(type, handler)`.

Long-term, traverse effects can route through the unified pipeline:

```lua
-- Future: traverse_effects.lua delegates to effects.lua
traverse_effects.register("trap_effect", function(effect, ctx)
    effects.process(effect, ctx)
end)
```

This is not a day-one change. The two systems coexist cleanly.

### Appendix A: Complete Effect Declaration Reference (Shipped)

**Not yet implemented** (register when subsystems arrive):

```lua
-- fsm_transition: Force state change on another object (FUTURE)
{ type = "fsm_transition",
  target_id = "candle",      -- REQUIRED: object to transition
  to_state = "extinguished", -- REQUIRED: target state
  verb_hint = "extinguish",  -- for FSM transition matching
}

-- trigger_event: Fire a named event into the game loop (FUTURE)
{ type = "trigger_event",
  event = "alarm_triggered",   -- REQUIRED: event name
  args = { room = "cellar" },  -- event-specific payload
}

-- spawn_object: Create a new object (FUTURE)
{ type = "spawn_object",
  template = "smoke-cloud",    -- REQUIRED: object template ID
  location = "current_room",   -- "current_room" | "inventory" | room ID
  overrides = { duration = 5 },
}

-- destroy_object: Remove an object from the world (FUTURE)
{ type = "destroy_object",
  target_id = "glass-vial",   -- REQUIRED: object to remove
  message = "The vial shatters into dust.",
}
```

---

## Source: docs/architecture/engine/event-hooks.md

### 2.2 Currently Active Hooks

| Hook | Location | Implementation | Pipeline Status |
|------|----------|----------------|-----------------|
| `on_traverse` | `traverse_effects.lua` + `verbs/init.lua` | Wind effect extinguishes candles on exit traversal | Independent (future convergence) |
| `on_equip_tick` | Game loop (future) | ❌ Designed, not implemented. Fires each turn while item is worn. Use cases: rust, warmth, curse effects. | **Planned** |

| Sub-Case | Trigger | Example | Hook Needed |
|----------|---------|---------|-------------|
| **Spatial contact** | Player enters area with trap | Bear trap, pit trap, gas cloud | `on_enter_room` or `on_take` (not yet implemented) |

### 4.2 Sensory Contact (Glass Shard Pattern)

**Current:** `on_feel_effect = "cut"` checked inline by feel verb handler.

**Proposed:** Standardize to structured effect on any sensory callback:

```lua
-- src/meta/objects/glass-shard.lua (proposed)
states = {
    default = {
        on_feel = "SHARP! The edge bites into your finger...",
        on_feel_effect = {
            type = "inflict_injury",
            injury_type = "minor-cut",
            source = "glass-shard",
            location = "finger",
            damage = 3,
        },
    },
}
```

After the verb handler prints the sensory text, it checks for `on_{verb}_effect` and passes it to `effects.process()`. This generalizes to any sensory verb:

| Field | Verb | Example |
|-------|------|---------|
| `on_feel_effect` | feel | Glass shard cuts finger |
| `on_taste_effect` | taste | Poison detected (weaker dose than drinking) |
| `on_smell_effect` | smell | Noxious gas causes nausea |
| `on_touch_effect` | take | Thorny vine pricks hand |

### 4.3 Spatial Contact (Bear Trap Pattern)

**Case B: Hidden trap — player walks into it** — requires `on_enter_room` hook

```lua
-- In room metadata (room with hidden pit trap)
on_enter_room = {
    type = "trap_effect",
    trap_id = "pit-trap",
    injury_type = "bruised",
    damage = 6,
    location = "leg",
    avoid_check = { skill = "perception", difficulty = 3 },
    hit_message = "The floor gives way! You tumble into a shallow pit.",
    avoid_message = "You notice the loose flagstones just in time and step around them.",
    one_shot = true,
}
```

This requires implementing the `on_enter_room` hook from the planned catalog (see `about.md` section 4.2). The `trap_effect` subtype handler would:

1. Check if `one_shot` and already triggered → skip
2. Check `avoid_check` against player skills → print avoid_message and skip
3. Call `injuries.inflict(player, injury_type, trap_id, location, damage)`
4. Print `hit_message`
5. Mark trap as triggered (if `one_shot`)

### 4.4 Hidden Object Considerations

For a hidden bear trap (`is_hidden = true`):

| Player Action | What Happens | Hook/System |
|---------------|-------------|-------------|
| `look` in room | Trap not listed (hidden) | Existing: hidden objects excluded from room description |
| `search` room | Trap revealed if perception check passes | Existing: search system with skill gates |
| `feel` around room | "Something metal under the debris" | Existing: sensory per-state text |
| `take trap` (after revealed) | Trap snaps: injury + FSM transition to `sprung` | Transition effect (existing pattern) |
| `go` into room (trap on floor) | Trap springs on entry | `on_enter_room` hook (proposed) |
| `traverse` exit with trap | Trap springs on traversal | `on_traverse` hook with `trap_effect` subtype |

**Key distinction:** If the trap is an **object in the room**, it uses transition effects triggered by verbs (take, feel). If the trap is a **room-level hazard**, it uses `on_enter_room` or `on_traverse` hooks declared in room metadata.

### 6.1 Complete Taxonomy (Updated)

| Category | Hook/Trigger | When It Fires | Example Objects | Injury Path | Status |
|----------|-------------|---------------|-----------------|-------------|--------|
| **Consumption** | FSM transition with `effect` | Player drinks/eats, transition executes | Poison bottle, bad food, tainted water | `trans.effect → effects.process() → injuries.inflict()` | ✅ **Shipped** |
| **Sensory Contact** | `on_{verb}_effect` on state | Player touches/feels/tastes object | Glass shard, hot iron, toxic plant | `state.on_taste_effect → effects.process() → injuries.inflict()` | ✅ **Shipped** |
| **Verb Contact** | `on_{verb}` table on object | Player stabs/cuts/hits with object | Knife (self-harm), blunt weapon | `obj.on_stab → injuries.inflict()` (route through pipeline as needed) | Existing |
| **Spatial Trap** | `on_enter_room` hook | Player enters room with trap | Pit trap, gas cloud, falling rocks | `hook handler → effects.process() → injuries.inflict()` | Planned |
| **Traversal Trap** | `on_traverse` hook | Player moves through exit | Tripwire, collapsing passage | `hook handler → effects.process() → injuries.inflict()` | Planned (hook exists) |
| **Acquisition Trap** | FSM transition on `take` | Player picks up trapped object | Bear trap, cursed item | `trans.effect → effects.process() → injuries.inflict()` | ✅ **Shipped** |
| **Duration/Tick** | `injuries.tick()` | Each game turn while injury active | Poison ticking, bleeding progression | `injuries.tick() → damage accumulation → state transitions` | Existing |
| **Environmental** | `on_timer` hook (room-level) | Turn counter reaches threshold | Room on fire, flooding, freezing | `hook handler → effects.process() → injuries.inflict()` | Planned |
| **Equipment** | `on_wear` / `on_remove_worn` callbacks | Player equips/unequips item | Armor stat application, pot smell, cursed items | `obj.on_wear(obj, ctx)` — object callback, per-object pattern | ✅ **Shipped** |
| **Equipment Tick** | `on_equip_tick` callback | Each game turn while item worn | Rust, warmth drain, curse effects | `obj.on_equip_tick(obj, ctx)` — per-turn while worn | Planned |

### 6.2 Injury-Causing Hook Summary

| Hook Name | Status | Needed For | Priority |
|-----------|--------|-----------|----------|
| FSM `trans.effect` | ✅ **Routes through `effects.process()`** | Poison bottle, bear trap on take | **DONE** |
| `on_{verb}_effect` | ✅ **Routes through `effects.process()`** | Glass shard, poison bottle taste | **DONE** |
| `on_enter_room` | ✅ **Implemented** | Pit trap, gas cloud, room hazards | **DONE** — Issue #101 |
| `on_traverse` | ✅ Implemented (independent) | Tripwire, collapsing passage | Future: route through pipeline |
| `on_pickup` | ✅ **Implemented** | Cursed items, weight effects | **DONE** — Issue #101 |
| `on_timer` | ❌ Designed, not implemented | Room-level environmental damage | **LOW** — injury tick handles per-object duration |
| `on_wear` | ✅ **Implemented** | Armor registration, smell narration, cursed items | **DONE** |
| `on_remove_worn` | ✅ **Implemented** | Armor de-registration, stat removal, curse resistance | **DONE** |
| `on_equip_tick` | ❌ Designed, not implemented | Per-turn worn effects (rust, warmth, curse) | **MEDIUM** — needed for duration-based equipment effects |

### 7.1 Gap Analysis

| Gap | Severity | Status | Resolution |
|-----|----------|--------|------------|
| **No `trap_effect` subtype** | 🟡 Medium | ❌ Still open | Add `trap_effect` handler to `on_traverse` |
| **Hook framework not centralized** | 🟡 Medium | ❌ Still open | Migration per `about.md` Section 7 |
| **No equipment event hooks** | 🟡 Was Medium | ✅ **RESOLVED** | `on_wear` and `on_remove_worn` implemented in verb handlers. `on_equip_tick` designed, not yet implemented. |

### 7.2 Is the Event System Extensible Enough?

**What still needs to happen:**

1. ✅ **Implemented `on_enter_room` and `on_exit_room` hooks** for spatial traps and room events (Issue #101)
2. **Add `trap_effect` subtype** to `on_traverse` for traversal traps
3. **Migrate remaining objects** to structured effect tables (at Flanders's pace; legacy format still works)

### 8.4 Worked Examples

#### Pit Trap (Spatial → Injury on Room Entry — Future)

```lua
-- Room metadata (not yet implemented — requires on_enter_room hook)
on_enter_room = {
    type = "trap_effect",
    trap_id = "pit-trap",
    injury_type = "bruised",
    damage = 6,
    location = "leg",
    hit_message = "The floor gives way beneath you! You tumble into a shallow pit.",
    avoid_check = { skill = "perception", difficulty = 3 },
    avoid_message = "You notice the loose flagstones and step carefully around them.",
    one_shot = true,
}
```

### 9.2 Remaining Work

| Priority | Task | Effort | Enables |
|----------|------|--------|---------|
| **P2** | Implement `on_enter_room` hook + `trap_effect` subtype | Medium | Spatial traps (pit, gas) |
| **P2** | Add `trap_effect` subtype to existing `on_traverse` | Small | Traversal traps (tripwire) |
| **P3** | Migrate `traverse_effects.lua` into `src/engine/hooks/` structure | Small | Clean module organization |
| **P3** | Implement remaining hooks from catalog (`on_pickup`, `on_drop`, etc.) | Large (per hook) | Future mechanics |

### 11. Equipment Event Hooks (v3.0)

| Hook | When It Fires | Status | Use Cases |
|------|--------------|--------|-----------|
| `on_equip_tick` | Each game turn while item is worn | ❌ **Planned** | Rust accumulation, warmth drain, curse damage per turn |

```lua
-- on_equip_tick (FUTURE): fires once per game loop tick for each worn item
-- Signature: obj.on_equip_tick(obj, ctx)
-- Designed but not yet implemented in the game loop
```

- Future: `on_equip_tick` may route through the effect pipeline for duration-based effects like rust or curse damage

---

## Source: docs/architecture/engine/material-properties.md

### 3. Engine Changes Required

#### 3.1 New Data Layer: Material Registry

A new Lua module that maps material names to property tables:

```lua
-- src/engine/materials/init.lua
local materials = {
    wax = {
        density = 900,           -- kg/m³
        melting_point = 60,      -- °C (simplified from DF's Urist scale)
        ignition_point = 230,    -- °C
        hardness = 2,            -- 1-10 Mohs-inspired scale
        flexibility = 0.8,       -- 0.0 = rigid, 1.0 = fully flexible
        absorbency = 0.0,        -- 0.0 = waterproof, 1.0 = sponge
        opacity = 0.6,           -- 0.0 = transparent, 1.0 = opaque
        value = 1,               -- economic value multiplier
        flammability = 0.7,      -- 0.0 = fireproof, 1.0 = flash-combustible
        conductivity = 0.0,      -- 0.0 = insulator, 1.0 = conductor
    },
    iron = {
        density = 7870,
        melting_point = 1538,
        ignition_point = nil,    -- won't burn
        hardness = 8,
        flexibility = 0.3,
        absorbency = 0.0,
        opacity = 1.0,
        value = 5,
        flammability = 0.0,
        conductivity = 0.8,
        rust_susceptibility = 0.9,
    },
    fabric = {
        density = 300,
        melting_point = nil,     -- chars, doesn't melt
        ignition_point = 250,
        hardness = 1,
        flexibility = 1.0,
        absorbency = 0.8,
        opacity = 0.3,
        value = 2,
        flammability = 0.6,
        conductivity = 0.0,
    },
    wood = {
        density = 600,
        melting_point = nil,
        ignition_point = 300,
        hardness = 4,
        flexibility = 0.2,
        absorbency = 0.3,
        opacity = 1.0,
        value = 3,
        flammability = 0.5,
        conductivity = 0.0,
    },
    glass = {
        density = 2500,
        melting_point = 1400,
        ignition_point = nil,
        hardness = 6,
        flexibility = 0.0,
        absorbency = 0.0,
        opacity = 0.1,
        value = 4,
        flammability = 0.0,
        conductivity = 0.0,
        fragility = 0.9,        -- 0.0 = unbreakable, 1.0 = shatters easily
    },
    brass = {
        density = 8500,
        melting_point = 930,
        ignition_point = nil,
        hardness = 6,
        flexibility = 0.1,
        absorbency = 0.0,
        opacity = 1.0,
        value = 8,
        flammability = 0.0,
        conductivity = 0.6,
    },
}
```

**Design decision:** Use real-world-inspired units where possible (°C for temperature, Mohs-inspired 1-10 for hardness, 0.0-1.0 normalized for ratios). This keeps the data understandable to designers without requiring custom unit conversions.

#### 3.2 Extension to FSM Tick: Threshold Checking

The current FSM tick loop does two things:
1. Decrement timers
2. Fire auto-transitions when timers expire

We add a third step: **check property thresholds.**

```lua
-- Pseudocode for extended FSM tick
function fsm.tick(obj, context)
    -- Step 1: Existing timer logic
    if obj._timer then
        obj._timer = obj._timer - 1
        if obj._timer <= 0 then
            fire_auto_transition(obj)
        end
    end

    -- Step 2: NEW — threshold checks
    if obj.thresholds then
        local mat = materials[obj.material]
        for _, threshold in ipairs(obj.thresholds) do
            if threshold.condition(obj, mat, context) then
                fire_threshold_transition(obj, threshold)
            end
        end
    end
end
```

**Threshold definition on objects:**

```lua
-- In a candle object definition:
thresholds = {
    {
        id = "melt",
        condition = function(obj, mat, ctx)
            return ctx.ambient_temperature and mat.melting_point
                and ctx.ambient_temperature > mat.melting_point
        end,
        transition = "melted",
        message = function(obj)
            return "The " .. obj.name .. " softens and melts into a waxy puddle."
        end,
        mutate = {
            weight = function(cur) return cur * 0.5 end,
            keywords = { remove = "solid", add = "puddle" },
        },
    },
    {
        id = "ignite",
        condition = function(obj, mat, ctx)
            return ctx.ambient_temperature and mat.ignition_point
                and ctx.ambient_temperature > mat.ignition_point
        end,
        transition = "burning",
        message = "The wax catches fire!",
    },
}
```

#### 3.3 Context Object: Environmental State

Threshold conditions need access to environmental state. We introduce a **context object** passed through the tick:

```lua
local context = {
    ambient_temperature = room.temperature or 20,  -- °C, default room temp
    wetness = room.wetness or 0.0,                  -- 0.0 = dry, 1.0 = submerged
    light_level = room.light_level or 0,            -- 0 = darkness
    -- Extensible: add new environmental properties without engine changes
}
```

This context is assembled per-room at tick time and passed to all threshold conditions. The engine doesn't understand what "temperature" or "wetness" means — it just passes data.

#### 3.4 Material Property Resolution in Guards

FSM transition guards can reference material properties:

```lua
transitions = {
    melt = {
        trigger = "auto",
        from = "solid", to = "melted",
        guard = function(obj, ctx)
            local mat = materials[obj.material]
            return mat and mat.melting_point
                and ctx.ambient_temperature > mat.melting_point
        end,
    },
    rust = {
        trigger = "auto",
        from = "intact", to = "rusted",
        guard = function(obj, ctx)
            local mat = materials[obj.material]
            return mat and mat.rust_susceptibility
                and ctx.wetness > 0.5
                and mat.rust_susceptibility > 0.5
        end,
        mutate = {
            description = "The iron surface is blotched with orange rust.",
            weight = function(cur) return cur * 0.95 end,
        },
    },
}
```

### 4.3 Suggested P8 Addendum

> **Principle 8 Addendum — Material Properties:**  
> Objects may declare a `material` property that references a shared material registry. The material registry maps material names to tables of numeric physical properties (density, melting point, hardness, etc.). The engine resolves material properties at runtime but assigns no semantic meaning to them. Threshold conditions on objects reference material properties to determine when auto-transitions fire. The material registry is metadata — adding new materials or properties requires zero engine changes.

### 5.2 Material-Derived Mutations

A special `mutate` pattern for properties derived from material data:

```lua
mutate = {
    -- Direct value from material table
    max_sharpness = { from_material = true, property = "sharpness_max" },
    -- Computed from material + current value
    weight = function(obj)
        local mat = materials[obj.material]
        return obj.size * mat.density / 1000
    end,
}
```

This keeps the `mutate` field as the universal property-change mechanism while allowing material properties to inform what values are set.

### 6.2 Event-Driven vs. Per-Tick Checking

**Recommendation:** Per-tick checking. Our room-scoped tick (5-20 objects) makes event-driven optimization unnecessary. If we ever scale to hundreds of active objects per room (unlikely for text IF), revisit.

### 7. Implementation Roadmap

#### Phase 1: Material Registry (LOW risk)
1. Create `src/engine/materials/init.lua` with initial material table
2. Load material registry at engine startup
3. Expose `materials.get(name)` → property table
4. No existing behavior changes

#### Phase 2: Threshold Checking in FSM Tick (MEDIUM risk)
1. Extend `fsm.tick()` to check `obj.thresholds` after timer logic
2. Add `context` parameter to tick (room environmental state)
3. Fire threshold transitions through existing `fsm.apply_state()` path
4. Existing timer-only objects unaffected (no `thresholds` field = no checks)

#### Phase 3: Object Adoption (LOW risk, iterative)
1. Add `material = "wax"` to candle (already conceptual)
2. Add threshold for melting near fire sources
3. Add `material = "iron"` to brass-key, rust threshold
4. Expand material table as designers add new objects

#### Phase 4: Material-Aware Description Generation (MEDIUM risk)
1. Sensory callbacks can reference material properties for richer descriptions
2. `on_feel` can report hardness, flexibility, temperature
3. `on_smell` can report flammability indicators
4. Description generation remains in object metadata, not engine logic
