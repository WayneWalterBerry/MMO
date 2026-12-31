# Injury Targeting and Treatment Binding

Treatments apply to **specific** injury instances, not to health in general. This document covers how "apply X to Y" picks an injury, how a treatment binds to it, and how damage from several wounds adds up.

**Invariant:** a treatment is attached to at most one injury, and an injury holds at most one treatment.

---

## Targeting Resolution

```
"apply bandage to left arm"
  item   = "bandage"      (must be in the player's possession)
  target = "left arm"     (injury description fragment)
```

`resolve_target(player, target_str, cures_list)` considers only injuries whose type is in the treatment's `cures` list and which are not already treated. With one candidate and no target, it is chosen automatically. With several, the player is asked:

```
Which injury? You have:
  1. bleeding (left arm)
  2. bleeding (right leg)
```

Matchers are tried in this order, first hit wins:

| Priority | Match | Example |
|---|---|---|
| 1 | Instance ID (exact) | `bleeding-1` |
| 2 | State display name (substring) | `bleeding` |
| 3 | Body location (substring) | `left arm` |
| 4 | Injury type (exact) | `bleeding` |
| 5 | Ordinal among candidates | `first`, `2` |

---

## Dual Binding

Applying a treatment links both sides:

```lua
-- treatment object
{ id = "bandage", _state = "applied", applied_to = "bleeding-1" }

-- injury instance
{
    id = "bleeding-1",
    _state = "treated",
    damage_per_tick = 0,
    treatment = { type = "bandage", item_id = "bandage", healing_boost = 2 },
}
```

The injury changes state only if its `healing_interactions` lists this object for the current state. A treatment already in use cannot be applied again.

---

## Removal

`remove bandage` unbinds the pair:

| Situation | Result |
|---|---|
| Injury still present | `treatment` is cleared; a `treated` injury returns to `active` and takes that state's `damage_per_tick` again |
| Injury already gone | The object is simply released |

Either way the bandage becomes `soiled`. Washing it with a water source makes it `clean` again:

```
clean ──apply──► applied ──remove──► soiled ──wash──► clean
```

Removing a bandage too early therefore has a consequence: the bleeding returns.

---

## Accumulating Damage

```
health = max(0, max_health - sum(injury.damage))
```

Each turn every injury adds its own `damage_per_tick`:

| Scenario | Drain per turn |
|---|---|
| One untreated bleeding wound | 5 |
| Two untreated bleeding wounds | 10 |
| One bandaged, one untreated | 5 |

Example: `max_health = 100`, wounds with damage 20 (bandaged) and 15 (untreated, 5 per turn). Health is 65 now and 60 next turn.

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-TARGET001 | Priority-ordered matchers | Players can name a wound, a limb or nothing |
| D-TARGET002 | Auto-target a single candidate | Less friction |
| D-TARGET003 | Dual binding | Either side can find the other |
| D-TARGET004 | Applied treatments remain the same object | The bandage is marked in use rather than moved to a new slot |
| D-TARGET006 | Removal resumes the state's damage rate | Premature removal has consequences |

---

## Related

- [injuries.md](injuries.md)
- [health.md](health.md)
- [inventory.md](inventory.md)
