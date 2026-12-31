# Overview and Bug Reporting Plans Moved from Architecture Docs

Plans and unbuilt designs removed from `docs/architecture/overview.md` and `docs/architecture/bug-reporting.md`, in their original wording. Each top-level heading is the source path. Code samples are design sketches, not current code.

---

# docs/architecture/overview.md

## The System Stack

### Layer 2.5: Terminal UI (Split-Screen Display)

**See Also:** Detailed design in (future: `docs/design/terminal-ui.md`)

### Layer 2.75: Timed Events & Ambient Output

**Design:** Objects declare embedded timers that emit ambient events to the output window.

**Types:**
- **One-shot timers:** Fire once after N time units (time bomb, timed door unlock)
- **Recurring timers:** Fire repeatedly every N time units (clock chime, dripping water, creaking floorboards)

**Example (Wall Clock in Bedroom):**
```lua
timers = {
  {
    name = "hourly_chime",
    interval = 3600,  -- 1 in-game hour in seconds
    recurring = true,
    message = function(self, now)
      local hour = math.floor((now % 86400) / 3600)
      local chime_count = (hour == 0) and 12 or (hour % 12)
      return ("The clock chimed %d time%s."):format(chime_count, chime_count == 1 and "" or "s")
    end
  }
}
```

**Output:** Emitted regardless of player action. Creates sense of world simulation.

### Layer 3: Verb Dispatch

```lua
-- In src/meta/rooms/bedroom-door.lua
mutations = {
    open = {
        requires_tool = "key",       -- Only object knows it needs a key
        requires_skill = nil,
        becomes = "bedroom-door-open",
        message = "The door swings inward.",
        timed_revert = 30            -- Door auto-closes after 30 ticks
    }
}
```

### Layer 3.5: Engine Hooks (Event-Driven Extensibility)

**How It Works:**

1. **Engine registers handlers at startup:**
   ```lua
   hooks.register("on_traverse", "wind_effect", wind_effect_handler)
   ```

**Proposed Hook Types** (12 planned):
- `on_enter_room` — Room arrival effects (ambiance, traps, discoveries)
- `on_leave_room` — Room departure effects (locks, collapses)
- `on_pickup` — Item acquisition (curses, stat changes)
- `on_drop` — Item drop (fragile breaks, spills)
- `on_examine` — Examination discovery (secret compartments, knowledge)
- `on_combine` — Item combination (crafting, reactions)
- `on_use` — Item usage on target
- `on_timer` — Threshold-based effects
- `on_first_visit` — First visit to room
- `on_death` — Player health reaches zero
- `on_npc_react` — NPC observes player action

**Architecture:**
- **Registry:** `src/engine/hooks/init.lua` — Central registry + dispatch logic
- **Handlers:** Separate modules in `src/engine/hooks/` (e.g., `on_traverse.lua`, future: `on_pickup.lua`)
- **Integration Points:** Single call to `hooks.dispatch()` at each engine event location

**Why This Matters:**
Hooks enable puzzle designers to create complex behaviors without touching engine code. All future game mechanics that fire on events should be hooks, not hardcoded verb extensions. This keeps the engine simple, extensible, and content-driven.

### Layer 7: World State & Time

**Persistence (Cloud):**
- Mutated state persists to cloud storage
- Enables cross-device play
- Supports analytics on universe evolution

## Design Principles

8. **Cloud Persistence** — Universe state lives in cloud; players resume cross-device.
9. **Player-Per-Universe** — Each player has their own world; opt-in multi-player.
10. **LLM at Build Time** — Content generated once at build time; procedurally varied per player; no per-interaction tokens.

## Cross-References

- **Terminal UI:** `docs/design/terminal-ui.md` (planned)
- **Timed Events:** `docs/design/timed-events.md` (planned)

## Future Expansion Points

- **Procedural Variation:** Seeded universe templates for replay differentiation
- **Multiverse Merging:** Double-opt-in player universe merges (post-MVP)
- **NPC AI:** Static → Reactive → Proactive (Phase 2+)
- **Combat System:** Turn-based verb system (Phase 2+)
- **Magic System:** High-level verbs triggering LLM effects (Phase 3+)
- **More Verbs:** Start with 31; extensible for custom puzzles
- **ONNX Runtime:** Real vector embeddings in browser (Phase 2)
- **App Store:** Capacitor wrapping for iOS/Android (Phase 3+)

---

# docs/architecture/bug-reporting.md

## Architecture

### Issue Metadata

- **Browser/platform info** — Web platform only (e.g., Chrome 120, Safari on iOS)
  - CLI builds omit this field
- **Player session ID** — Tracking identifier for correlating multiple issues from the same session

## Target Repository

### Repository Details
- **URL:** `https://github.com/WayneWalterBerry/MMO-Issues`
- **Type:** Public repository dedicated to bug reports
- **Access:** No authentication required — anyone with a GitHub account can file an issue
- **Important:** This is NOT the private MMO code repository

### Why a Separate Public Repo
- Decouples issue tracking from game code
- Allows transparent bug reporting without revealing implementation details
- Players can comment and track resolution without access to source code
- Prevents accidental information disclosure from the private repo

### Sharing the URL
The game URL itself is intentionally kept private/hidden. Access to the bug reporting feature is granted by:
- Sharing the game link directly with players
- Game players discover the `report bug` command through gameplay
- Only players with the game URL can file issues

## Future Enhancements

### Screenshot Capture
- Canvas-based screenshot of current game state
- Append to issue body or attach as separate image file
- Would require additional permissions in web environment

### Automatic Issue Labels
- Auto-apply labels based on metadata:
  - `level-{level_number}` for level filtering
  - `room-{room_name}` for location tracking
  - `platform-web` or `platform-cli` for environment
- Facilitates issue organization and triage

### Duplicate Detection
- Client-side check for similar open issues in the repo
- Warning dialog if a duplicate issue is likely
- Reduces clutter in issue tracker
- May require GitHub API read access

### User Identification
- Optional: Allow players to provide email or username
- Enables follow-up communication from maintainers
- Would require form extension or secondary dialog

### Screenshot Attachments
- Auto-capture game canvas state when `report bug` is issued
- Store as temporary blob and attach to issue submission
- Provides visual context without relying solely on transcript
