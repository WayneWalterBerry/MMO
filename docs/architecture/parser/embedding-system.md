# Embedding Matcher (Tier 2)

The embedding matcher turns input with an unknown verb into a `verb noun` pair by comparing it with a list of known phrases. It runs in pure Lua and compares words, not vectors, despite its name.

For where it sits in the parser, see the [pipeline overview](parser-pipeline-overview.md) and [Tier 2](../engine/parser-tier-2-compound.md).

## Runtime files

| File | Contents |
|------|----------|
| `src/engine/parser/init.lua` | Loads the matcher, applies the score threshold, calls the verb handler |
| `src/engine/parser/embedding_matcher.lua` | Matching |
| `src/engine/parser/bm25_data.lua` | IDF values and average phrase length |
| `src/engine/parser/synonym_table.lua` | Player words mapped to canonical verbs |
| `src/engine/parser/word_similarity.lua` | Sparse word-to-word similarity table (about 200 words) |
| `src/engine/parser/json.lua` | JSON decoder |
| `src/assets/parser/embedding-index.json` | Phrase index |

## Phrase index

`embedding-index.json` is about 934 KB and holds 11,755 phrases covering 63 verbs and 120 nouns.

```json
{
  "model": "TaylorAI/gte-tiny",
  "note": "...",
  "phrases": [
    { "id": 1, "text": "...", "verb": "take", "noun": "candle" }
  ]
}
```

## Matching

`matcher.new(index_path, debug)` loads the index and builds an inverted index from tokens to phrases. `matcher:match(text)` returns `verb, noun, score, phrase`.

1. "what is X" becomes "examine X".
2. **Tokenize:** lowercase, strip punctuation and stop words, remove duplicates.
3. **Synonyms:** replace words with their canonical verbs.
4. **Verb typos:** correct by edit distance. Words known to the index are left alone. Words of 3 letters or fewer are not corrected, 4–5 letters allow distance 1, and 6 or more allow distance 2.
5. **Verb check:** input with no verb returns no match.
6. **Truncate** to 5 tokens, keeping known nouns first, then the rarest words.
7. **Reject** input made only of generic adjectives, or of two or more tokens starting with an unknown word.
8. **Candidates:** phrases that share a token with the input. If the input names a noun, candidates must match it.
9. **Score** with BM25 (`k1 = 1.2`, `b = 0.5`), plus 0.5 for an exact noun match.
10. **Re-rank** the top 50: 70% BM25 and 30% MaxSim word similarity.
11. **Tie-break:** exact noun first, then the base-state object (no `-lit`, `-open`, `-broken` or `-closed` suffix).

The returned score is the raw BM25 score. The returned noun is the matched phrase's noun.

If `bm25_data.lua` cannot be loaded, the matcher uses Jaccard token overlap instead.

A further mode, `phase3`, adds a context recency bonus of 0.1 per step. The game does not enable it.

## Threshold

`parser.fallback` accepts a match when its score is above the instance threshold and the verb has a handler. The threshold in the running game is 0.40.

| Constant in `init.lua` | Value | Selected when `scoring_mode` is |
|------------------------|-------|--------------------------------|
| `THRESHOLD_JACCARD` | 0.40 | unset (the running game) |
| `THRESHOLD_BM25` | 3.00 | `bm25` |
| `THRESHOLD_HYBRID` | 0.20 | `maxsim`, `softcosine`, `phase3` |

## Building the index

| Script | Input | Output |
|--------|-------|--------|
| `scripts/generate_parser_data.py` | Object, room and verb sources | Training pairs CSV (`--mode local` or `llm`) |
| `scripts/build_embedding_index.py` | `data/parser/training-pairs.csv` | Index JSON and `.json.gz`; vectors are left out unless `--no-slim` is given |

The committed index cannot currently be reproduced with these scripts:

- `generate_parser_data.py` reads `src/meta/objects` and `src/meta/world`. Object and room files are under `src/meta/worlds/`, so it produces no pairs.
- `training-pairs.csv` has 4,579 rows; the index has 11,755 phrases. Running the build script replaces the index with a smaller one.
- `bm25_data.lua` was generated from 11,131 phrases. Its header names `scripts/add_missing_objects.py`, which is not in the repository.

## Other index files

| File | Contents |
|------|----------|
| `src/assets/parser/embedding-index.json.gz` | 4,337 phrases with 384-dimension vectors |
| `resources/archive/embedding-index-full.json` | The same number of phrases, uncompressed, with vectors |

The Lua parser reads neither file.

## Web build

- `web/build-engine.ps1` and `web/build-bundle.ps1` keep only `id`, `text`, `verb` and `noun` for each phrase.
- `web/build-engine.ps1` puts the index in the engine bundle's virtual file system at `src/assets/parser/embedding-index.json`.
- `web/game-adapter.lua` redirects `io.open` to that file system and initializes the parser at startup.
- The build also extracts the archived vectors into `embedding-vectors.json.gz`, which `bootstrapper.js` downloads and caches. Lua does not read them.

## Debugging and tests

```bash
lua src/main.lua --debug   # Tier 2 matches, scores and phrases
lua src/main.lua --trace   # entry and exit of every match
lua test/run-tests.lua     # all tests
lua test/parser/bench-tier2-benchmark.lua
lua test/parser/bench-inverted-index.lua
```

Matcher tests are in `test/parser/`, including `test-bm25-deep.lua`, `test-bm25f-disambiguation.lua`, `test-context-boost.lua`, `test-issue-174-embedding-overhaul.lua` and `test-bare-object-name.lua`.
