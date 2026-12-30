# Parser Tier 3: Goal Planning (GOAP)

Tier 3 performs the preparatory actions a command needs before its verb handler runs. Code: `src/engine/parser/goal_planner.lua`.

## Interface

| Call | Purpose |
|------|---------|
| `goal_planner.plan(verb, noun, context)` | Returns a list of `{ verb, noun }` steps, or `nil` |
| `goal_planner.execute(steps, context)` | Runs each step through its verb handler; returns success |

The loop calls `plan` for every command before looking up its handler. The `options` system also calls it.

## When it plans

1. **Light:** the verb is `read` or `write` and there is no light. The plan lights an object that has a state with `casts_light`.
2. **Object prerequisites:** the target has `prerequisites[verb]`.
3. **Transitions:** otherwise, the target has a transition from its current state for that verb with `requires_tool`.

`burn` is treated as `light`.

```lua
prerequisites = {
    light = { requires = { "fire_source" } },
},

transitions = {
    { from = "unlit", to = "lit", verb = "light", requires_tool = "fire_source" },
},
```

`needs_tool` may be used in place of `requires`. Only the first entry of `requires` is planned, and other fields such as `auto_steps` are ignored.

## Finding tools

An object supplies a tool through `provides_tool` (a string or a list).

| Capability | Plan |
|------------|------|
| `fire_source` | Find an unspent match, open its containers, take it, then strike it on an object with `has_striker`. Spent matches are dropped or moved out of the way first |
| anything else | Find an object with `provides_tool`, open its container if needed, take it |

## Where it looks for matches

| Searched | Not searched |
|----------|--------------|
| Hands and containers held in them | Containers inside a room-level container |
| Room objects | |
| Contents of room containers | |
| Surface contents, including inaccessible surfaces | |
| Containers resting on surfaces | |

A match in a matchbox inside the nightstand drawer is two containers deep, so `light candle` does not plan from it. The search for other tools does not look inside containers that rest on surfaces or are held.

## Execution

- The game prints "You'll need to prepare first..." and narrates `take`, `open` and `find` steps.
- A step whose verb has no handler stops the plan and the command.
- After the plan, the original command runs normally.

| Limit | Value |
|-------|-------|
| Chain depth | 7 |
| Steps per plan | 20 |

In a multi-command line, if the last command has a plan, only the last command runs.

## Tests

`test/parser/test-goap-tier6.lua`

## Related

- [Tier 1](parser-tier-1-basic.md)
- [Pipeline overview](../parser/parser-pipeline-overview.md)
