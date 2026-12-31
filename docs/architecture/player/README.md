# Player System — Architecture Overview

The player is a first-class entity in the game state: a Lua table at `ctx.player`, built in `src/main.lua` (and in `web/game-adapter.lua` for the browser). The player system covers everything the player is and everything that happens to the player.

**Core invariant:** `ctx.player` is the single canonical home for mutable player state. Player data does not live on the `ctx` root. Values that can be computed from that state (appearance text, health from injuries) are derived when needed.

---

## Subsystems

| Subsystem | Doc |
|---|---|
| Player model (entity, hands, worn items, skills) | [player-model.md](player-model.md) |
| Movement | [player-movement.md](player-movement.md) |
| Sensory (light, darkness, senses) | [player-sensory.md](player-sensory.md) |
| Health | [health.md](health.md) |
| Injuries | [injuries.md](injuries.md) |
| Injury targeting | [injury-targeting.md](injury-targeting.md) |
| Injury definition example | [injury-template-example.md](injury-template-example.md) |
| Inventory and object resolution | [inventory.md](inventory.md) |
| Appearance | [appearance-subsystem.md](appearance-subsystem.md) |
| Consciousness | [consciousness-state.md](consciousness-state.md) |

---

## System Interactions

### Health and injuries

The injury system derives health from injuries:

```
health = max(0, max_health - sum(injury.damage))
```

Removing an injury removes its damage, so healing needs no separate "add health" step. See [health.md](health.md).

### Healing and injuries

Healing objects name the injury types they cure. A bandage treats bleeding, not poison. See [injuries.md § Injury-Specific Healing](injuries.md#injury-specific-healing).

### Injuries and FSMs

Each injury type is a data file with states and transitions, the same pattern objects use. Definitions live with their world, in `src/meta/worlds/<world>/injuries/`.

### Hands and object resolution

What the player holds or wears determines which tools are available and which object a noun refers to. See [inventory.md § Object Resolution Order](inventory.md#object-resolution-order).

### Game loop

After each command the loop ticks object FSMs and timers in the player's surroundings, then creatures, then the player's injuries, and then checks for death. While the player is unconscious, the loop skips input and ticks injuries until the player wakes or dies.

---

## Design Philosophy

1. **Health follows from injuries.** An injury carries its own damage.
2. **Two hands.** Carrying is a strategic choice.
3. **Object resolution depends on the verb.** Interaction verbs look in the player's hands first; acquisition and examination verbs look in the room first.
4. **One canonical player state.** New player state goes on `ctx.player`.
5. **Objects own their numbers.** Weapons, traps and remedies declare damage and effects; the engine applies them.
6. **Injuries are FSMs.** The same states-and-transitions model as objects.
7. **Healing is specific.** A remedy works only on the injuries it names.

---

## Related Architecture

- [Object Core Principles](../meta/core-principles.md)
- [Engine Event Handlers](../engine/event-handlers/README.md)
- [Effects Pipeline](../engine/effects-pipeline.md)
