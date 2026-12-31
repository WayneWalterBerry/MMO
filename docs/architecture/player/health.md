# Player Health System

In the injury system, health is derived from injuries:

```lua
function injuries.compute_health(player)
    local total_damage = 0
    for _, injury in ipairs(player.injuries or {}) do
        total_damage = total_damage + (injury.damage or 0)
    end
    return math.max(0, (player.max_health or 100) - total_damage)
end
```

Each injury instance records the damage it has caused. Removing an injury removes its contribution, so health rises without any "restore N health" step. `max_health` defaults to 100.

The combat resolver, which treats player and creatures alike, also decrements a `health` field on the defender in addition to inflicting an injury.

---

## Sources of Damage

| Source | Effect on `injury.damage` |
|---|---|
| Infliction | Starts at the definition's `initial_damage`, or the amount supplied by the weapon or trap |
| Over-time injuries | Grows by `damage_per_tick` each turn |
| Degenerative injuries | `damage_per_tick` itself grows each turn, up to `max_damage` |

Even instant death works this way: an injury with damage equal to `max_health` leaves health at zero.

Objects own their numbers. Weapons, traps and poisons declare damage and injury type; the engine applies them.

**Self-infliction ceiling:** self-inflicted damage is capped so health stays at least 1, and self-inflicted injuries alone never kill.

---

## Death

The player dies when derived health reaches zero from injuries that are not all self-inflicted. Checks happen:

- after the injury tick that follows each command,
- on each forced tick while unconscious,
- during sleep,
- when a drink or effect injures the player.

A `fatal` injury state can carry a `death_message`. Death ends the game.

---

## Healing

- **Cure** removes the injury, and its damage with it.
- **Treat** moves the injury to another state (for example `treated`) and sets `damage_per_tick` to 0. Damage already done remains until the injury is removed.

Healing is injury-specific; there is no generic "heal 40 points" item. The effects pipeline also offers a `heal` effect that reduces injury damage by an amount, used by food and similar effects.

---

## Display

The status bar shows `Health: N/Max` only when the player is hurt, plus a stress indicator. The `health` and `injuries` verbs list injuries and health.

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-HEALTH001 | Health is derived from injuries | No stale value to drift out of sync with the wounds |
| D-HEALTH002 | No generic "heal N HP" item | Specific remedies support puzzle design |
| D-HEALTH003 | Health is computed on read | No cache to invalidate |
| D-HEALTH004 | Damage is recorded on injury instances | Each wound knows what it cost |
| D-HEALTH005 | Death at derived health ≤ 0 | A clean threshold |
| D-HEALTH006 | Damage is declared on objects | Authors control gameplay; the engine stays generic |

---

## Related

- [injuries.md](injuries.md)
- [inventory.md](inventory.md)
- [player-model.md](player-model.md)
- [Object Core Principles](../meta/core-principles.md)
