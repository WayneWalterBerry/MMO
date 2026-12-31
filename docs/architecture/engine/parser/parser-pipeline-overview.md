# Parser Pipeline Overview

How a line of player input becomes a verb handler call. This describes the code as it is built; where it differs from older design documents, the code wins.

## 1. The six tiers

| Tier | Job | Code |
|------|-----|------|
| 1 | Remove polite and conversational wording | `src/engine/parser/politeness.lua` |
| 2 | Normalize input and dispatch a known verb | `src/engine/parser/preprocess.lua`, `preprocess/`, `src/engine/loop/init.lua` |
| 3 | Match unknown verbs against a phrase index | `src/engine/parser/init.lua`, `embedding_matcher.lua` |
| 4 | Plan prerequisite actions (GOAP) | `src/engine/parser/goal_planner.lua` |
| 5 | Remember recent context ("it", "go back") | `src/engine/parser/context.lua` |
| 6 | Resolve inexact object names | `src/engine/parser/fuzzy.lua` |

**The numbers name the tiers; they are not the order of execution.** Tier 1 runs first. Only Tier 3 is a fallback from Tier 2. Tier 4 runs *before* the verb handler, Tier 5 is consulted at several points, and Tier 6 runs *inside* the handler when it looks up an object.

No tier calls a language model at runtime.

## 2. Execution order

```
Input line
  │
  ▼
Strip trailing "?"
  │
Tier 1: politeness.strip(line)
  │
Line handling ── option numbers, split into commands
  │
  ▼  (for each command)
Tier 1: politeness.strip(command)
  │
Tier 2: preprocess ──► verb, noun
  │
  ├─ Bare object name, no verb? ──► "What do you want to do with the X?" (stop)
  │
Tier 5: pronoun or missing noun ──► last noun
  │
Tool / target extraction ("with", "into", "in", "to")
  │
Tier 4: goal_planner.plan() ──► run prerequisite steps, if any
  │
Is the verb known? (after typo correction)
  ├─ yes ──► verb handler ──► object lookup: Tier 5, exact match, Tier 6
  └─ no  ──► Tier 3: phrase match ──► verb handler, or "I'm not sure what you mean"
```

After all commands on the line, the loop ticks object state machines and other per-turn systems.

## 3. Line handling

`loop/init.lua` does this to the whole line:

1. Trailing question marks are removed.
2. [Tier 1](parser-tier-1-politeness.md) removes polite wording.
3. A bare number picks an entry if the `options` menu is open.
4. `preprocess.split_commands` splits on commas, semicolons and "then", except inside double quotes.
5. `preprocess.split_compound` splits on "and" only when the next word, after any polite wording, is a verb.
6. Tier 1 runs on each command, and a command that is only filler is dropped from a multi-command line.

| Input | Commands |
|-------|----------|
| `take key and unlock door` | `take key`, `unlock door` |
| `get candle and matchbox` | unchanged (`matchbox` is not a verb) |
| `open drawer, take matchbox then light candle` | `open drawer`, `take matchbox`, `light candle` |

A 2-second CPU limit covers each line, and more than 50 commands on one line are rejected.

## 4. Tier 1: politeness

`politeness.strip` removes greetings, requests, hedges and wishes from the start of a command, and words such as "please" or "thank you" from the end. It never changes quoted text and never returns an empty command.

| Input | Output |
|-------|--------|
| `may I look around` | `look around` |
| `hey, open the drawer` | `open the drawer` |
| `open the drawer, please` | `open the drawer` |

Phrases and guards: [parser-tier-1-politeness.md](parser-tier-1-politeness.md).

## 5. Tier 2: preprocessing and verb dispatch

`preprocess.natural_language(input)` runs an ordered table of string transforms, `preprocess.pipeline`:

1. Normalize (trim, lowercase)
2. Strip filler (preambles, politeness, adverbs, gerunds)
3. Strip noun modifiers ("the whole", "every")
4. Strip decorative prepositions ("on my head")
5. Expand idioms
6. Turn questions into commands
7. Rewrite "look at / for / around" and "check"
8. Rewrite search phrases
9. Rewrite compound actions ("use X on Y", "put on X")
10. Rewrite movement, sleep and clock phrases
11. Strip possessives

If no stage changes the text, `preprocess.parse` splits it into first word (verb) and the rest (noun).

| Input | Verb | Noun |
|-------|------|------|
| `could you please carefully open the drawer` | `open` | `the drawer` |
| `I want to take the candle` | `take` | `the candle` |
| `what am i holding` | `inventory` | |
| `put on the cloak` | `wear` | `the cloak` |

The verb is then looked up in `context.verbs`. If it is missing, the loop corrects typos by edit distance (see below). Articles are never corrected.

### Verb typos

The closest verbs are those within 1 edit for words under 4 letters, otherwise 2. One-letter shortcuts such as `n` are not candidates, and aliases that share a handler count as one.

| Closest verbs | Result | Example |
|---------------|--------|---------|
| One | It runs | `opn` → `open` |
| Several, exactly one of them `look`, `examine`, `feel`, `smell`, `listen`, `search`, `inventory` or `help` | That one runs | `lok` → `look` |
| Two or three otherwise | The player is asked, and nothing runs | `ligt` → "Did you mean 'lift' or 'light'?" |
| More than three | No correction; Tier 3 gets the command | |

E-rated worlds leave violent verbs out of the choices.

### Courtesy words alone

A command made only of polite wording (`please`, `thank you`, `could you`) gets "What would you like to do?" and runs nothing. Greetings such as `hello` open help.

### Bare object names

Before anything can guess a verb, the loop checks whether the typed words only name an object (`registry:names_object`). `matchbox` or `the mirror` gets "What do you want to do with the matchbox?", and the name is remembered for "it".

## 6. Tier 3: phrase matching

Runs only when the verb is still unknown. It receives the command **as Tier 1 left it**, without Tier 2's preprocessing, and matches it against the phrases in `src/assets/parser/embedding-index.json`. Despite the file's name, no vectors are compared at runtime. See [embedding-system.md](embedding-system.md) for how the index is built.

`matcher:match` works like this:

1. Tokenize and drop stop words.
2. Map synonyms to canonical verbs (`synonym_table.lua`), then correct verb typos.
3. **Stop if no token is a verb.** The matcher never invents one.
4. Keep at most 5 tokens, favouring known nouns.
5. Reject input that is only generic adjectives, or that starts with a word unknown to the game.
6. Collect phrases sharing a token, and require a noun match if the input has a noun.
7. Score with BM25 (`bm25_data.lua`), then re-rank the top 50: 70% BM25, 30% word similarity (`word_similarity.lua`).

`parser.fallback` calls the handler if the BM25 score is above the threshold (0.40) and the verb exists.

| Input | Result |
|-------|--------|
| `retrieve the candle` | `get candle` |
| `observe the mirror` | `examine mirror` |
| `frobnicate the candle` | no match (no verb) |

The noun passed to the handler comes from the **matched phrase**, not from the player's words.

## 7. Tier 4: goal planning

`goal_planner.plan(verb, noun, context)` returns preparatory steps, or `nil` when none are needed (the usual case). It plans when:

- the verb is `read` or `write` and there is no light,
- the target object declares `prerequisites` for the verb, or
- a transition from the target's current state for that verb has `requires_tool`.

The planner chains backwards from the missing tool to objects that provide it (`provides_tool`), for example opening a container to get a match before lighting a candle. `goal_planner.execute` then calls the normal verb handlers for each step. Depth is limited to 7 and a plan to 20 steps.

For a compound line ending in a command that has a plan, only that last command runs, because the plan covers the earlier ones.

Planning is driven by object metadata (Principle 8). The `options` verb also uses the planner.

## 8. Tier 5: context window

`context.lua` keeps short-lived, unsaved state: the last 5 objects touched, the last 5 search discoveries, and the previous room.

| Feature | Where it is used |
|---------|------------------|
| "it", "them", "that" → last noun | `loop/init.lua` |
| Missing noun → last noun (not for movement, senses and similar verbs) | `loop/init.lua` |
| "the thing I found" → last discovery | `loop/init.lua`, object lookup |
| "go back" → previous room | `verbs/movement.lua` |

## 9. Tier 6: fuzzy noun resolution

Verb handlers find objects through helpers in `verbs/helpers/search.lua`: context references first, then exact matching, then `fuzzy.resolve` over visible, held and worn objects.

| Kind | Example | Score |
|------|---------|-------|
| Exact name, keyword or id | | 10 |
| Material or size/weight plus part of a name | `wooden stand` | 5 |
| Part of a name | `bottle` | 4 |
| Typo | `nighstand`, `candel` | 3–4 |
| Material or size/weight alone | `wooden thing`, `the heavy one` | 2–3 |

The highest score wins. A tie asks "Which do you mean: A or B?". Words of 3 letters or fewer are never typo-corrected. Some searches set `ctx._exact_only` to skip this tier.

## 10. Known gaps

- **Tier 3 threshold.** `scoring_mode` is never set, so the Jaccard threshold (0.40) is applied to BM25 sums, which are often far higher. It rejects very little. The same omission leaves the context recency boost (`phase3` mode) off outside tests.
- **"again" does nothing.** `context.lua` implements command repeat and direction history, but the game loop never calls them.
- **Unused code.** `idioms.lua`, `questions.lua`, `fuzzy.correct_typo`, `fuzzy.score_with_context` and the `MIN_CONFIDENCE` / `AUTO_ACCEPT` constants are not used by the game.
- **Verb correction can pick an unrelated verb.** `gimme` runs `time`.
- **Planning misses deeply nested tools.** A match in a matchbox inside the nightstand drawer is not found.
- **BM25 data is behind the index.** `bm25_data.lua` was generated from 11,131 phrases; the index has 11,755. The generator it names, `scripts/add_missing_objects.py`, is not in the repository.
- **Web download.** The web build fetches the embedding vectors, which the Lua parser does not read.

## 11. Debugging and tests

```bash
lua src/main.lua --debug     # show Tier 3 matches and scores
lua src/main.lua --trace     # trace the whole pipeline to stderr
lua test/run-tests.lua       # includes test/parser/
```

## Related documents

- [embedding-system.md](embedding-system.md): the Tier 3 matcher and index
- [What the player can type](parser-overview.md)
- Tiers: [1](parser-tier-1-politeness.md), [2](parser-tier-2-basic.md), [3](parser-tier-3-compound.md), [4](parser-tier-4-goap.md), [5](parser-tier-5-context.md), [6](parser-tier-6-fuzzy.md)
- [Prime Directive architecture](../prime-directive-architecture.md)
- [Parser tiers design spec](../../../design/prime-directive-tiers.md): uses its own tier numbering
