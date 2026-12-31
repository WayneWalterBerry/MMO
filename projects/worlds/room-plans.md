# Room Plans Moved from Architecture Docs

Plans, stages, unbuilt designs, and checklists copied in their original wording from `docs/architecture/`.

---

## Source: `docs/architecture/rooms/room-exits.md`

**As of Phase 2, all exits are portal objects.** The system moved from inline exit definitions to first-class portal objects with FSM state machines. This enables complex passage behavior (locked doors, barred gates, broken windows) through reusable portal semantics rather than special-case logic.

### 8. Passage Constraints and Containment

Portals enforce size/weight constraints via `max_carry_size` and `max_carry_weight`. These are checked **before** traversal (validation left to verb handler or future `engine/traversal` module).

The constraints are **static** across all portal states. A door that's `open` has the same carrying limit as when it's `closed` — the doorway geometry doesn't change, only its traversability.

### Future: Traversal Validation Module

A dedicated `src/engine/traversal/init.lua` module (not yet implemented) will validate:
1. Player size fits through portal
2. Each carried item fits size/weight constraints
3. If portal requires hands-free, player can't carry items in hands

For now, constraint checking is stub/future work.

No object mutation happens (code rewrite). The portal object persists; only its `_state` changes in memory and gets persisted to save files.

### 13. Future Considerations

1. **Traversal validation module** (`src/engine/traversal/init.lua`) — currently stub; will validate player/item size/weight constraints
2. **Dynamic exit lists** — currently computed from `room.exits`; future: might auto-generate from portal instances
3. **Portal descriptions in room output** — currently inline in `room.exits`; might migrate to portal object's `room_presence` field
4. **One-way portals** — portals can exist in one room without reciprocal in target room (intentional; supports one-way passages)
5. **Boundary portals** — portals that are always impassable or permanently blocked (future design)

---

## Source: `docs/architecture/rooms/dynamic-room-descriptions.md`

### How Portals Affect Exit Rendering

Each exit entry in `room.exits` is now a thin reference:

```lua
exits = {
    north = { portal = "bedroom-hallway-door-north" },
    window = { portal = "bedroom-courtyard-window-out" },
    down = { portal = "bedroom-cellar-trapdoor-down" },
}
```

When rendering `look` output, the engine:

1. Iterates each direction in `room.exits`
2. Resolves the `portal` reference to the actual portal object from the registry
3. Reads the portal's current FSM state
4. Uses the portal object's `name` and `description` from that state
5. Appends traversability status based on the state's `traversable` flag

**Example output:**

```
Exits:
  north: a heavy oak door (barred)
  window: the leaded glass window (locked)
  down: a narrow trapdoor (open)
```

The state name comes from the portal's current `_state`, and the display uses the portal's state-specific `name` or `description`.

### Difference from Inline Objects

**Before (Phase 1):** Exits were inline tables in the room definition:

```lua
exits = {
    north = {
        target = "hallway",
        name = "a heavy oak door",
        open = true,
        locked = false,
        description = "A door...",
    }
}
```

**Now (Phase 2):** Exits reference portal objects:

```lua
exits = {
    north = { portal = "bedroom-hallway-door-north" }
}
-- Portal object lives in src/meta/objects/bedroom-hallway-door-north.lua
-- with full FSM, sensory properties, and state-dependent descriptions
```

**Key difference:** Portal objects are **mutable via FSM** rather than being inline, static data. When a door opens, the portal object's `_state` changes from `closed` to `open`. The next `look` call automatically picks up the new state without rewriting the room file.

### Replacing `on_look`

Rooms should NOT define `on_look` for standard description composition. The engine handles it. If a room defines `on_look`, the engine calls it instead of composing — this is the escape hatch for special cases.

The `on_look` override should be rare. If you need custom behavior, you almost certainly need a mutation or a special event, not a custom look handler.

### 10. Interaction with Room Template

The room template (`src/meta/templates/room.lua`) does not need changes. The template provides structural defaults. The dynamic composition is an engine behavior, not a template property.

However, the template documentation should note that room `description` must follow the permanent-features-only rule.

### 12. File Changes Required

#### Room File Updates
- `src/meta/rooms/start-room.lua` — remove object references from `description`, remove custom `on_look` (engine handles it)

#### Object File Updates
All objects that appear in rooms need a `room_presence` field:
- `src/meta/objects/bed.lua`
- `src/meta/objects/nightstand.lua`
- `src/meta/objects/vanity.lua`
- `src/meta/objects/wardrobe.lua`
- `src/meta/objects/rug.lua`
- `src/meta/objects/window.lua`
- `src/meta/objects/curtains.lua`
- `src/meta/objects/chamber-pot.lua`
- (Plus their mutated variants where applicable)

#### Engine Updates
- `src/engine/loop/init.lua` — update `cmd_look` to use `compose_room_view` pattern (iterate `room.contents`, use `room_presence`, render exits)

#### Documentation Updates
- `docs/architecture/src-structure.md` — note dynamic composition pattern
- `containment-constraints.md` — add surface visibility rules
- `room-exits.md` — update section 9 about `on_look`
- `docs/contributing/objects.md` — add `room_presence` field, authoring rules

### 13. Open Questions

1. **Object ordering across mutations.** When an object mutates and the ID changes, does the ordering in `room.contents` update? The mutation engine should handle this.
2. **Ambient light from objects.** A lit candle changes room ambiance. Should objects have a `room_ambient` field that modifies the room atmosphere? Future design.
3. **Spatial relationships.** "The curtains hang in front of the window" — spatial relationships between objects are not modeled. This is a future concern; for now, each object's `room_presence` is independent.
4. **Object grouping.** In rooms with many objects, should they be grouped? ("Several pieces of furniture line the walls.") Future UX design.
