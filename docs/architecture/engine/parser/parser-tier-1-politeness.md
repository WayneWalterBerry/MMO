# Parser Tier 1: Politeness

Tier 1 removes conversational wording from the start and end of a command, so every later tier sees only the command itself.

| Input | Output |
|-------|--------|
| `could you open the drawer` | `open the drawer` |
| `may I look around` | `look around` |
| `open the drawer, please` | `open the drawer` |
| `hey, I wonder if I can open the drawer` | `open the drawer` |

It does not choose a verb, resolve a noun or change game state.

## Position

Tier 1 runs on the raw line, before any other tier reads the words.

```
Input line
  │
  ▼
Strip trailing "?"
  │
Tier 1: politeness.strip(line)        ◄── whole line
  │
Option numbers, help phrases
  │
split_commands, split_compound
  │
  ▼  (for each command)
Tier 1: politeness.strip(command)     ◄── each command
  │
Bare object name check, Tier 2 and later
```

| Pass | Catches |
|------|---------|
| Whole line | `open the drawer, please`, before the comma makes `please` a command of its own |
| Each command | `open the drawer then please take the match` |

Later code that depends on clean input:

- `split_commands`, which splits on commas
- The bare object name check in `loop/init.lua`, which reads the typed words
- [Tier 3](parser-tier-3-compound.md), which receives the command without Tier 2's preprocessing

## Interface

Module: `src/engine/parser/politeness.lua`. Its functions are pure and have no dependencies.

```lua
local politeness = require("engine.parser.politeness")

local text, changed = politeness.strip("could you open the drawer please")
-- text    = "open the drawer"
-- changed = true
```

| Function | Result |
|----------|--------|
| `strip(input)` | The command and whether anything was removed. Ignores case when matching, keeps the case of the rest, and repeats until nothing more can be removed |
| `strip_politeness(text)` | Removes one leading softener, request, permission phrase or hedge |
| `strip_preambles(text)` | Removes one leading wish |
| `is_filler(command)` | True when the command is nothing but phrases from these lists |
| `is_negated(command)` | True when the command says what not to do |
| `split_negations(line)` | Puts a comma where `but` or `and` leads into a negated command |

## Phrases

### Start of a command

| Group | Phrases |
|-------|---------|
| Greeting before a command | `hey`, `hi`, `hello`, each optionally followed by `there`; `ok`, `okay`, `yo` |
| Softeners | `please`, `kindly`, `maybe`, `perhaps` |
| Requests | `can you`, `could you`, `would you`, `would you mind`, `will you`, and each with `u` |
| Permission | `can I`, `could I`, `may I`, `should I`, `is it possible to` |
| Hedges | `let me`, `lemme`, `try to`, `attempt to`, `maybe I should`, `I think I'll`, `I wonder if I can` |
| Wishes | `I want to`, `I need to`, `I'd like to`, `I would like to`, `I'll`, `I want`, `I need`, `I wanna`, `I gotta`, `I'm gonna`, `wanna`, `gotta`, `gonna` |
| Wishes to know | `I want to know`, `I need to know`, `I'd like to know`, `I would like to know` |

Longer phrases are matched first. A comma or `!` may follow the phrase.

### End of a command

`please`, `thanks`, `thank you`, `for me`, `if you would`, with or without a comma before them.

## Negation

A command that says what not to do runs nothing and gets "Okay, you hold off."

| Input | Behaviour |
|-------|-----------|
| `don't open the drawer` | Nothing runs |
| `don't take the match and light the candle` | Nothing runs: the line ends at the negated command |
| `open the drawer, but don't take the match` | The drawer opens; the rest is declined |
| `don't know what to do` | Help, not a refusal |

A command is negated when it starts with `don't`, `dont`, `do not` or `never` once polite wording is removed. The loop checks this before the GOAP shortcut for compound commands, which keeps only the last command.

## Guards

| Rule | Left unchanged |
|------|----------------|
| Only the start and end of a command are touched | A phrase in the middle |
| Phrases match whole words | `hide the key` |
| Text inside double quotes is never changed | `write "thank you" on the paper` |
| The result is never empty | `hello`, `hey there`, `thanks` |
| `say`, `write`, `type` and `inscribe` keep a lone end phrase | `write please` |
| Bare `try` is not a hedge | `try on the cloak` |
| `for me` needs two or more words before it | `search for me` |
| `can I find …` belongs to Tier 2, which turns it into a search | `can I find a candle` |
| Questions belong to Tier 2 | `what can I do`, `where am I`, `do I have a key` |

## Use elsewhere

| Where | Behaviour |
|-------|-----------|
| `loop/init.lua` | A command on a multi-command line that is only filler is dropped: `open the drawer, please, then take the match`. A line that is only filler gets "What would you like to do?" |
| `preprocess.split_compound` | Looks past polite wording for the verb after `and`: `open the drawer and please take the match` |
| Tier 2 `strip_filler` | Calls `strip` inside its loop, with adverbs and gerunds: `carefully could you open the drawer` |
| `preprocess.stages` | Exports `strip_politeness` and `strip_preambles` |
| Bug report transcript | Records a single command as the player typed it |

## Tests

| File | Covers |
|------|--------|
| `test/parser/test-politeness.lua` | Phrases, guards and the game loop |
| `test/parser/test-verb-typo.lua` | Courtesy words alone and tied verb typos |
| `test/parser/pipeline/test-strip-filler.lua` | The preprocessing stages that use this module |

## Related

- [Pipeline overview](parser-pipeline-overview.md)
- [Tier 2](parser-tier-2-basic.md)
