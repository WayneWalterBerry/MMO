# Player Sensory Experience

What the player perceives depends on the light where they are, whether something blocks their sight, and which sense they use.

---

## Light Levels

The engine computes one of three levels: **lit**, **dim** or **dark** (`get_light_level` in `src/engine/ui/presentation.lua`).

| Source | Result |
|---|---|
| An object with `casts_light` in the room (including on surfaces and inside those objects) or carried by the player | lit |
| Daytime (6 AM to 6 PM) and a room object with `allows_daylight` | lit |
| Daytime and a room object with `filters_daylight` | dim |
| Room `light_level` of 2 or more / 1 | lit / dim |
| None of the above | dark |

Dim light is enough to see and interact. The game starts at 2 AM, so the player begins in darkness. A time-of-day description is shown only where the sky is visible.

---

## Vision Blocking

Any worn item with `wear.blocks_vision` (a sack over the head, a blindfold) blinds the player, however bright the room is.

---

## Senses

| Sense | Needs light and sight | Object field |
|---|---|---|
| LOOK / EXAMINE | Yes | `description` (state-specific) |
| FEEL / TOUCH | No | `on_feel` |
| SMELL / SNIFF | No | `on_smell` |
| LISTEN / HEAR | No | `on_listen` |
| TASTE / LICK | No | `on_taste` |

Every object must declare `on_feel`: touch is the primary sense in darkness. Each FSM state can override the sensory fields, so a lit candle and an unlit one feel and smell different.

TASTE always works but can be dangerous.

---

## Design Rationale

1. **Darkness forces other senses**, which creates puzzles beyond "find the light source".
2. **Blindness as a wearable** lets puzzles require removing something in order to see.
3. **Three light levels** let daylight through a filtered opening differ from full light while staying simple.
4. **State determines perception**: each object state declares what each sense reports.

## Related

- [player-model.md](player-model.md)
- [verb-system.md](../../design/verb-system.md)
