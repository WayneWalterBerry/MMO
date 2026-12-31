# Armor System

Armor reduces injury damage based on what the worn item is made of, how much it covers, how well it fits and what condition it is in.

## Core Idea

Armor is not a number on an item. An object declares a `material`, and protection is **derived** from that material's physical properties (Principle 9). A new material or a new wearable therefore behaves plausibly without any armor-specific tuning, and a ceramic pot worn on the head is a poor but real helmet.

The system is a **before-interceptor** on the [effects pipeline](effects-pipeline.md). Injury sources do not know about armor; the interceptor adjusts an `inflict_injury` effect before its handler runs.

```
inflict_injury { location = "head", damage = 8 }
  → armor interceptor: find worn items covering "head"
  → reduce damage, narrate, roll for degradation
  → inflict_injury handler applies the reduced damage
```

The module is `src/engine/armor.lua`: `armor.register(effects)` installs the interceptor, and `armor.degrade_covering_armor(player, location, damage, impact_type)` wears items down when the player is hit.

## Protection

For each covering item:

```
base       = hardness × 1.0 + flexibility × 1.0 + min(1, density / 3000) × 0.5
protection = base × coverage × fit × condition
```

| Factor | Values |
|--------|--------|
| `coverage` | Fraction of the location covered; default 1.0 |
| `fit` | `makeshift` 0.5, `fitted` 1.0 (default), `masterwork` 1.2 |
| Condition (`_state`) | `intact` 1.0, `cracked` 0.7, `shattered` 0 |

Protection from all covering layers is summed and rounded down, then subtracted from damage. **Damage never drops below 1:** armor mitigates, it does not grant immunity.

An item covers a location if its `covers` list contains it; without a `covers` list, its wear slot must equal the location.

## Degradation

Brittle materials break. On each hit to a covering item:

```
break chance = material.fragility × (damage / 20) × impact factor
```

The impact factor is 0.5 for piercing, 1.0 for slashing and 1.5 for blunt. Success moves the item one step along `intact → cracked → shattered`. Materials with no fragility never break.

Worn headgear may also declare `reduces_unconsciousness`, which shortens knockouts from head blows.

## Wearable Metadata

```lua
material = "ceramic",
wear = {
    slot = "head",
    layer = "outer",          -- inner, outer or accessory
    coverage = 0.8,
    fit = "makeshift",
},
```

Two items conflict when they claim the same slot and layer, so clothing and armor can be layered. `wear` may also declare `max_per_slot`, `blocks_vision`, `provides_warmth` and `wear_quality`.

See [material properties](material-properties.md).
