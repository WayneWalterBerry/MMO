# Parser

The parser turns typed text into a verb and a noun and runs the verb's handler. It is pure Lua and calls no language model. Code: `src/engine/parser/`, with dispatch in `src/engine/loop/init.lua`.

## Start here

| Document | Contents |
|----------|----------|
| [Pipeline overview](parser-pipeline-overview.md) | How the pieces fit together, and known gaps |
| [Player input reference](parser-overview.md) | What the player can type |

## Tiers

The numbers are names, not the order of execution.

| Tier | Document | Job | Code |
|------|----------|-----|------|
| 1 | [Politeness](parser-tier-1-politeness.md) | Remove polite and conversational wording | `politeness.lua` |
| 2 | [Preprocessing and verb dispatch](parser-tier-2-basic.md) | Normalize input and dispatch known verbs | `preprocess.lua`, `preprocess/` |
| 3 | [Phrase matching](parser-tier-3-compound.md) | Match unknown verbs against known phrases | `init.lua`, `embedding_matcher.lua` |
| 4 | [Goal planning](parser-tier-4-goap.md) | Plan prerequisite actions | `goal_planner.lua` |
| 5 | [Context window](parser-tier-5-context.md) | Remember recent context | `context.lua` |
| 6 | [Fuzzy noun resolution](parser-tier-6-fuzzy.md) | Resolve inexact object names | `fuzzy.lua` |

The Tier 3 matcher, its index and build scripts are described in [embedding-system.md](embedding-system.md).

## Other documents here

These record plans and analysis, and may not match the current code.

| Document | Contents |
|----------|----------|
| [parser-strategy.md](parser-strategy.md) | Parser strategy |
| [prime-directive-roadmap.md](prime-directive-roadmap.md) | Improvement roadmap |
| [hang-root-cause-analysis.md](hang-root-cause-analysis.md) | Analysis of a parser hang |
