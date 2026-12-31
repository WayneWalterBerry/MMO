# Body Zone System

A combatant's body is data: a `body_tree` of named zones. The combat resolver reads it to decide where a blow lands, what it must get through, and how bad the result is. Humans and creatures use the same structure, so there is no creature-specific combat code (Principle 8). Body shape is declared, not programmed.

## Format

```lua
body_tree = {
    head  = { size = 1, vital = true,  tissue = { "hide", "flesh", "bone" } },
    body  = { size = 3, vital = true,  tissue = { "hide", "flesh", "bone", "organ" },
              names = { "body", "flank", "belly" } },
    legs  = { size = 2, vital = false, tissue = { "hide", "flesh", "bone" } },
    tail  = { size = 1, vital = false, tissue = { "hide", "flesh" } },
}
```

| Field | Meaning |
|-------|---------|
| `size` | Relative surface area; the weight used when a zone is picked at random |
| `vital` | Marks zones an opportunist targets |
| `tissue` | Material names from outermost to innermost layer |
| `names` | Optional words the narrator uses for the zone |
| `on_damage` | Optional list of consequence labels (`weapon_drop`, `reduced_movement`, …). Descriptive metadata; no engine code acts on it |

Zones differ by anatomy: a spider has `cephalothorax`, `abdomen` and chitin-covered legs, a bat has wings, a wolf has forelegs and hindlegs. The player's tree is built in `src/main.lua` (`head`, `torso`, `arms`, `hands`, `legs`, `feet`).

## Zone Selection

- **Aimed attack:** honored only when there is light and the weapon allows targeting. An aimed blow can still miss onto another zone, chosen by size.
- **Unaimed attack or darkness:** a zone is picked at random, weighted by `size`.

## Tissue Layers

A blow works through the `tissue` list from the outside in, using each material's hardness and flexibility from the material registry. The deepest layer it damages decides the severity: skin or hide grazes, flesh hits, bone is severe, organ is critical. See [damage resolution](damage-resolution.md).

Because layers are ordinary materials, anatomy follows the same physics as every object (Principle 9): chitin turns a blade that hide would not, and an organ is only reachable through whatever covers it.
