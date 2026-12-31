# Parser Plans Moved from Architecture Docs

Original wording, copied from `HEAD`.

# Source: docs/architecture/engine/parser/hang-root-cause-analysis.md

## Recommendations for Phase 5 Pipeline Refactor

1. **Table-driven verb synonym map.** Instead of adding a new `gsub` pattern for every synonym, maintain a `VERB_SYNONYMS` table at the top of `preprocess.lua`:
   ```lua
   local SYNONYMS = {
       rummage = "search", scour = "search", hunt = "search",
       check = "examine", inspect = "examine", study = "examine",
       grab = "take", snatch = "take", pick = "take",
   }
   ```
   Check this table FIRST in `natural_language()`, before any pattern matching.

2. **Composable pipeline stages.** As described in `prime-directive-roadmap.md` section 6, refactor the Tier 1→2→3 cascade into explicit pipeline stages:
   - Stage 1: Politeness/adverb stripping (pure)
   - Stage 2: Preamble removal (pure, no recursion — use iterative loop)
   - Stage 3: Synonym table lookup (pure)
   - Stage 4: Compound phrase patterns (pure)
   - Stage 5: Basic parse (first-word split)
   - Stage 6: Tier 2 embedding fallback (if no handler found)
   - Stage 7: Tier 3 GOAP planning (if prerequisites exist)

3. **Eliminate `natural_language` recursion entirely.** The preamble stripping at line 119 can be rewritten as an iterative loop that strips one preamble prefix per iteration, then falls through to the pattern matching section. This removes the recursion from the only function that had it.

4. **Containment invariant enforcement.** Add a validation pass at load time that verifies no circular containment exists in the object graph. This catches data bugs at startup rather than at runtime.

5. **Visited sets as standard pattern.** Any future recursive walk over game objects should use visited sets by default. Document this in the engine coding standards.

# Source: docs/architecture/engine/parser/parser-pipeline-overview.md

## 10. Known gaps

- **Tier 3 threshold.** `scoring_mode` is never set, so the Jaccard threshold (0.40) is applied to BM25 sums, which are often far higher. It rejects very little. The same omission leaves the context recency boost (`phase3` mode) off outside tests.
- **"again" does nothing.** `context.lua` implements command repeat and direction history, but the game loop never calls them.
- **Unused code.** `idioms.lua`, `questions.lua`, `fuzzy.correct_typo`, `fuzzy.score_with_context` and the `MIN_CONFIDENCE` / `AUTO_ACCEPT` constants are not used by the game.
- **Verb correction can pick an unrelated verb.** `gimme` runs `time`.
- **Planning misses deeply nested tools.** A match in a matchbox inside the nightstand drawer is not found.
- **BM25 data is behind the index.** `bm25_data.lua` was generated from 11,131 phrases; the index has 11,755. The generator it names, `scripts/add_missing_objects.py`, is not in the repository.
- **Web download.** The web build fetches the embedding vectors, which the Lua parser does not read.

# Source: docs/architecture/engine/parser/embedding-system.md

The committed index cannot currently be reproduced with these scripts:

- `generate_parser_data.py` reads `src/meta/objects` and `src/meta/world`. Object and room files are under `src/meta/worlds/`, so it produces no pairs.
- `training-pairs.csv` has 4,579 rows; the index has 11,755 phrases. Running the build script replaces the index with a smaller one.
- `bm25_data.lua` was generated from 11,131 phrases. Its header names `scripts/add_missing_objects.py`, which is not in the repository.
