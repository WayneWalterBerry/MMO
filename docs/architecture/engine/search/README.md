# Search and Find Architecture

`src/engine/search/` implements `search` and `find`: a step-by-step walk of the room that narrates each object as it is checked, instead of answering with an instant lookup.

## Principles

| Principle | Behaviour |
|-----------|-----------|
| Discovery takes time | Each step advances the game clock by one minute |
| Near to far | Objects are visited in the room's order |
| Surfaces before insides | A piece of furniture's top is checked before its drawers |
| Peek, don't disturb | Unlocked containers are searched and their contents become reachable, but they still read as closed |
| Locks hold | Locked containers are reported and skipped |
| Hidden means hidden | Objects with `hidden` set are never visited or matched |
| Discovery is not acquisition | A find is announced, not picked up |
| Follow-ups work | A found object becomes the target of `it` |
| Works in the dark | Narration has separate touch and sight wording |
| Thin verbs | Verb handlers parse the command; the module owns the walk and its state |

A search covers one room and never crosses exits.

## Documents

| Document | Contents |
|----------|----------|
| [module-design.md](module-design.md) | Modules and their interfaces |
| [state-machine.md](state-machine.md) | Lifecycle of a search and what each step does |
| [data-model.md](data-model.md) | State, queue entries and the object fields search reads |
| [parser-integration.md](parser-integration.md) | Command forms and context |

## Related

- [Search and traverse design](../../../design/search-traverse.md)
- [Search verb](../../../verbs/search.md)
- [Verb system](../../../design/verb-system.md)
