# Engine Architecture Decisions

The decisions that define the engine's core shape. They reinforce each other and are meant to be read together.

| # | Decision |
|---|----------|
| D-14 | Code mutation is state change |
| D-15 | Object definitions are Lua tables |
| D-16 | Engine and world are both Lua |
| D-17 | The LLM is a build tool, not a runtime dependency |
| D-19 | The parser is more than verb-noun |

---

## D-14: Code Mutation Is State Change

Classical interactive fiction handles change by flipping flags: a broken mirror sets `mirror.is_broken = true` and the definition stays the same. That is simple, but it limits what can change: the values move, the structure never does.

Here, when an action changes what an object *is*, the engine replaces its definition with a different one:

```lua
-- cloth.lua
mutations = {
    make_bandage = { becomes = "bandage" },
    make_rag     = { becomes = "rag" },
},
```

The engine loads the source for `bandage`, carries over where the old object was and what it held, and registers the new definition under the same registry ID. The cloth no longer exists. A mutation can also list `spawns`; a mutation with `spawns` and no `becomes` destroys the object and leaves the spawned objects in the room.

Why substitution rather than flags:

- **Narrative honesty:** a bandage is a different thing, not cloth with a flag set.
- **New behavior:** the replacement can have verbs, sensory text and transitions the original never had.
- **Simple world model:** there are no flag combinations to reason about. The current definition is the current state.

Objects whose states are variations of one thing (a candle that is lit or unlit) declare a finite state machine inside their definition. The current state is part of the object's table, and every state is described in the same file. See [effects-pipeline.md](effects-pipeline.md) and [event-hooks.md](event-hooks.md) for what fires around these changes.

---

## D-15: Object Definitions Are Lua Tables

An object is a `.lua` file that returns a table. The table holds data (name, description, sensory text, containment) and may hold functions (`on_look`, `on_drop`). There is no translation layer between the authored form and the live form: the loader executes the source, resolves the template, and registers the result.

The unit of mutation is the whole definition. The unit of state change within a definition is an FSM transition.

---

## D-16: Engine and World Are Both Lua

The engine and the content that defines the world are written in the same language, so content can carry behavior and the engine can load new definitions while running.

- **Self-modification:** `load()` is what makes D-14 possible.
- **Code and data together:** a Lua table is both.
- **Small and portable:** the engine is pure Lua with no external runtime dependencies, so the same source runs in a terminal and in a browser through Fengari.
- **Sandboxing:** object source runs in a restricted environment without `os` or `io` (`src/engine/loader/init.lua`).

---

## D-17: The LLM Is a Build Tool

A language model may help author content before it ships, and people hand-tune the result. The running game makes no LLM calls, so there is no per-player or per-interaction token cost, and the quality of the world is a design responsibility rather than a runtime gamble.

---

## D-19: The Parser Is More Than Verb-Noun

"Grab the old rusty key from the chest" should work, not only "take key". The parser is a layered pipeline: input normalization and rich aliases first, then local semantic matching, goal planning, conversational context and fuzzy noun resolution. Everything runs locally, which keeps D-17 intact.

See [the parser pipeline overview](parser/parser-pipeline-overview.md).

---

## Related

- [Game design foundations](../../design/game-design-foundations.md)
- [Source tree](src-structure.md)
- Research: `resources/research/architecture/code-data-blended-languages.md`
- Research: `resources/research/architecture/modern-text-adventure-data-structures.md`
