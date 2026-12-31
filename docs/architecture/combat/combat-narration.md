# Combat Narration

`src/engine/combat/narration.lua` turns a resolution result into a sentence. Resolution produces facts (who, weapon, zone, tissue, material, severity); narration only words them, so text never drifts from what actually happened.

## Templates

`generate(result, light)` picks a random template for the result's severity, three per level:

- **Light templates** describe what is seen.
- **Dark templates** rely on sound and touch, because darkness is a normal condition (Principle 6).

| Placeholder | Filled from |
|-------------|-------------|
| `{attacker}` | Attacker's name, or "You" for the player |
| `{verb}` | The weapon's message ("bites", "punches") |
| `{target_possessive}` | "your" or the creature's possessive |
| `{zone}` | The zone's `names`, or a built-in word list |
| `{material}` | The weapon material, in natural words (tooth enamel becomes "fang" or "tooth", keratin becomes claws) |
| `{tissue}` | The deepest layer reached |

The rendered line is cleaned of doubled prepositions.

## Witnessed Combat

When a creature attacks and the player is in the attacker's room, the exchange's text is printed.

The module also provides a richer witness layer for fights the player is not part of:

- **Proximity:** `same` room gets the full narration (by light or dark), `adjacent` gets a distant sound, `distant` gets nothing.
- **Narration budget:** at most 6 lines per burst, so a crowd cannot flood the screen. Severe results and events involving the player always get through; the rest collapse into "[The melee continues...]".
- **Events:** morale breaks, combat sounds, and flee or investigate sounds.

The game loop does not currently call this layer; it is exercised by tests.
