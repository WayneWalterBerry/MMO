# Deep Nesting Architecture & Syntax Reference

**Gold standard:** `src/meta/worlds/manor/rooms/start-room.lua`

---

## Table of Contents

1. [Philosophy](#1-philosophy)
2. [Room Instance Nesting Keys](#2-room-instance-nesting-keys)
3. [Object Template Rules](#3-object-template-rules)
4. [Syntax Examples](#4-syntax-examples)
5. [Anti-Patterns](#5-anti-patterns)
6. [Engine Integration](#6-engine-integration)
7. [Copy-Paste Templates](#7-copy-paste-templates)

---

## 1. Philosophy

### Why Deep Nesting?

**The nesting IS the room's physical description.** A room `.lua` file is not a flat list of objects with location strings — it is a spatial tree where indentation mirrors physical containment. When you read the Lua, you see the room.

```
Nightstand
  ├── on_top: candle holder
  │     └── contents: candle
  ├── on_top: poison bottle
  └── nested: drawer
        └── contents: matchbox
              └── contents: match-1, match-2, ...
```

This tree IS the nightstand corner of the bedroom. No separate map file. No spatial database. No cross-referencing. The code is the territory.

### The Spatial Model

Objects exist in **physical space**, not abstract databases. Every relationship has a physical analogy:

- A candle **sits on** a nightstand → `on_top`
- Matches are **inside** a matchbox → `contents`
- A drawer **occupies a slot** in a nightstand → `nested`
- A key is **hidden under** a rug → `underneath`

These are not arbitrary metadata tags. They encode **how a player would describe the room in plain English**. The data structure mirrors the physical reality.

### The Visibility Principle

> "If you can't see it in the `.lua`, it doesn't exist in the room."

Every object the room starts with is declared in the `instances` tree. When the engine loads a room, it walks the nesting tree, and that tree is the room's complete initial state. Objects created during play (creature drops, detached parts) come from the objects that declare them.

### Self-Documenting Rooms

A new team member (human or AI) should be able to:

1. Open a room `.lua` file
2. Read the indented structure
3. Understand the physical layout of the room
4. Know where every object is and how it relates to other objects

If the room file requires a separate document to explain where things are, **the room file is wrong**.

---

## 2. Room Instance Nesting Keys

Four relationship keys encode the spatial topology of a room. Each key appears on a **parent** object and contains an array of **child** instances.

### Quick Reference

| Key | Meaning | Example | Default Visibility |
|-----|---------|---------|-------------------|
| `on_top` | Sitting on a surface | candle on nightstand | Visible immediately |
| `contents` | Inside a container | matchbox in drawer | Hidden while the container is closed |
| `nested` | Physical slot/component | drawer in nightstand | Visible as part of parent |
| `underneath` | Below something | brass key under rug | Hidden while the `underneath` surface is inaccessible |

---

### 2.1 `on_top` — Surface Placement

**When to use:** An object is resting on the horizontal surface of another object. Both objects are immediately visible to the player.

**Physical analogy:** You walk into a room and see a candle holder sitting on a nightstand. No interaction needed — it's right there.

```lua
{ id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
    on_top = {
        { id = "candle-holder", type = "Candle Holder", type_id = "0aeaff45-..." },
        { id = "poison-bottle", type = "Poison Bottle", type_id = "a1043287-..." },
    },
},
```

**How the engine interprets it:**
- At load time, child objects are registered and their location is set to the parent
- Parent's `surfaces.top.contents` is populated with child IDs
- Children are listed when the parent is examined (via the parent's `on_look`)

**Player actions:**
- `LOOK nightstand` → sees items on the surface
- `TAKE candle holder` → removes from parent's surface
- `PUT X ON nightstand` → adds to parent's `surfaces.top` (if capacity allows)

**When parent is moved:** Items stay in the parent's surface, so they travel with it.

**Capacity enforcement:** The parent's `surfaces.top.capacity` and `max_item_size` constrain what can be placed. The engine rejects `PUT` if the surface is full or the item is too large.

---

### 2.2 `contents` — Container Contents

**When to use:** An object is inside another object. Contents are hidden while the container is closed.

**Physical analogy:** You open a drawer and find a matchbox inside. You open the matchbox and find matches.

```lua
{ id = "drawer", type = "Drawer", type_id = "83dda7fe-...",
    contents = {
        { id = "matchbox", type = "Matchbox", type_id = "41eb8a2f-...",
            contents = {
                { id = "match-1", type = "Match", type_id = "009b0347-..." },
                { id = "match-2", type = "Match", type_id = "009b0347-..." },
            },
        },
    },
},
```

**How the engine interprets it:**
- At load time, child objects are registered with location set to the parent
- Child IDs go into the parent's `inside` surface if it has one, otherwise its `contents` array
- Children are not visible while the parent is closed (`accessible = false`)
- Containers track open/closed state via FSM — `accessible` flips on state transition

**Player actions:**
- `OPEN drawer` → transitions drawer state, sets `accessible = true`
- `LOOK IN drawer` → lists contents (only if open)
- `TAKE matchbox FROM drawer` → removes from parent contents
- `PUT X IN drawer` → adds to parent contents (if capacity allows and accessible)
- `SEARCH drawer` → engine traverses contents

**When parent is moved:** Contents travel with the container (the matchbox goes wherever the drawer goes).

**Nesting depth:** Contents nest: drawer → matchbox → matches is three levels.

**Key constraint:** `PUT X IN Y` works only when Y is a container or has an `inside` surface.

---

### 2.3 `nested` — Physical Slot / Component

**When to use:** An object occupies a designed physical slot in its parent. It is NOT "inside" the parent — it is a **component** of the parent. Think: drawer in a nightstand, phone in a cradle, sword in a scabbard.

**Physical analogy:** A nightstand has a rectangular slot where a drawer lives. The drawer is part of the nightstand, visible as a feature of the nightstand, but is its own independent object.

```lua
{ id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
    nested = {
        { id = "drawer", type = "Drawer", type_id = "83dda7fe-...",
            contents = {
                { id = "matchbox", type = "Matchbox", type_id = "41eb8a2f-..." },
            },
        },
    },
},
```

**How the engine interprets it:**
- At load time, the nested child is registered as a first-class object
- It is placed in the parent's `inside` surface if the parent has one, otherwise in the parent's `contents`
- The parent's `parts` table defines the slot and detach/reattach mechanics

**Player actions:**
- `LOOK nightstand` → description mentions the drawer
- `OPEN drawer` → opens the drawer
- `PULL drawer` / `REMOVE drawer` → **detaches** the part (becomes an independent portable object)
- `PUT drawer IN nightstand` → **reattaches** the part to the parent's slot

**Detach/reattach mechanics (composite parts):**
1. Part starts attached → parent FSM state reflects "with_drawer"
2. Player detaches → parent transitions to "without_drawer" state, and the part's `factory` produces a room-level object
3. A part with `carries_contents` takes the contents of the slot with it
4. Player reattaches → parent transitions back

**When parent is moved:** Nested components travel with it (they are physically part of it). A detached part is independent.

**Key distinction from `contents`:** A drawer is NOT "inside" the nightstand. It occupies a **slot**. You don't "put the drawer in the nightstand" — you "slide the drawer into its slot."

---

### 2.4 `underneath` — Below

**When to use:** An object is beneath another object. When the parent's `underneath` surface declares `accessible = false`, the object is concealed until the parent is moved.

**Physical analogy:** A brass key hidden under a rug, out of sight until the rug is pulled aside.

```lua
{ id = "rug", type = "Rug", type_id = "7275e1d9-...",
    underneath = {
        { id = "brass-key", type = "Brass Key", type_id = "4586b2cd-..." },
    },
},
```

**How the engine interprets it:**
- At load time, children are registered and listed in the parent's `surfaces.underneath.contents`
- An inaccessible `underneath` surface keeps them out of reach and out of descriptions
- When a parent that declares `covering` is moved, the surface becomes accessible and the items drop to the room floor

**Player actions:**
- `MOVE rug` → prints the parent's `move_message`, reveals children
- Once revealed, children become normal room-level objects
- `SEARCH` → does not open the `underneath` of an object that covers something

**Relationship to `covering`:** The parent's `covering` array lists IDs of other objects it conceals (such as a trap door). When the engine processes `MOVE rug`, it reveals each of them too.

---

### Summary: Choosing the Right Key

Ask these questions in order:

```
Is this object ON TOP of the parent (resting on a surface)?
  → on_top

Is this object INSIDE the parent (in a cavity/container)?
  → contents

Is this object a COMPONENT of the parent (occupies a designed slot)?
  → nested

Is this object BENEATH the parent?
  → underneath

Is this object just in the room (not related to any other object)?
  → Top-level instance (no nesting key)
```

---

## 3. Object Template Rules

The room file describes **where** objects are. The object template describes **what** objects are. The relationship between nesting keys and template capabilities must be consistent.

### 3.1 Containers

**Examples:** drawer, barrel, crate, wardrobe, sack, chest, matchbox

**Template characteristics:**
```lua
return {
    container = true,          -- CAN hold items
    capacity = 4,              -- how many items fit
    weight_capacity = 10,      -- weight limit (optional)
    max_item_size = 2,         -- size limit per item
    openable = true,           -- has open/close states (optional)
    accessible = false,        -- starts closed → items hidden
    contents = {},             -- runtime: populated by engine
}
```

**Room file nesting:** Use `contents` key to place items inside.

**Rules:**
- MAY have `contents` in the room file (items placed inside at room creation)
- MAY have `surfaces.inside` in the template (engine-side container surface)
- Player can `PUT X IN Y` — engine checks `container = true` and capacity
- Player can `TAKE X FROM Y` — engine checks accessibility
- Must have capacity limits (`capacity`, `max_item_size`, optionally `weight_capacity`)
- If openable, contents are hidden until opened (`accessible` flips via FSM)

**Wardrobe example (large container):**
```lua
-- Template: wardrobe.lua
surfaces = {
    inside = { capacity = 8, max_item_size = 4, accessible = false, contents = {} },
},
```
```lua
-- Room file: wardrobe with contents
{ id = "wardrobe", type = "Wardrobe", type_id = "9c4701d1-...",
    contents = {
        { id = "wool-cloak", type = "Wool Cloak", type_id = "ecdccb0f-..." },
        { id = "sack", type = "Sack", type_id = "4720ace5-...",
            contents = {
                { id = "needle", type = "Needle", type_id = "07b9daaf-..." },
                { id = "thread", type = "Thread", type_id = "8a7edb7e-..." },
            },
        },
    },
},
```

---

### 3.2 Furniture (Solid — No Internal Storage)

**Examples:** bed, side-table, altar

**Template characteristics:**
```lua
return {
    template = "furniture",
    portable = false,
    container = false,         -- NOT a container — solid construction
    surfaces = {
        top = { capacity = 3, max_item_size = 2, contents = {} },
        -- NO surfaces.inside — this is SOLID furniture
    },
}
```

**Room file nesting:** Use `on_top` key to place items on the surface. Do NOT use `contents`.

**Rules:**
- Have `surfaces.top` ONLY (if they have a flat surface)
- Do **NOT** have `surfaces.inside` — they are SOLID
- Player can `PUT X ON Y` → adds to `surfaces.top`
- Player can **NOT** `PUT X IN Y` → there is no inside surface, so the engine rejects it

**Bed example (furniture with top surface and underneath):**
```lua
-- Template: bed.lua
surfaces = {
    top = { capacity = 8, max_item_size = 5, contents = {} },
    underneath = { capacity = 4, max_item_size = 3, contents = {} },
},
```
```lua
-- Room file: bed with items on top and underneath
{ id = "bed", type = "Four-Poster Bed", type_id = "b8e37cb6-...",
    on_top = {
        { id = "pillow", type = "Pillow", type_id = "f973058d-..." },
        { id = "bed-sheets", type = "Bed Sheets", type_id = "6bb22862-..." },
        { id = "blanket", type = "Blanket", type_id = "7eb14362-..." },
    },
    underneath = {
        { id = "knife", type = "Knife", type_id = "b0c650c6-..." },
    },
},
```

**Nightstand example (solid furniture — no inside surface):**
```lua
-- Template: nightstand.lua
surfaces = {
    top = { capacity = 3, max_item_size = 2, contents = {} },
    -- NO surfaces.inside — the nightstand itself is solid wood
},
```

---

### 3.3 Composite Objects (Furniture with Detachable Parts)

**Examples:** nightstand with drawer, desk with drawer, cabinet with doors

**The pattern:** A piece of furniture (the parent) has no internal storage itself. Storage comes from a **nested child object** — a first-class container with its own GUID in the object templates, connected to the parent via the `nested` key in the room file.

**Template characteristics (parent — nightstand):**
```lua
return {
    template = "furniture",
    container = false,             -- nightstand itself is NOT a container
    surfaces = {
        top = { capacity = 3, max_item_size = 2, contents = {} },
        -- NO surfaces.inside
    },
    parts = {
        drawer = {
            id = "nightstand-drawer",
            detachable = true,         -- can be pulled out
            reversible = true,         -- can be put back
            carries_contents = true,   -- contents travel with drawer
            requires_state_match = "open_with_drawer",  -- must be open first
            factory = function(parent) return { ... } end,  -- builds the detached object
        },
    },
}
```

**Template characteristics (child — drawer):**
```lua
return {
    template = "furniture",
    container = true,              -- drawer IS a container
    openable = true,
    accessible = false,            -- starts closed
    capacity = 2,
    max_item_size = 1,
    reattach_to = "nightstand",    -- knows where it came from
}
```

**Room file nesting:**
```lua
{ id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
    on_top = {
        { id = "candle-holder", type = "Candle Holder", type_id = "0aeaff45-..." },
    },
    nested = {
        { id = "drawer", type = "Drawer", type_id = "83dda7fe-...",
            contents = {
                { id = "matchbox", type = "Matchbox", type_id = "41eb8a2f-..." },
            },
        },
    },
},
```

**Key rules for composite objects:**

1. **Parent has NO inside surface.** The nightstand is solid wood. Storage comes from the drawer.
2. **Child is a first-class object** with its own GUID among the world's objects. It is not just a surface — it is a real object with FSM states, sensory text, and its own template.
3. **Child nests via `nested` key** in the room file. This indicates a physical slot.
4. **Child can be detached** when the parent declares it as a detachable part: the part's `factory` builds the independent, portable object.
5. **When detached:** parent FSM transitions to a `without_drawer` state; the new object appears as a room-level object.
6. **When reattached:** parent FSM transitions back; the part returns to its slot.
7. **Contents travel with the part** when it declares `carries_contents`.

**Detach flow:**
```
OPEN nightstand     → nightstand FSM: closed_with_drawer → open_with_drawer
PULL drawer         → nightstand FSM: open_with_drawer → open_without_drawer
                    → drawer becomes independent room object
```

**Reattach flow:**
```
PUT drawer IN nightstand  → nightstand FSM: *_without_drawer → *_with_drawer
                          → drawer returns to its slot
```

---

### 3.4 Covering Objects (Objects That Hide Things Beneath Them)

**Examples:** rug, tarp, blanket on floor, false panel

**Template characteristics:**
```lua
return {
    movable = true,
    moved = false,
    covering = {"bedroom-cellar-trapdoor-down"},  -- IDs of objects this hides
    surfaces = {
        underneath = { capacity = 3, max_item_size = 2, contents = {}, accessible = false },
    },
    move_message = "You grab the edge and pull it aside...",
    moved_room_presence = "The rug lies bunched against the wall...",
}
```

**Room file nesting:**
```lua
{ id = "rug", type = "Rug", type_id = "7275e1d9-...",
    underneath = {
        { id = "brass-key", type = "Brass Key", type_id = "4586b2cd-..." },
    },
},
```

Objects listed in `covering` do not have to be nested under the cover: the list refers to them by instance ID. The covered object declares a `hidden` state.

**Reveal mechanics:**
1. `MOVE rug` → engine checks `rug.movable` and prints `move_message`
2. Engine makes `rug.surfaces.underneath` accessible and drops its contents to the floor
3. Engine reads `rug.covering` and transitions each covered object out of `hidden`
4. Rug switches to its moved descriptions (`moved = true`)

---

## 4. Syntax Examples

### 4.1 Simple Room — Furniture with Items on Surfaces

A room with a table, some items on it, and a couple of standalone objects.

```lua
return {
    guid = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
    template = "room",

    id = "study",
    name = "The Study",
    description = "A small, dusty study with stone walls lined in empty bookshelves.",
    short_description = "A dusty study.",

    instances = {
        -- Table with items on top
        { id = "writing-desk", type = "Writing Desk", type_id = "{guid}",
            on_top = {
                { id = "ink-pot", type = "Ink Pot", type_id = "{guid}" },
                { id = "quill", type = "Quill", type_id = "{guid}" },
                { id = "journal", type = "Journal", type_id = "{guid}" },
            },
        },

        -- Standalone objects on the floor
        { id = "chair", type = "Wooden Chair", type_id = "{guid}" },
        { id = "fireplace", type = "Fireplace", type_id = "{guid}" },
    },

    exits = { ... },
}
```

**What the player sees:** The writing desk with ink pot, quill, and journal on it. A chair. A fireplace.

---

### 4.2 Room with Nested Containers

A room with a chest containing items and a wardrobe with nested containers.

```lua
instances = {
    -- Chest: a container with items inside
    { id = "chest", type = "Iron Chest", type_id = "{guid}",
        contents = {
            { id = "gold-ring", type = "Gold Ring", type_id = "{guid}" },
            { id = "pouch", type = "Leather Pouch", type_id = "{guid}",
                contents = {
                    { id = "coin-1", type = "Silver Coin", type_id = "{guid}" },
                    { id = "coin-2", type = "Silver Coin", type_id = "{guid}" },
                },
            },
        },
    },

    -- Wardrobe: large container
    { id = "wardrobe", type = "Wardrobe", type_id = "{guid}",
        contents = {
            { id = "cloak", type = "Wool Cloak", type_id = "{guid}" },
            { id = "boots", type = "Leather Boots", type_id = "{guid}" },
        },
    },
},
```

**Nesting depth:** The chest → pouch → coins is three levels deep. The engine recurses through all levels.

---

### 4.3 Room with Composite Objects (Nightstand + Drawer)

The gold standard pattern from `start-room.lua`:

```lua
instances = {
    { id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
        -- Items on the nightstand surface
        on_top = {
            { id = "candle-holder", type = "Candle Holder", type_id = "0aeaff45-...",
                -- Candle inside the holder (holder is a container)
                contents = {
                    { id = "candle", type = "Candle", type_id = "992df7f3-..." },
                },
            },
            { id = "poison-bottle", type = "Poison Bottle", type_id = "a1043287-..." },
        },
        -- Drawer is a physical component, not "inside" the nightstand
        nested = {
            { id = "drawer", type = "Drawer", type_id = "83dda7fe-...",
                -- Items inside the drawer (drawer is a container)
                contents = {
                    { id = "matchbox", type = "Matchbox", type_id = "41eb8a2f-...",
                        -- Matches inside the matchbox (matchbox is a container)
                        contents = {
                            { id = "match-1", type = "Match", type_id = "009b0347-..." },
                            { id = "match-2", type = "Match", type_id = "009b0347-..." },
                            { id = "match-3", type = "Match", type_id = "009b0347-..." },
                        },
                    },
                },
            },
        },
    },
},
```

**Four nesting levels visible in the indentation:**
1. Nightstand (room-level)
2. → Drawer (nested component) / Candle holder (on top)
3. → → Matchbox (inside drawer) / Candle (inside holder)
4. → → → Matches (inside matchbox)

This is the power of deep nesting: the structure IS the physical layout.

---

### 4.4 Room with a Covering Object (Rug + Trap Door)

```lua
instances = {
    { id = "rug", type = "Rug", type_id = "7275e1d9-...",
        underneath = {
            { id = "brass-key", type = "Brass Key", type_id = "4586b2cd-..." },
        },
    },
    -- The trap door is a portal at room level; rug.lua lists it in `covering`
    { id = "bedroom-cellar-trapdoor-down", type_id = "{1b6fc3b4-...}" },
},
```

**Player interaction sequence:**
1. `PUSH bed` → the bed rests on the rug, so it must move first
2. `MOVE rug` → the rug's move message prints → brass key and trap door revealed
3. `OPEN trap door` → access to cellar below

---

### 4.5 The Complete Gold Standard — start-room.lua

The bedroom from `src/meta/worlds/manor/rooms/start-room.lua` demonstrates every relationship:

```lua
instances = {
    -- === Bed (furniture with surfaces) ===
    { id = "bed", type = "Four-Poster Bed", type_id = "b8e37cb6-...",
        on_top = {                                      -- ← SURFACE
            { id = "pillow", type = "Pillow", type_id = "f973058d-...",
                contents = {                            -- ← CONTAINER (pillow has an inside)
                    { id = "pin", type = "Pin", type_id = "f5cd5850-..." },
                },
            },
            { id = "bed-sheets", type = "Bed Sheets", type_id = "6bb22862-..." },
            { id = "blanket", type = "Blanket", type_id = "7eb14362-..." },
        },
        underneath = {                                  -- ← UNDERNEATH
            { id = "knife", type = "Knife", type_id = "b0c650c6-..." },
        },
    },

    -- === Nightstand (composite: furniture + nested drawer) ===
    { id = "nightstand", type = "Nightstand", type_id = "d40b15e6-...",
        on_top = { ... },                               -- ← SURFACE
        nested = {                                      -- ← COMPONENT SLOT
            { id = "drawer", type = "Drawer", type_id = "83dda7fe-...",
                contents = { ... },                     -- ← CONTAINER
            },
        },
    },

    -- === Wardrobe (container furniture) ===
    { id = "wardrobe", type = "Wardrobe", type_id = "9c4701d1-...",
        contents = { ... },                             -- ← CONTAINER
    },

    -- === Rug (covering object) ===
    { id = "rug", type = "Rug", type_id = "7275e1d9-...",
        underneath = { ... },                           -- ← UNDERNEATH
    },

    -- === Standalone room objects (no nesting) ===
    { id = "window", type = "Window", type_id = "4ecd1058-..." },
    { id = "curtains", type = "Curtains", type_id = "cc981807-..." },
    { id = "chamber-pot", type = "Chamber Pot", type_id = "9a9ff109-..." },
    { id = "bedroom-hallway-door-north", type_id = "{25852832-...}" },
},
```

---

### 4.6 Wrong Patterns — With Explanations

#### Wrong: Flat location strings

```lua
-- WRONG — flat list with location strings
instances = {
    { id = "nightstand", type_id = "{guid}", location = "room" },
    { id = "candle",     type_id = "{guid}", location = "nightstand.top" },
    { id = "drawer",     type_id = "{guid}", location = "nightstand" },
    { id = "matchbox",   type_id = "{guid}", location = "drawer" },
    { id = "match-1",    type_id = "{guid}", location = "matchbox" },
}
```

**Why wrong:** Flat list with string locations destroys readability. You cannot see the spatial tree. You must mentally reconstruct nesting from location strings. Error-prone: a typo in `location = "nighstand"` breaks containment.

#### Wrong: `contents` on solid furniture

```lua
-- WRONG — nightstand is solid furniture, NOT a container
{ id = "nightstand", type = "Nightstand", type_id = "{guid}",
    contents = {
        { id = "matchbox", type = "Matchbox", type_id = "{guid}" },
    },
},
```

**Why wrong:** The nightstand has no inside. You cannot put things "in" it. The matchbox should be in the **drawer** (a container), which is **nested** in the nightstand (a composite slot). Use `nested` for the drawer, then `contents` on the drawer.

#### Wrong: `surfaces.inside` on solid furniture template

```lua
-- WRONG — nightstand template should NOT have inside surface
return {
    id = "nightstand",
    surfaces = {
        top = { capacity = 3, contents = {} },
        inside = { capacity = 2, contents = {} },  -- ← WRONG: nightstand is solid
    },
}
```

**Why wrong:** If the nightstand has `surfaces.inside`, the engine would accept `PUT X IN nightstand`. But a nightstand is solid wood — you can't put things inside it. The storage comes from the drawer (a nested composite part). Remove `surfaces.inside` from the template.

#### Wrong: Nested component with `surface` mapping

```lua
-- WRONG — the drawer should NOT be mapped to a parent surface
{ id = "nightstand", type = "Nightstand", type_id = "{guid}",
    nested = {
        { id = "drawer", type = "Drawer", type_id = "{guid}",
            surface = "inside",  -- ← WRONG: drawer is NOT a surface
        },
    },
},
```

**Why wrong:** Nested components occupy **slots**, not surfaces. The drawer is a first-class container object, not a proxy for the nightstand's interior. Remove `surface` — the `nested` key already expresses the relationship.

#### Wrong: Top-level items that should be nested

```lua
-- WRONG — candle should be on/in the candle holder, not free-floating
instances = {
    { id = "nightstand", type = "Nightstand", type_id = "{guid}" },
    { id = "candle-holder", type = "Candle Holder", type_id = "{guid}" },
    { id = "candle", type = "Candle", type_id = "{guid}" },
}
```

**Why wrong:** The candle is inside the candle holder, which is on the nightstand. Flattening destroys the spatial relationships. The room description would incorrectly show them as three unrelated objects on the floor.

---

## 5. Anti-Patterns

What not to do:

| # | Anti-Pattern | Why It's Wrong | Correct Pattern |
|---|---|---|---|
| 1 | `location = "room"` flat strings | Destroys spatial tree readability | Deep nesting with relationship keys |
| 2 | `location = "nightstand.inside"` dot notation | Cross-references instead of inline nesting | Inline `contents` / `on_top` / `nested` / `underneath` |
| 3 | `surfaces.inside` on solid furniture | Nightstand/bed/altar are solid — not containers | Use `surfaces.top` only; storage via `nested` components |
| 4 | `surface = "inside"` on nested parts | Nested parts are slot-based, not surface-mapped | `nested` key is sufficient; child is a first-class object |
| 5 | `contents` on solid furniture | The player cannot put things back into it | Nest a container and give *it* the `contents` |
| 6 | Flat instance lists | Cannot see spatial relationships; location strings are fragile | Deep nesting; structure IS the layout |
| 7 | Listing one child under two nesting keys | A child has ONE relationship to its parent | Each child exists under exactly one key |
| 8 | Omitting `type_id` on instances | Engine cannot resolve the base class | Every instance MUST have `type_id` (GUID of the base object) |

---

## 6. Engine Integration

### 6.1 Room Load Pipeline

When the engine loads a room `.lua` file, it processes the `instances` tree:

```
1. Parse room file                → get instances array
2. Flatten the instance tree      → depth-first walk; each instance gets a location
                                    ("room", "parent.surface", or "parent")
3. For each instance:
   a. Resolve base class          → look up type_id GUID (template already merged)
   b. Apply instance overrides    → sparse overrides win over base class defaults
   c. Register in object registry → indexed by instance id
4. Build containment:
   - on_top children     → parent.surfaces.top.contents
   - underneath children → parent.surfaces.underneath.contents
   - contents / nested   → parent.surfaces.inside.contents if the parent has an
                           inside surface, otherwise parent.contents
   - top-level instances → room.contents
5. Ready for gameplay
```

The flattening step lives in `loader.flatten_instances()` (`src/engine/loader/init.lua`); containment is built in `src/main.lua`.

### 6.2 How "PUT X IN/ON Y" Resolves

When a player issues a placement command, the engine resolves it against the target's capabilities:

```
"PUT candle ON nightstand"
  1. Find target: nightstand
  2. Check: does nightstand have surfaces.top?
     → YES → containment check (size, capacity, weight, categories)
     → Add candle to surfaces.top.contents

"PUT matchbox IN drawer"
  1. Find target: drawer
  2. Check: is drawer a container (container == true)?
     → YES → containment check (accessible, size, capacity)
     → Add matchbox to drawer.contents
     → Set matchbox.location = "drawer"

"PUT matchbox IN nightstand"
  1. Find target: nightstand
  2. Check: it has surfaces, but no inside surface
     → REJECT: "You can't put anything inside a small nightstand."
```

### 6.3 How Search Traverses the Nesting Tree

The `SEARCH` command walks the containment tree, respecting visibility and accessibility:

```
SEARCH room
  → For each object in room.contents:
      Is it hidden? → SKIP
      Has surfaces? → check each surface's contents
      Has other contents (e.g., a nested drawer)? → visit them
      Is it a closed, unlocked container? → peek inside

SEARCH drawer
  → For each object in drawer.contents:
      List the object
      If it's a container that can be opened → peek inside
```

**Key rules:**
- `hidden` objects are invisible to search
- Locked containers report that they are locked
- An inaccessible surface on a non-container that declares `covering` (the rug's `underneath`) stays blocked until the object is moved
- Peeking does not change a container's open/closed state

### 6.4 How "MOVE rug" Reveals Underneath Items

```
"MOVE rug"
  1. Find target: rug
  2. Check: rug is movable, and nothing is resting_on it
  3. Execute: set rug.moved = true, print rug.move_message
  4. Check: rug.surfaces.underneath
     → Mark it accessible
     → Drop each item to the room floor
  5. Check: rug.covering → {"bedroom-cellar-trapdoor-down"}
     → For each covered object:
         Transition it out of its "hidden" state
         Print its discovery_message
  6. Update rug: description and room_presence change to moved variants
```

---

## 7. Copy-Paste Templates

### Room File Skeleton

```lua
return {
    guid = "GENERATE-A-UUID-V4-HERE",
    template = "room",

    id = "room-id",
    name = "Room Name",
    level = { number = 1, name = "Level Name" },
    keywords = {"room", "chamber"},
    description = "Full room description.",
    short_description = "Short room description.",

    instances = {
        -- Furniture with items on top
        { id = "table", type = "Wooden Table", type_id = "{guid}",
            on_top = {
                { id = "item-1", type = "Item", type_id = "{guid}" },
            },
        },

        -- Container with items inside
        { id = "chest", type = "Chest", type_id = "{guid}",
            contents = {
                { id = "item-2", type = "Item", type_id = "{guid}" },
            },
        },

        -- Composite object (furniture + nested component)
        { id = "desk", type = "Desk", type_id = "{guid}",
            on_top = {
                { id = "item-3", type = "Item", type_id = "{guid}" },
            },
            nested = {
                { id = "desk-drawer", type = "Drawer", type_id = "{guid}",
                    contents = {
                        { id = "item-4", type = "Item", type_id = "{guid}" },
                    },
                },
            },
        },

        -- Covering object with hidden items
        { id = "carpet", type = "Carpet", type_id = "{guid}",
            underneath = {
                { id = "hidden-item", type = "Item", type_id = "{guid}" },
            },
        },

        -- Standalone objects
        { id = "torch-sconce", type = "Torch Sconce", type_id = "{guid}" },

        -- Portal (door, window, stairway) referenced by an exit
        { id = "room-otherroom-door", type_id = "{guid}" },
    },

    exits = {
        north = { portal = "room-otherroom-door" },
    },

    on_enter = function(self)
        return "You step into the room."
    end,

    mutations = {},
}
```

### Instance Entry Skeleton

```lua
-- Minimal instance (standalone room object)
{ id = "object-id", type = "Human Name", type_id = "uuid-v4-guid" },

-- Instance with surface items
{ id = "object-id", type = "Human Name", type_id = "uuid-v4-guid",
    on_top = {
        { id = "child-id", type = "Child Name", type_id = "uuid-v4-guid" },
    },
},

-- Instance with contents
{ id = "container-id", type = "Container Name", type_id = "uuid-v4-guid",
    contents = {
        { id = "item-id", type = "Item Name", type_id = "uuid-v4-guid" },
    },
},

-- Instance with nested component (parent defines part slot in template)
{ id = "parent-id", type = "Parent Name", type_id = "uuid-v4-guid",
    nested = {
        { id = "component-id", type = "Component Name", type_id = "uuid-v4-guid",
            contents = { ... },
        },
    },
},

-- Instance with items underneath
{ id = "cover-id", type = "Cover Name", type_id = "uuid-v4-guid",
    underneath = {
        { id = "hidden-id", type = "Hidden Name", type_id = "uuid-v4-guid" },
    },
},

-- Instance with property overrides
{ id = "object-id", type = "Human Name", type_id = "uuid-v4-guid",
    overrides = { description = "A cracked bottle with a faded label." },
},
```

---

## See Also

- **Core Principles:** [`core-principles.md`](core-principles.md) — Principle 0.5 (Deep Nesting overview)
- **Spatial Relationships:** [`spatial-relationships.md`](spatial-relationships.md) — Engine architecture for spatial visibility
- **Instance Model:** [`instance-model.md`](instance-model.md) — Base class vs instance resolution
- **Design Directives:** [`../../design/design-directives.md`](../../design/design-directives.md) — Room Nesting Architecture section
- **Gold Standard Room:** `src/meta/worlds/manor/rooms/start-room.lua` — The definitive example
