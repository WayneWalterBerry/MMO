# Parser Tier 5: Fuzzy Noun Resolution

Tier 5 finds the object a player means when the words do not match exactly. Code: `src/engine/parser/fuzzy.lua`. No small language model is used.

## When it runs

Verb handlers find objects with `find_visible` (`verbs/helpers/search.lua`), which tries:

1. context references ([Tier 4](parser-tier-4-context.md))
2. exact matching
3. vague spatial references such as `thing on nightstand`
4. `fuzzy.resolve`

Fuzzy resolution is skipped when `ctx._exact_only` is set or a disambiguation prompt is already pending. Some verb handlers also call `fuzzy.score_object` directly.

## Candidates

- Visible room objects and their parts
- Items on accessible surfaces, and the contents of containers there
- Held objects, their contents and parts
- Worn objects and their contents

## Scoring

| Match | Example | Score |
|-------|---------|-------|
| Exact name, keyword or id | `nightstand` | 10 |
| Material plus part of a name | `wooden stand` | 5 |
| Size or weight plus part of a name | `small bottle` | 5 |
| Part of a name (3+ letters) | `stand` | 4 |
| Typo | `nighstand` | 3–4 |
| Material or size/weight alone | `wooden thing`, `heavy one` | 3 |
| Right material, different name | | 2 |

- Material words (`wooden`, `brass`, `glass`, `silk` and others) are compared with the object's `material` or `categories`.
- `heavy` and `light` use `weight`; `big`, `large`, `small`, `tiny` and `little` use `size`.
- Typo distance: none for 3 letters or fewer, 1 for 4 letters, 2 for longer words. The shorter word must be at least 80% of the longer one's length.

## Result

The highest score wins. Among tied size or weight matches, the largest or smallest value wins. Any remaining tie asks "Which do you mean: A or B?".

`correct_typo`, `score_with_context`, `confidence`, `MIN_CONFIDENCE` and `AUTO_ACCEPT` are not used by the game.

## Tests

`test/parser/test-fuzzy-nouns.lua` and `test/parser/test-fuzzy-resolution.lua`

## Related

- [Tier 4](parser-tier-4-context.md)
- [Pipeline overview](../parser/parser-pipeline-overview.md)
