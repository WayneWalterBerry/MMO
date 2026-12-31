# Parser Tier 5: Context Window

Tier 5 remembers recent activity so players can refer back to it. Code: `src/engine/parser/context.lua`. The state is held in memory and is not saved.

## State

| State | Size | Written by |
|-------|------|------------|
| Recent objects, newest first | 5 | Object lookup, searches |
| Search discoveries, newest first | 5 | `search/init.lua` |
| Previous room | 1 | `verbs/movement.lua` |

The game loop also keeps `context.last_noun`: the noun of the last successful Tier 2 command, or an object name typed on its own. When a command's noun has several words, the first is dropped. The `around` of `search around` is not recorded.

## Resolution

| Input | Resolves to | Where |
|-------|-------------|-------|
| `it`, `them`, `that`, `this`, `those`, `the same`, `the same thing` | `last_noun` | Loop |
| Verb with no noun | `last_noun`, otherwise the newest object | Loop |
| `it`, `that`, `this`, `one` | Newest object | Object lookup |
| `other`, `other one` | Second newest object | Object lookup |
| `the thing I found` and similar | Latest discovery | Loop and object lookup |
| `what's this`, `what is that` | `examine` on the newest object (or `last_noun`) in reach, otherwise `look` | Loop |
| `go back` | Previous room | Movement |

The loop does not fill a missing noun for movement verbs, sense verbs, `examine`, `drop`, or commands such as `inventory`, `help`, `sleep` and `wait`.

## API

| Function | Purpose |
|----------|---------|
| `push(obj)`, `peek()` | Add and read recent objects |
| `push_discovery(obj)`, `last_discovery()` | Add and read discoveries |
| `set_previous_room(id)`, `get_previous_room()` | Room history |
| `resolve(noun)` | Resolve a reference to an object |
| `recency_score(id)` | 5 for the newest object down to 1; 0 if absent |
| `reset()` | Clear all state |

`set_last_command`, `resolve_repeat` (`again`), `set_last_direction` and `get_last_direction` exist but the game does not call them. `recency_score` is used only by scoring paths the game does not enable.

## Tests

`test/parser/test-context.lua` and `test/parser/test-context-window.lua`

## Related

- [Tier 6](parser-tier-6-fuzzy.md)
- [Pipeline overview](parser-pipeline-overview.md)
