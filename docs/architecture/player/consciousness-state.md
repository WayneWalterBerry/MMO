# Consciousness State

Consciousness is a player-level state that controls whether the player can act. It lives on the player:

```lua
player.consciousness = {
    state = "conscious",       -- "conscious" | "unconscious"
    wake_timer = 0,            -- turns until waking
    cause = nil,               -- what knocked the player out, used for narration
    unconscious_since = nil,
}
```

A missing table means conscious.

---

## State Machine

```
conscious ──(knockout)──► unconscious ──(wake_timer = 0)──► conscious
                               │
                               └──(health ≤ 0)──► dead
```

There is no dazed or half-conscious state.

---

## Losing Consciousness

- **Effects.** An `inflict_injury` effect with `causes_unconsciousness` knocks the player out. The duration in turns comes from the injury definition's `unconscious_duration[severity]` (severity defaults to moderate); without one, from the effect's own `unconscious_duration.min`, else 5. Traps such as falling objects and a gas vent work this way.
- **Hitting your head.** A self-inflicted blow to the head knocks the player out for 5 turns and causes a concussion. A helmet (worn on the head or flagged `is_helmet`) shortens this by its `reduces_unconsciousness` fraction (default 0.5), to no less than one turn, and takes damage itself.

```lua
-- injury definition
unconscious_duration = { minor = 3, moderate = 5, severe = 10 }
```

---

## Game Loop

The loop checks consciousness before asking for input. While unconscious, each iteration:

1. Ticks injuries and prints their messages.
2. Checks for death. A player cannot wake from death; the message depends on the cause.
3. Decrements `wake_timer`.
4. At zero, narrates waking according to the cause, reports how weak the player feels, and resets the consciousness fields.

```
tick injuries → check death → decrement timer → check wake
```

Verb handlers also refuse to act while the player is unconscious.

The duration is counted in turns, not in clock time.

---

## Sleep

Voluntary sleep (`sleep`, `rest`, `nap`) shares the idea of forced inactivity. It runs 10 ticks per game hour (10 minutes to 12 hours), ticking object FSMs, timers and injuries. Sleeping with a serious wound can kill. Rest also relieves stress when the room is safe.

Injuries and consciousness stay independent: the injury system only knows how to tick, while the loop and the sleep verb decide when.

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-CONSC001 | Consciousness is player state | Follows the single canonical player table |
| D-CONSC002 | No intermediate state | Clean transitions |
| D-CONSC003 | The loop uses a simple conditional, not an FSM module | One check does not justify a framework |
| D-CONSC004 | The injury system is unaware of consciousness | No coupling needed |
| D-CONSC005 | Sleep and unconsciousness both tick injuries | Inactivity does not pause harm |
| D-CONSC006 | Death is checked before waking | Priority is unambiguous |
| D-CONSC007 | A missing field means conscious | Older state needs no migration |
| D-CONSC008 | The wake timer counts turns | Independent of clock time |

---

## Related

- [health.md](health.md)
- [injuries.md](injuries.md)
- [appearance-subsystem.md](appearance-subsystem.md)
