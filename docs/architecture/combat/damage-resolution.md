# Damage Resolution

`src/engine/combat/resolution.lua` decides what an attack does from physical properties. There are no damage tables per weapon or armor classes: a blade's material, the attacker's size, and the layers of the target determine the outcome (Principle 9).

## Force

```
base_force = weapon material density × attacker size × weapon force × 0.1
```

| Size | tiny | small | medium | large | huge |
|------|------|-------|--------|-------|------|
| Multiplier | 0.5 | 1 | 2 | 4 | 8 |

Force is then scaled by:

- **Stance:** aggressive ×1.3, defensive ×0.7, balanced ×1, for attack and for defense.
- **Stress:** a penalty on the player's attacks.
- **Defender response:** block ×0.3; dodge has a 40% chance to deflect entirely; flee ×0.5 and ends the fight.
- **Cornered bonus:** an optional multiplier for a creature with nowhere to run.

No force left means a deflection.

## Penetration

The target [zone](body-zone-system.md) lists its tissue layers from the outside in.

**Edged and piercing** attacks start with `base_force × max_edge` of the weapon material, so a material that takes a keener edge goes deeper. Each layer subtracts `hardness × 200`. While the remainder stays positive the layer is penetrated and the attack continues inward.

**Blunt** attacks transmit rather than cut. At each layer the transferred force is `remaining × (1 − flexibility)`; the layer is damaged if that exceeds `hardness × 100`, and 80% of the force carries to the next layer. A blunt blow can therefore break what lies under a soft covering.

## Severity

The deepest damaged layer sets the severity:

| Deepest layer | Severity | Health damage | Edged/pierce injury | Blunt injury |
|---------------|----------|---------------|---------------------|--------------|
| none | DEFLECT | 0 | — | — |
| skin, hide, chitin, … | GRAZE | 1 | minor-cut | bruised |
| flesh | HIT | 3 | bleeding | bruised |
| bone | SEVERE | 6 | bleeding | crushing-wound |
| organ | CRITICAL | 10 | bleeding | crushing-wound |

The update step subtracts health, inflicts the injury on defenders that track injuries, and rolls any `on_hit = { inflict, probability }` effect (venom, disease) for a HIT or worse. A creature reduced to 0 health becomes a dead, portable, inanimate object described by its `dead` state.

## Examples

| Attack | Result | Why |
|--------|--------|-----|
| Bare fist vs rat body | GRAZE | The hide passes the blow on, but the flesh beneath absorbs it |
| Rat bite vs player arm | HIT | Tooth enamel's keen edge cuts skin and flesh and stops at bone |
| Silver dagger vs rat body | CRITICAL | Dense, keen metal reaches the organs and kills |

Heavier materials and bigger attackers hit harder, and keener edges go deeper, without any per-matchup tables.
