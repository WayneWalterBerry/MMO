# Inventory System

What the player carries is expressed by two structures on the player: the hands and the worn list. Containers among them hold further objects.

```lua
player = {
    hands = { left_item, nil },            -- object instances (or IDs) in each hand
    worn  = { "leather-backpack-id" },     -- IDs of worn objects
}

-- a held or worn container
{ id = "backpack", container = true, contents = { "rope-id", "bandage-id" } }
```

**Invariant:** an object is in exactly one place: a room, a surface or container, a hand, or worn.

---

## Carried Set

Anything the player carries is one of:

1. an object in a hand,
2. an object inside a held container (bag),
3. a worn object,
4. an object inside a worn container.

`get_all_carried_ids` collects all four; `inventory_weight` sums their weight. Containment limits (size, weight, capacity, categories) are declared by each container object and validated by the containment system.

---

## Moving Objects

| Action | Effect |
|---|---|
| `take` | Object moves from room, surface or container to a free hand (two-handed objects take both) |
| `drop` | Object moves from a hand to the room |
| `put` | Object moves into a container or onto a surface |
| `wear` / `remove` | Object moves between hand and worn list |
| Consume | Food and single-use remedies leave the game |

See [player-model.md](player-model.md#hand-system) for hand rules.

---

## Object Resolution Order

A noun such as "candle" can match several objects, so the search order depends on the verb. The parser's context (pronouns like "it", recent discoveries) is consulted first; hidden objects and inaccessible zones are skipped.

### Interaction verbs

`use`, `light`, `drink`, `open`, `close`, `pour`, `eat`, `extinguish`, `wear`, `remove`, `apply`, `stab`, `cut`, `slash`, `dump`, `empty`, `pry`, `shut`, `jab`, `pierce`, `stick`, `slice`, `nick`, `carve`

**Order:** Hands → Bags → Worn → Room → Surfaces → Parts

The player acts on what they control: with a candle in hand and another on the table, "light candle" lights the held one.

### All other verbs (take, examine, …)

**Order:** Room → Surfaces (including nested containers) → Parts → Hands → Bags → Worn

The player reaches into the world: "take candle" picks up the one on the table.

When room matches tie, the game asks "Which do you mean: …?".

---

## The `inventory` Verb

`inventory` (or `i`) reports each hand, the contents of held bags, worn items with their slots, and a lit match flame if one is flickering:

```
Left hand: a leather bag
  (contains:)
    a linen bandage
Right hand: (empty)
Worn:
  a wool cloak (back)
```

---

## Design Decisions

| ID | Decision | Rationale |
|---|---|---|
| D-INV001 | Carried state lives on the player | One canonical place |
| D-INV002 | Containers hold `contents` lists | "A bag holds things" maps directly to data |
| D-INV005 | `inventory` reads player state | No separate inventory store |
| D-INV006 | Consumables are removed on use | Single-use items stay single-use |

---

## Related

- [player-model.md](player-model.md)
- [injuries.md](injuries.md)
- [Object Core Principles](../meta/core-principles.md)
