# NPC Combat Behavior

Creatures fight according to their metadata. `src/engine/combat/npc-behavior.lua` and the creature modules interpret it; no creature has its own code.

## Metadata

```lua
combat = {
    size = "tiny",
    speed = 6,
    natural_weapons = {
        { id = "bite", type = "pierce", material = "tooth-enamel",
          zone = "head", force = 2, target_pref = "arms", message = "sinks teeth into" },
    },
    natural_armor = nil,
    behavior = {
        aggression = 20,
        flee_threshold = 0.3,
        attack_pattern = "opportunistic",
        defense = "dodge",
        target_priority = "weakest",
    },
}
```

## Decisions

**Stance** follows `attack_pattern`:

| Pattern | Stance |
|---------|--------|
| aggressive, sustained, ambush, cornered | aggressive |
| hit_and_run, defensive | defensive |
| opportunistic, random | balanced |

A cornered creature is always aggressive.

**Defense** uses `combat.behavior.defense`; `"none"` means no reaction, and a cornered creature that would flee counters instead.

**Target zone** follows `target_priority`: `weakest` picks a vital zone, `threatening` the largest zone, anything else is random.

**Ambush:** an ambushing creature's first strike multiplies its weapon force (`behavior.ambush.damage_bonus`, default 1.5).

## Choosing Whom to Fight

Creatures pick targets through predator–prey data: a `behavior.prey` list, which may include the player. In a multi-combatant fight, `select_npc_target` prefers listed prey, and otherwise an aggressive creature takes the smallest opponent.

## Morale

After combat, a creature whose health fraction is below its flee threshold tries to escape through a random usable exit, entering the `alive-flee` state. With no way out it becomes `alive-cornered`. A creature that is wounded and trapped is more dangerous than one that can leave, which is why the two cases differ. Pack members can have a lower threshold.

## Aftermath

A creature killed in combat becomes a corpse object (see [damage resolution](damage-resolution.md)), and the death handler and respawn registry take over. Combat noise is emitted as a stimulus so nearby creatures can react.
