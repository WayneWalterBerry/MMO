# Combat Turn Structure

`src/engine/combat/init.lua` treats one attack as a short pipeline of phases. Keeping the phases separate lets each decision (who, with what, how the target reacts, what happens) be supplied by the player, by creature behavior or by a test.

```
INITIATE → DECLARE → RESPOND → RESOLVE → NARRATE → UPDATE
```

| Phase | What happens |
|-------|--------------|
| INITIATE | Order combatants: higher `speed` first, then smaller size, then the attacker |
| DECLARE | Attacker commits a weapon and target zone |
| RESPOND | Defender chooses block, dodge, counter, flee or nothing |
| RESOLVE | [Damage resolution](damage-resolution.md): force, zone, tissue layers, severity |
| NARRATE | [Narration](combat-narration.md) turns the result into text |
| UPDATE | Health, injuries, weapon effects and death are applied |

`resolve_exchange(attacker, defender, weapon, zone, response, opts)` runs one attack through these steps and returns a result table carrying severity, zone, tissue, narration, `phase_log` and flags such as `defender_dead` and `combat_over`.

## Weapons

Anything that attacks is normalized to one weapon shape (type, material, force, message). If no weapon is given, the engine picks one of the attacker's `natural_weapons`, falling back to a bare fist.

## Player Combat Loop

`attack <creature> [zone]` (and synonyms; `hit` or `stab` aimed at a creature route here too):

1. The player chooses a stance: `aggressive`, `defensive` or `balanced`. Headless runs use `balanced`. A stressed player may bolt instead.
2. Up to 20 rounds run: the player's exchange, then the creature's counter-attack with its natural weapons. A defensive player blocks; otherwise the player dodges.
3. The fight ends on a death, a creature breaking below its flee threshold, a successful escape, or a stalemate.

### Interrupts

In interactive play the loop stops to ask for a new stance (or `flee`) when `interrupt_check` reports:

- the weapon broke (`weapon_break`),
- armor failed (`armor_fail`), or
- two attacks in a row were deflected (`stance_ineffective`), so the player is not left watching a fight that cannot progress.

Headless runs never interrupt.

### Fleeing

The chance to escape is `player_speed / (player_speed + creature_speed)`, reduced by leg injuries and stress. A failed escape gives the creature an exchange; success moves the player through an exit.

## Creature-Initiated Combat

A creature's attack action calls `run_combat(context, attacker, defender)`, which selects the weapon, stance, zone and response from [NPC behavior](npc-combat.md), resolves one exchange, and emits a `loud_noise` stimulus (louder for weapons and deaths) plus `creature_died` when the defender falls.

## Multi-Combatant Fights

The module also models a fight as a record with its own id, room and combatant list (`start_fight`, `join_fight`, `remove_combatant`, `sort_combatants`, `select_npc_target`, `resolve_round`). Turn order is speed, then smaller size, with the player last on ties. The game currently resolves fights exchange by exchange and uses these records only to remove a combatant that leaves.
