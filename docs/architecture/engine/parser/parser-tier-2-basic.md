# Parser Tier 2: Preprocessing and Verb Dispatch

Tier 2 turns a command into a verb and a noun, then calls the verb's handler.

The command arrives with polite wording already removed by [Tier 1](parser-tier-1-politeness.md).

| Code | Role |
|------|------|
| `src/engine/parser/preprocess.lua` | Pipeline definition and public functions |
| `src/engine/parser/preprocess/` | Stages, command splitting and word tables |
| `src/engine/loop/init.lua` | Line handling and dispatch |
| `src/engine/verbs/init.lua` | Builds the verb table from the verb modules |

## Functions

| Function | Result |
|----------|--------|
| `preprocess.split_commands(line)` | Splits on commas, semicolons, `then`, `and then`, outside double quotes |
| `preprocess.split_compound(part)` | Splits on `and` before a word in `data.KNOWN_VERBS` |
| `preprocess.natural_language(input)` | Runs the pipeline; returns `verb, noun`, or `nil, nil` if no stage changed the text |
| `preprocess.parse(input)` | First word is the verb, the rest is the noun; a leading `i ` is dropped |

`data.KNOWN_VERBS` is used for `and` splitting only and is separate from the handler table.

## Pipeline

`preprocess.pipeline` is an ordered list of functions, each taking text and returning text, plus an optional flag meaning the stage recognised the input.

| # | Stage | Effect | Example |
|---|-------|--------|---------|
| 1 | `normalize` | Trim, lowercase, strip trailing `?` | `LOOK?` → `look` |
| 2 | `strip_filler` | Tier 1 wording, adverbs, gerunds | `look at the bed more closely` → `look at the bed` |
| 3 | `strip_noun_modifiers` | `whole`, `entire`, `every`, `all of` | |
| 4 | `strip_decorative_prepositions` | Trailing phrases such as `on my head` | |
| 5 | `expand_idioms` | Table in `preprocess/data.lua` | `set down the candle` → `drop the candle` |
| 6 | `transform_questions` | Questions to commands | `is the door locked` → `examine the door` |
| 7 | `transform_look_patterns` | `look at`, `peek`, `check` | `look at the mirror` → `examine the mirror` |
| 8 | `transform_search_phrases` | `search`, `hunt`, `rummage`, `find`, `examine everything` | `examine everything` → `search around` |
| 9 | `transform_compound_actions` | Two-object and phrasal verbs | `use needle on cloak` → `sew cloak with needle` |
| 10 | `transform_movement` | Sleep, stairs, clock, return | `go to bed` → `sleep` |
| 11 | `strip_possessives` | `my`, `your` after the verb | |

A stage is added with `table.insert(preprocess.pipeline, position, stage)`. Setting `preprocess.debug = true` prints each change.

`src/engine/parser/idioms.lua` and `questions.lua` are not part of this pipeline and are used only by tests.

## Dispatch

For each command the loop:

1. Parses it with `natural_language`, falling back to `parse`. `what's this` and `what is that` become `examine` on the newest object (or `last_noun`) if it is still in reach, otherwise `look`.
2. Asks "What do you want to do with the X?" if the text only names an object.
3. Fills pronouns and missing nouns ([Tier 5](parser-tier-5-context.md)).
4. Moves second objects out of the noun:

   | Verbs | Word | Context field |
   |-------|------|---------------|
   | `open`, `pry`, `light`, `ignite`, `burn` | `with` | `tool_noun` |
   | `pour`, `spill`, `dump` | `into` | `pour_target` |
   | `wash` | `in` | `wash_target` |
   | `apply`, `treat` | `to` | `apply_target` |

5. Runs any prerequisite plan ([Tier 4](parser-tier-4-goap.md)).
6. Looks up `context.verbs[verb]`. If absent, it takes the closest verb by edit distance: at most 1 for words under 4 letters, otherwise 2. On a tie, a single harmless verb (such as `look`) wins; otherwise the player is asked about two or three choices. Articles are not corrected.
7. Calls `handler(context, noun)`, or passes the command to [Tier 3](parser-tier-3-compound.md).

Verb aliases are extra keys in the handler table that point to the same function.

## Tests

`test/parser/test-preprocess.lua`, `test/parser/pipeline/` and `test/parser/test-compound-commands.lua`.

## Related

- [Pipeline overview](parser-pipeline-overview.md)
- [Player input reference](parser-overview.md)
