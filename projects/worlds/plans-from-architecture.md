# World and Level Plans Moved From Architecture Docs

Plans removed from `docs/architecture/engine/`, in their original wording. Each section is headed with its source path.

---

## Source: docs/architecture/engine/levels.md

### Consumer: Status Bar

`engine/ui/status.lua` reads `room.level` via `status.get_level(room)`. If present, it displays `Lv 1: The Awakening — THE BEDROOM`. The hardcoded `LEVEL_MAP` fallback can be removed once all rooms carry the field.

### Engine Integration (Future)

The level data is passive for now — the engine does not enforce boundaries or check completion. Future integration points:

1. **Status bar** — Already works via `room.level` (Smithers).
2. **Completion check** — Engine loop checks `completion` criteria on room transitions; fires `on_level_complete` callback.
3. **Boundary enforcement** — On exit transitions matching `boundaries.exit`, engine checks `restricted_objects` against player inventory and warns/blocks.
4. **Level loader** — Engine loads level definitions at startup to build a level registry alongside the room registry.

These are additive — the data model supports them without schema changes.

### Design Principles

5. **Extensible** — New completion types (`solve_puzzle`, `collect_item`, `defeat_enemy`) can be added to the `type` field without schema changes.
