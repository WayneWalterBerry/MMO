# Creature System

Creatures are objects that act on their own. The engine in `src/engine/creatures/` is generic: every creature-specific trait lives in the creature's metadata (Principle 8).

## Metadata

A creature is an object with `animate = true` that builds on `src/meta/templates/creature.lua`. Beyond the usual identity, sensory and FSM fields, it can declare:

| Block | Purpose |
|-------|---------|
| `drives` | Needs such as `hunger`, `fear`, `curiosity`, each with `value`, `decay_rate`, `min`, `max` |
| `reactions` | Response to each [stimulus](stimulus-system.md) type: `fear_delta`, `message` |
| `behavior` | Temperament: `aggression`, `wander_chance`, `flee_threshold`, `prey`, `territorial`, `pack_animal`, `ambush`, `web_ambush`, `creates_object` |
| `movement` | Capabilities such as `can_open_doors` |
| `combat`, `health`, `max_health` | Fighting ability |
| `inventory`, `loot_table` | [What it leaves behind](creature-inventory.md), [and what it might](loot-tables.md) |
| `death_state`, `respawn` | [What it becomes](creature-death-reshape.md); how it returns (`home_room`, `timer`, `max_population`) |

## The Tick

Creatures act once per player command, after fire propagation and before injuries, so they respond to what the player has just done. `tick(context)` runs every animate object, isolating errors so one faulty creature cannot stop the game, then advances respawn timers and clears the stimulus queue.

Each living creature goes through:

1. **Instinct.** Territory effects, pack retreat and intrusion warnings.
2. **Drives.** Each drive moves by its `decay_rate`: hunger rises, fear fades.
3. **Stimuli.** Matching reactions adjust fear and may narrate.
4. **Bait.** A hungry creature goes to food that names it in `food.bait_targets`.
5. **Pack and ambush.** Allies share threats and courage; a lurking creature stays hidden until its trigger.
6. **Action.** Candidates are scored and the best one runs.

## Utility Scoring

Behavior is not scripted. Each action earns a score from drives and temperament, plus a little random jitter so creatures do not act like clockwork.

| Action | Score comes from |
|--------|------------------|
| `idle` | A constant baseline |
| `wander` | Curiosity and `wander_chance`; suppressed during combat |
| `flee` | Fear, once it reaches `flee_threshold` |
| `vocalize` | Unease and curiosity |
| `attack` | Aggression and hunger, when prey shares the room |
| `create_object` | `creates_object.priority`, such as a spider spinning a web |
| `call_pack` | Aggression, for an aroused pack animal |

This borrows Dwarf Fortress's idea that simple needs, competing, produce believable behavior.

## Predators, Morale and Packs

`behavior.prey` lists what a creature hunts, in order of preference. The player is just another possible entry. NPC fights run through the same combat engine as the player's.

After an exchange of blows, a creature whose health has fallen below its threshold tries to flee. With no way out it is *cornered* and stays to fight.

Pack animals present together share threats and are braver; only the alpha leads an attack at first.

## Movement

Creatures use the same exits as the player. A closed or untraversable passage stops them unless they can open doors, and objects with `obstacle.blocks_npc_movement` (a web, for example) keep them out of a room. Territorial creatures wander only within their territory or patrol rooms. Movement is narrated only when the player sees them arrive or leave.

## Module API

| Function | Purpose |
|----------|---------|
| `tick(context)` | Run all creatures; returns narration |
| `creature_tick(context, creature)` | Run one creature |
| `emit_stimulus(room_id, type, data)` | Queue an event |
| `get_creatures_in_room(registry, room_id)` | Animate objects in a room |
| `handle_creature_death(creature, context, room)` | Reshape a dead creature |

Modules are split by concern: `actions`, `stimulus`, `navigation`, `predator-prey`, `morale`, `pack-tactics`, `territorial`, `death`, `inventory`, `loot` and `respawn`.
