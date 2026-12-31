# Search Parser Integration

## Command forms

| Command | Search run |
|---------|------------|
| `search`, `search around`, `search the room`, `search everything` | Sweep the room |
| `search nightstand` | Sweep that object |
| `search drawer` | Sweep one part of its parent |
| `search match` (no object of that name in reach) | Find a match in the room |
| `search nightstand for matchbox` | Find within an object |
| `find matchbox` | Find in the room |
| `find match in nightstand` | Find within an object |
| `find something that can light the candle` | Goal search |

`search <noun>` treats the noun as a place only when it names an object exactly. Fuzzy matching is off here, so that `match` is not read as a `mat`. A closed container without surfaces answers "The X is closed." instead of being searched.

## Preprocessing

The `transform_search_phrases` stage of the [preprocessing pipeline](../parser/parser-tier-2-basic.md) reduces variants to `search` and `find`.

| Input | Becomes |
|-------|---------|
| `search for matches` | `search match` |
| `hunt for a key`, `rummage for a key` | `search key` |
| `rummage through wardrobe` | `search wardrobe` |
| `rummage`, `rummage around` | `search around` |
| `examine everything` | `search around` |
| `find everything` | `search` |

## Context

A find sets `context.last_noun` and records a discovery in the [context window](../parser/parser-tier-5-context.md), so these work:

```
find a match and light it
find matchbox
take it
```
