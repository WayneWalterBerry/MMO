# Parser: What the Player Can Type

How typed text behaves in the game. For module-level detail see the [pipeline overview](parser-pipeline-overview.md).

## Simple commands

A command is a verb, optionally followed by a noun.

| Input | Runs |
|-------|------|
| `look` | `look` |
| `x chair` | `x` (an alias of `examine`) on `chair` |
| `take match` | `take` on `match` |

## Natural phrasing

| Input | Runs as |
|-------|---------|
| `could you please carefully open the drawer` | `open the drawer` |
| `may I look around` | `look around` |
| `I wonder if I can open the drawer` | `open the drawer` |
| `hey, open the drawer, please` | `open the drawer` |
| `I want to take the candle` | `take the candle` |
| `opening the drawer` | `open the drawer` |
| `what's in the drawer` | `examine drawer` |
| `where is the key` | `find key` |
| `what am i holding` | `inventory` |
| `where am i` | `look` |
| `look at the mirror` | `examine the mirror` |
| `rummage for matches` | `search match` |
| `set down the candle` | `drop the candle` |
| `put on the cloak` | `wear the cloak` |
| `use needle on cloak` | `sew cloak with needle` |
| `go to bed` | `sleep` |
| `climb down the stairs` | `down` |

## Several commands on one line

- Commas, semicolons, `then` and `and then` separate commands. Text in double quotes is not split.
- `and` separates commands only when a verb follows: `take key and unlock door` is two commands, `get candle and matchbox` is one.
- Commands run in order. A running search finishes before the next command.
- If the last command can plan its own preparation, only that command runs.
- A part starting with `if`, `when`, `unless`, `once`, `after you` or `in case` is dropped, along with everything after it, and the game says so.
- A line may hold at most 50 commands and has a 2-second processing limit.

## Pronouns and missing nouns

- `it`, `them`, `that`, `this`, `those` and `the same` refer to the last noun.
- `the thing I found` refers to the last search discovery.
- A verb typed without a noun may reuse the last noun. Movement, sense verbs, `examine`, `drop` and commands such as `inventory` and `help` do not.
- `go back` returns to the previous room.

## Object names alone

Typing only an object's name, such as `matchbox` or `the mirror`, asks "What do you want to do with the matchbox?". A following `it` refers to that object.

## Preparation steps

If a command needs a tool, or light for reading and writing, the game may perform the preparatory steps first, announced with "You'll need to prepare first...". See [Tier 4](parser-tier-4-goap.md).

## Mistakes and unknown words

| Situation | Behaviour |
|-----------|-----------|
| Misspelled verb (`feal`) | Replaced by the closest verb (`feel`) |
| Misspelled object (`nighstand`) | Matched to a visible object |
| Vague object (`wooden thing`) | Matched by material, size or weight |
| Several equal matches | "Which do you mean: A or B?" |
| Unknown verb (`retrieve the candle`) | Matched against known phrases (`get candle`) |
| No match | "I'm not sure what you mean. Try 'help'..." |

Verb correction uses spelling only, so an unrelated word can be replaced: `gimme` runs `time`.

## Other input

- Trailing question marks are ignored.
- After `options`, typing a listed number runs that option.
- A bare number at other times suggests `type <number>`.
- Greetings and frustration phrases such as `hello` or `I'm stuck` run `help`.
- In E-rated worlds, violent verbs are refused, along with their aliases and unknown words that match them.

## The tiers

| Tier | Job |
|------|-----|
| [1](parser-tier-1-politeness.md) | Remove polite and conversational wording |
| [2](parser-tier-2-basic.md) | Normalize input and dispatch known verbs |
| [3](parser-tier-3-compound.md) | Match unknown verbs against known phrases |
| [4](parser-tier-4-goap.md) | Plan prerequisite actions |
| [5](parser-tier-5-context.md) | Remember recent context |
| [6](parser-tier-6-fuzzy.md) | Resolve inexact object names |

The numbers are names, not the order of execution. No tier calls a language model.
