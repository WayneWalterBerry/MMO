# Web Build Pipeline

Two PowerShell scripts turn the source tree into a static site in `web/dist/`:

| Script | Input | Output |
|--------|-------|--------|
| `web/build-engine.ps1` | `src/engine/`, `src/assets/` | `engine.lua`, `engine.lua.gz`, `embedding-vectors.json.gz` |
| `web/build-meta.ps1` | `src/meta/`, `assets/sounds/` | `meta/`, `sounds/` |

Engine code and content are built separately because they are delivered differently: the engine as one compressed download, content file by file on demand ([JIT loader](jit-loader.md)). `web/build-bundle.ps1`, which packs everything into one JavaScript file, is the older single-bundle build and is not used by deployment.

## `build-engine.ps1`

1. Wraps every `.lua` file under `src/engine/` in a `package.preload` entry. The module name comes from the path, with a trailing `.init` dropped (`engine/fsm/init.lua` → `engine.fsm`):

   ```lua
   package.preload["engine.fsm"] = function()
       -- contents of src/engine/fsm/init.lua
   end
   ```

2. Embeds `.lua` and `.json` assets as strings in `_G.__VFS`, keyed by repo-relative path, so `io.open` works in the browser.
3. Embeds a copy of `parser/embedding-index.json` reduced to `id`, `text`, `verb` and `noun`.
4. If `resources/archive/embedding-index-full.json` exists, `extract-vectors.py` writes the vectors to `embedding-vectors.json.gz` for lazy loading.
5. Writes `engine.lua` (kept for debugging) and gzips it to `engine.lua.gz`.
6. Stamps build information into `web/bootstrapper.js` and `web/index.html` (see [versioning](versioning.md)).

`src/meta/` and `src/main.lua` (the CLI entry point) are not part of the bundle.

## `build-meta.ps1`

The script clears `dist/meta/` first, so deleted content cannot linger, then collects every world under `src/meta/worlds/`:

| Source | Destination |
|--------|-------------|
| `worlds/{w}/objects/`, `creatures/` | `meta/objects/{guid}.lua`, `meta/creatures/{guid}.lua` |
| `worlds/{w}/rooms/`, `injuries/` | `meta/rooms/`, `meta/injuries/` (merged across worlds) |
| `worlds/{w}/levels/`, `world.lua` | `meta/worlds/{w}/levels/`, `meta/worlds/{w}/world.lua` |
| `worlds/manor/levels/` | also `meta/levels/`, the default level path |
| `templates/`, `materials/` | `meta/templates/`, `meta/materials/` |

It also writes:

- `meta/worlds/{w}/object-ids.lua`: an id → GUID map of that world's objects and creatures.
- `meta/_index.lua`: a manifest of rooms, injuries, levels, templates, materials and worlds.
- `sounds/`: the `.opus` files, keeping their category folders.

Finally it stamps build information into `web/game-adapter.lua` (skipped with `-SkipStamp`, used by tests).

### Why objects are renamed by GUID

Room files refer to objects by `type_id`, which is the object's GUID. Naming each file by GUID lets the loader build the URL directly, with no lookup:

```lua
{ id = "matchbox", type_id = "{41eb8a2f-972f-4245-a1fb-bbfdcaad4868}" }
-- → meta/objects/41eb8a2f-972f-4245-a1fb-bbfdcaad4868.lua
```

A file without a GUID is skipped with a warning. Rooms keep their filenames because exits and levels refer to them by room id.

Because rooms and injuries share one folder across worlds, their filenames must be unique between worlds.

## Deployment

`.github/workflows/deploy.yml` runs on pushes to `main`: it runs the test shards, runs both build scripts, copies `web/dist/` and the stamped `index.html`, `bootstrapper.js` and `game-adapter.lua` into `play/` in the GitHub Pages repository, then commits and pushes there. The live game is served from `https://waynewalterberry.github.io/play/`.

`web/deploy.ps1` performs the same build and copy from a local machine, replacing `play/` entirely.
