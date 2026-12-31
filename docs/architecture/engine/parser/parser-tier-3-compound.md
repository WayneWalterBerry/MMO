# Parser Tier 3: Phrase Matching

Tier 3 handles commands whose verb has no handler, even after typo correction. It finds the closest phrase in a prebuilt index and runs that phrase's verb and noun.

Algorithm, index format and build scripts: [embedding-system.md](embedding-system.md).

## Interface

| Call | Purpose |
|------|---------|
| `parser.init(assets_root, debug)` | Loads the index; returns `{ matcher, threshold, diagnostic }` |
| `parser.fallback(instance, input, context)` | Matches and dispatches; returns `true` if a handler ran |

The loop calls `fallback` when `context.parser` is set. `src/main.lua` and `web/game-adapter.lua` set it at startup.

## Behaviour

- The input is the command as [Tier 1](parser-tier-1-politeness.md) left it, without Tier 2's preprocessing.
- A match runs when its score is above the threshold (0.40) and the verb has a handler.
- The handler receives the noun from the matched phrase, not the player's words.
- Input without a recognisable verb is never matched.

| Input | Result |
|-------|--------|
| `retrieve the candle` | `get candle` |
| `observe the mirror` | `examine mirror` |
| `destroy the mirror` | `break mirror` |
| `frobnicate the candle` | no match |

## Not applied to Tier 3 commands

The handler is called directly, so these loop steps do not apply:

- pronoun and missing-noun filling
- `with`, `into`, `in` and `to` extraction
- prerequisite planning
- updating the last noun

In E-rated worlds, violent verb handlers refuse Tier 3 matches too (`src/engine/rating.lua`).

## Failure output

Normally: `I'm not sure what you mean. Try 'help' to see what you can do, or describe what you're trying to accomplish.`

With `--debug`, the best candidate and its score are shown instead.

## Related

- [Tier 2](parser-tier-2-basic.md)
- [Pipeline overview](parser-pipeline-overview.md)
