# Stimulus System

Creatures learn what happened through *stimuli*: small events placed on a queue. Whatever makes something happen announces it, and each creature decides from its own metadata whether to care. Verbs never need to know which creatures exist.

## Format

```lua
{
    room_id = "cellar",               -- where it happened
    stimulus_type = "loud_noise",
    data = { intensity = 3 },         -- optional details
}
```

`creatures.emit_stimulus(room_id, type, data)` queues one.

## Sources

| Type | Emitted when |
|------|--------------|
| `player_enters` | The player moves into a room |
| `player_attacks` | The player attacks a creature |
| `loud_noise` | A loud effect, or a creature's attack |
| `light_change` | An FSM transition changes whether an object casts light |
| `creature_attacked` | One creature attacks another |
| `creature_died` | One creature kills another |
| `creature_fled` | A creature breaks off and flees from the player |
| `pack_call` | A pack animal howls for allies |

A new type needs only an emitter and a matching entry in some creature's `reactions`.

## Reactions

```lua
reactions = {
    player_enters = { fear_delta = 35, message = "A rat freezes, beady eyes fixed on you." },
    loud_noise    = { fear_delta = 25, message = "The rat startles at the noise." },
},
```

A reaction changes the creature's fear and optionally narrates. It does not choose what the creature does next: that comes from [utility scoring](creature-system.md), which fear feeds into.

## Perception

Stimuli weaken with distance, measured in room hops through exits (a breadth-first search):

| Distance | Fear change | Message |
|----------|-------------|---------|
| Same room | Full | Shown |
| Adjacent room | Half | None |
| Farther | None | None |

This keeps creatures from being omniscient: a fight is alarming in the room, unsettling next door and unnoticed beyond.

## Lifetime

Stimuli accumulate while a command resolves. During the creature tick every creature reads the whole queue, so several can react to one event, as a nest of rats should. The queue is then cleared. Stimuli are one-shot events, not memory.
