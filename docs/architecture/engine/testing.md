# Test Architecture

Tests are pure Lua with no external dependencies, so they run anywhere the engine runs. They gate deployment.

## Layout

```
test/
├── run-tests.lua            test runner
├── run-before-deploy.ps1    pre-deploy gate
├── parser/
│   └── test-helpers.lua     the test framework
└── <area>/                  verbs, inventory, search, fsm, creatures, rooms, ...
    └── test-*.lua
```

Test directories are organized by area of behavior. The runner scans an explicit list of them, so a new directory has to be added to that list.

## Running

From the repository root:

```bash
lua test/run-tests.lua                        # everything
lua test/parser/test-preprocess.lua           # one file
lua test/run-tests.lua --shard creatures      # one group of directories
lua test/run-tests.lua --changed              # areas affected by the git diff
lua test/run-tests.lua --verbose              # show every PASS and FAIL line
lua test/run-tests.lua --bench                # include bench-*.lua files
```

Shards (`parser`, `verbs`, `creatures`, `rooms`, `search`, `other`) let CI run groups in parallel.

## How a Test File Works

Each `test-*.lua` file is a standalone script that the runner executes as a subprocess. Isolation is the point: module state and globals cannot leak between files. A file exits `0` when everything passes and `1` otherwise.

```lua
local script_dir = arg[0]:match("(.+)[/\\][^/\\]+$") or "."
package.path = script_dir .. "/../../src/?.lua;"
             .. script_dir .. "/../../src/?/init.lua;"
             .. script_dir .. "/../parser/?.lua;"
             .. package.path

local h = require("test-helpers")

h.suite("Section name")
h.test("description", function()
    h.assert_eq(expected, actual, "message")
end)

os.exit(h.summary() > 0 and 1 or 0)
```

| Function | Purpose |
|----------|---------|
| `suite(name)` | Section header |
| `test(name, fn)` | Run `fn` under `pcall`; report pass or fail |
| `assert_eq(expected, actual, msg)` | Strict equality |
| `assert_truthy(val, msg)` | Not `nil` or `false` |
| `assert_nil(val, msg)` | Is `nil` |
| `assert_no_error(fn, msg)` | `fn` does not throw |
| `summary()` | Print results; return the failure count |
| `reset()` | Clear counters |

## Testing Verbs

Verb tests build a minimal world and call handlers directly. The context needs at least a registry, a `current_room`, a `player` (hands, worn, skills) and the game clock fields (`game_start_time`, `time_offset`):

```lua
local handlers = require("engine.verbs").create()
handlers["open"](ctx, "wardrobe")
```

For end-to-end runs of the game itself, use `--headless`, which disables the TUI and prompts and ends each response with `---END---`.

## Pre-Deploy Gate

`test/run-before-deploy.ps1`:

1. Runs the mutation edge check (`scripts/mutation-edge-check.lua`); informational only.
2. Runs the whole test suite; any failure blocks the deploy.
3. Builds the web engine with `web/build-engine.ps1`.
