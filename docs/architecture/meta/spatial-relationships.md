# Spatial Relationships Architecture

**Companion doc:** `docs/design/spatial-system.md` (game design spec)

---

## Overview

Objects in the MMO world exist in spatial relationships with each other. A candle sits ON a nightstand. A rug COVERS a trap door. A matchbox sits INSIDE a drawer. These are not just description flavor — they are **engine-level metadata** that determines what a player can see, find, and interact with.

This document defines the **engine architecture** for spatial relationships: how they are expressed in object metadata, how the engine resolves them at runtime, and how the search/traversal system respects them.

---

## 1. Relationship Type Taxonomy

| Relationship | Expressed as | Example | Visibility |
|---|---|---|---|
| On | parent's `surfaces.top` | candle on nightstand | Both perceivable |
| Inside | parent's `surfaces.inside` or `contents` | matchbox in drawer | Depends on container state |
| Underneath | parent's `surfaces.underneath` | brass key under rug | Depends on the surface's `accessible` flag |
| Covering | cover's `covering` list | rug over trap door | Covered object hidden until the cover is moved |
| Resting on | object's `resting_on` field | bed on rug | Both perceivable; the lower object cannot be moved first |

### Key Distinction: ON vs COVERING

Two objects can be in the same physical arrangement (A is above B) but have completely different visibility semantics:

- **ON:** Candle sits on nightstand. Both visible. Player sees candle and nightstand.
- **COVERING:** Rug lies on trap door. Rug visible. Trap door invisible until rug is moved.

The difference is **intent** — declared by the object author, not inferred by the engine. The `covering` field on an object is a first-class declaration that the covered object is hidden.

---

## 2. Metadata Design

### 2.1 The Covering Object (the thing on top)

The covering object declares what it hides via a `covering` array and manages its own moved/unmoved state:

```lua
-- rug.lua (abridged)
return {
    id = "rug",
    name = "a threadbare rug",

    -- Spatial properties
    movable = true,          -- can be moved by the player
    moved = false,           -- tracks whether player has moved it
    covering = {"bedroom-cellar-trapdoor-down"}, -- instance IDs this object hides

    -- State after being moved
    move_message = "You grab the edge of the threadbare rug and pull it aside...",
    moved_room_presence = "The threadbare rug lies bunched against the wall...",
    moved_description = "The threadbare rug has been pulled aside...",
    moved_on_feel = "The rug is bunched against the wall...",

    surfaces = {
        underneath = { capacity = 3, max_item_size = 2, contents = {"brass-key"}, accessible = false },
    },
}
```

**Design rationale:** The relationship lives on the **covering** object, not the room. This follows the engine's core principle: objects declare their own behavior. The rug knows it covers the trap door. The room just lists both objects in its instances tree.

### 2.2 The Hidden Object (the thing underneath)

The hidden object declares its hidden state and its discovery narrative:

```lua
-- bedroom-cellar-trapdoor-down.lua (abridged)
return {
    id = "bedroom-cellar-trapdoor-down",
    name = "a trap door",

    initial_state = "hidden",
    _state = "hidden",

    states = {
        hidden = { hidden = true, traversable = false, ... },
        closed = { traversable = false, room_presence = "A heavy trap door is set into the floor...", ... },
        open   = { traversable = true, ... },
    },

    transitions = {
        { from = "hidden", to = "closed", verb = "reveal", ... },
        { from = "closed", to = "open", verb = "open", ... },
        { from = "open", to = "closed", verb = "close", ... },
    },
}
```

### 2.3 Why Object-Level, Not Room-Level

Relationships are not expressed as a room-level table:

```lua
-- NOT used: room-level relationship table
relationships = {
    { subject = "rug", relation = "covers", object = "trap-door" },
}
```

**Reasons:**
1. It violates Principle 8 (objects declare behavior; engine executes metadata)
2. It creates a second source of truth — the rug already knows it covers things
3. It doesn't compose: if the rug is moved to another room, the relationship data stays behind
4. Room files would grow complex with redundant cross-references

Keeping `covering` on the rug and a `hidden` state on the trap door makes each object self-describing. The room just instantiates both; the engine reads their metadata to resolve spatial visibility.

---

## 3. Visibility Rules

### 3.1 The Visibility Contract

An object is **hidden** when its `hidden` field is true, which an FSM state can set. Systems that enumerate the world skip hidden objects.

### 3.2 Room Description (`look`)

The `look` handler (`src/engine/verbs/sensory/look.lua`) renders only objects that are not hidden:

```lua
if obj and not obj.hidden then
    local text = obj.room_presence
        or ("There is " .. (obj.name or obj.id) .. " here.")
    -- render it
end
```

### 3.3 Sensory Verbs and Keyword Resolution

`smell`, `listen`, and keyword resolution apply the same `not obj.hidden` filter, so `examine trap door` fails while the trap door is hidden.

### 3.4 Search/Traverse

The search traversal (`src/engine/search/traverse.lua`) also skips hidden objects, both when expanding the queue and when matching targets:

```lua
if obj.hidden then
    return {}
end
```

This ensures that `search` doesn't discover the trap door while the rug is in place.

---

## 4. The Reveal Mechanism

### 4.1 Trigger: Moving the Covering Object

`move_spatial_object()` (`src/engine/verbs/helpers/mutation.lua`) handles moving. It refuses if the object is not `movable`, has already been moved, or has another object `resting_on` it. Otherwise it marks the object moved, prints the message, swaps in the `moved_*` descriptions, and runs a two-phase reveal for covering objects:

**Phase 1: Dump underneath surface items.** The `underneath` surface becomes accessible and its items (the brass key) spill onto the floor.

**Phase 2: Reveal covered hidden objects.**

```lua
for _, covered_id in ipairs(obj.covering) do
    -- if the object is hidden:
    --   take its first transition out of the "hidden" state
    --   (or just clear covered.hidden if it has no such transition)
    --   print covered.discovery_message, if any
end
```

### 4.2 Discovery Narration Flow

The reveal produces a layered narrative:

1. **Move message** (from the covering object): "You grab the edge of the threadbare rug and pull it aside, bunching it against the wall."
2. **Underneath items** (if any): "Something clatters to the floor -- a small brass key!"
3. **Discovery message** (from the hidden object, if it declares one)

This ordering creates a natural narrative beat: action → incidental discovery → major discovery.

### 4.3 FSM Transition on Reveal

The reveal prefers FSM transitions over raw flag-clearing:

- **FSM path:** The transition out of `hidden` updates all state-dependent properties (room_presence, description, on_feel, etc.) in one operation. The trap door uses this path.
- **Flag path:** `covered.hidden = false`, for simple objects without a state machine.

---

## 5. Search Engine Interaction

### 5.1 What Search Does Not Find

- `search room` does not mention the trap door while it is hidden
- `search rug` does not reveal the trap door (the `covering` list is metadata, not searchable content)
- The rug's `underneath` surface stays blocked while it is inaccessible, because the rug declares `covering`

### 5.2 What Search Does Find

- The covering object itself
- Items on accessible surfaces
- All non-hidden objects in the room

---

## 6. The Bedroom Example

```lua
-- start-room.lua instances (abridged)
{ id = "bed", type_id = "..." },
{ id = "rug", type_id = "...",
    underneath = {
        { id = "brass-key", type_id = "..." },
    },
},
{ id = "bedroom-cellar-trapdoor-down", type_id = "..." },
```

The bed declares `resting_on = "rug"`, the rug declares `covering = {"bedroom-cellar-trapdoor-down"}`, and the trap door has a `hidden` state. The relationships are expressed entirely in the objects, not the room.

---

## 7. Design Summary

### The Pattern

```
COVERING OBJECT                    HIDDEN OBJECT
┌─────────────────┐                ┌─────────────────┐
│ covering = [id] │───reveals──▶   │ _state = "hidden"│
│ movable = true  │                │ discovery_message│
│ moved = false   │                │ states = {       │
│ surfaces = {    │                │   hidden = {...} │
│   underneath={} │                │   closed = {...} │
│ }               │                │ }                │
└─────────────────┘                └─────────────────┘
```

### Decision Matrix

| Question | Answer |
|---|---|
| Where does the relationship live? | On the covering object (`covering` array) |
| Where does hidden state live? | On the hidden object (`hidden` state) |
| Does the room know about the relationship? | No — room just lists both objects |
| Who decides when to reveal? | The move verb handler in the engine |
| Does search find hidden objects? | No |

### Principles Respected

- **Principle 7** (Spatial Relationships): Relationships are metadata, not engine code
- **Principle 8** (Engine Executes Metadata): Objects declare covering/hidden; engine reads and acts
- **Principle 3** (FSM States): Hidden → revealed is an FSM transition, not a flag toggle
- **Principle 6** (Sensory Space): State determines what the player perceives

