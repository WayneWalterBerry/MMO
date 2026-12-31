# Player Appearance Subsystem

`src/engine/player/appearance.lua` turns player state into a natural-language description. It is an engine renderer, not an object: a pure read → compose → return function that never modifies state.

```lua
--- @param player table     -- player state
--- @param registry table|nil  -- object registry for resolving IDs
--- @return string
appearance.describe(player, registry)
```

Because it takes any player table, it is not tied to "self".

---

## Triggers

- Looking at or examining an object with `is_mirror = true`. A broken mirror no longer reflects.
- The `appearance` verb.

An unconscious player cannot examine themselves.

---

## Layers

Renderers run head to toe, then an overall summary. Each returns a phrase or `nil`; `nil` layers are skipped, so there is never "you see nothing on your feet".

| Layer | Examines |
|---|---|
| Head | Worn head item (or helmet), head/face/forehead/scalp injuries |
| Torso | Worn torso item, torso/chest/ribs/stomach/side injuries |
| Arms | Arm injuries |
| Hands | Held items ("your left hand grips X"), hand/finger/wrist injuries |
| Legs | Leg injuries |
| Feet | Worn feet item |
| Overall | Health-based pallor and blood stains |

The sentences are joined, capitalized and prefixed with "In the mirror, you see:". If no layer has anything to say, the reflection is described as unremarkable.

---

## Worn Items

A worn object's slot comes from `wear_slot` or `wear.slot`. An object may supply its own phrase:

```lua
appearance = {
    worn_description = "a battered iron helmet sits on your head",
}
```

Without it, the renderer builds a phrase from the object's name.

---

## Injury Phrases

Injuries are composed from data rather than canned:

```
injury → location filter → severity adjective → noun → treatment note
```

- **Location** is matched by substring, so "upper left arm" counts as an arm.
- **Severity** picks an adjective: minor (small, slight), moderate (deep, nasty; also the default), severe (grievous, terrible).
- **Noun** comes from the injury type: bleeding → gash, bruise or concussion → bruise, burn → burn, otherwise wound.
- **Treatment** adds ", wrapped in a bandage".

Phrases are de-duplicated and joined into natural English with an Oxford comma.

---

## Overall Condition

| Health | Description |
|---|---|
| ≤ 25% | deathly pale, eyes sunken |
| ≤ 50% | pale and unsteady |
| ≤ 75% | a bit worn but standing |
| above 75% | healthy and alert |

The `bloody` flag adds dried blood stains.

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-APP001 | Appearance is an engine subsystem, not object logic | Reusable; objects only set `is_mirror` |
| D-APP002 | Layered head-to-toe rendering | Matches how a person scans a reflection; layers stay independent |
| D-APP003 | Empty layers are silent | No filler text |
| D-APP004 | Accepts any player state table | The same function can describe anyone |
| D-APP005 | Injury phrases are composed | Varied English from data |
| D-APP006 | Object appearance metadata is optional | Richer text when present, graceful fallback otherwise |

---

## Related

- [player-model.md](player-model.md)
- [injuries.md](injuries.md)
- [health.md](health.md)
