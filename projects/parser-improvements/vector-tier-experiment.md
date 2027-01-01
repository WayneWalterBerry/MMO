# Experiment: Vector Tier

**Status:** Not started. Gated on the condition below.
**Question:** Would a parser tier that compares meaning (embedding vectors) understand enough extra phrasing to justify its download?

## Condition

Do these in order. Stop when the remaining gap is too small to matter.

1. Fix what rules can fix.
2. Collect the phrases that still fail, ideally from real players, including the audience for Wyatt's World.
3. Run those phrases through GTE-tiny offline and count how many it gets right, and how many it gets confidently wrong.
4. Try adding what step 3 finds to the synonym tables and phrase index.
5. Add a browser tier only if a large gap remains.

## Constraints if built

- Runs last, after every existing tier has failed.
- Loads lazily, so the game is playable without it.
- Asks "Did you mean …?" before acting.

## What exists

- Phrase vectors in `resources/archive/embedding-index-full.json`. They are stale: 4,337 phrases, against 11,755 in the index the parser uses.
- No word vectors. `word_similarity.lua` was built by hand.
- No encoder. Comparing a player's input needs the model in the browser, roughly 17 MB or more quantized ([research](../../resources/research/architecture/embedding-vector-research.md)).
- The web build no longer downloads the vectors (#523).
- Do not run `scripts/build_embedding_index.py` before #585 is fixed.

## Starting point

On the 200-case benchmark (`test/parser/bench-tier2-benchmark.lua`, matcher alone), 31 cases failed. In the game itself, 13 of those got a sensible answer, 5 were casual lead-ins (#583), 2 were negations (#584), 3 got the help screen and 8 failed in other ways.

## Related goal: a dedicated AI client

One purpose of this project is to write an AI client, or harness, that targets this game. That goal stands whether or not the vector tier is ever built, and is not gated on the condition above.

- GTE-tiny only compares text. A client that holds a dialog needs a model that generates it.
- The game already has a machine-friendly interface: `lua src/main.lua --headless`, with `---END---` after each response.
