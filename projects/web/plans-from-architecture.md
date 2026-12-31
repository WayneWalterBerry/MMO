# Web Plans Moved from Architecture Docs

Plans, unbuilt designs, checklists and open questions removed from `docs/architecture/web/`, in their original wording. Each top-level heading is the source path. Code samples are design sketches, not current code.

---

# docs/architecture/web/bootstrapper.md

### Step 3: Decompress

#### Fallback for Older Browsers

If `DecompressionStream` is not available, fall back to a small JS decompression library (e.g., [fflate](https://github.com/101arrowz/fflate) at ~3KB minified):

```javascript
async function decompress(compressedBuffer) {
    if (typeof DecompressionStream !== 'undefined') {
        return decompressNative(compressedBuffer);
    }
    // Fallback: use fflate (bundled inline in bootstrapper.js)
    const decompressed = fflate.decompressSync(new Uint8Array(compressedBuffer));
    return new TextDecoder().decode(decompressed);
}
```

`DecompressionStream` is supported in Chrome 80+, Firefox 113+, Safari 16.4+, Edge 80+. The fallback handles the long tail.

## Size Budget

| Component | Size |
|-----------|------|
| Core bootstrapper logic | ~2KB |
| DecompressionStream wrapper | ~1KB |
| fflate fallback (optional) | ~3KB |
| Status message UI | ~0.5KB |
| **Total** | **~5-7KB** |

This is intentionally tiny. The bootstrapper should load and execute in under 50ms on any connection.

## Implementation Notes for Smithers

1. **Start with the happy path** — get fetch → decompress → Fengari load working first. Add fallbacks and error handling second.
2. **Test decompression separately** — compress a small Lua file with gzip, verify round-trip through DecompressionStream.
3. **The bootstrapper replaces `game-bundle.js`** — don't try to make them coexist. Remove the old `<script src="game-bundle.js">` tag.
4. **Status messages are critical UX** — without them, the player stares at a blank screen for 1-2 seconds. Wire them up early.
5. **The adapter fetch can happen in parallel** with engine decompression — use `Promise.all()` if desired, but sequential is fine for V1.

---

# docs/architecture/web/build-pipeline.md

## GUID Validation

Both scripts should validate GUID format on all meta files:

**Format:** Windows-style GUID (UUID v4): `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`  
**Pattern:** `[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}`

| Meta Type | GUID Required? | Action on Missing GUID |
|-----------|---------------|----------------------|
| Objects | YES | WARN and skip (object won't be loadable) |
| Rooms | YES | WARN (room still copied by room-id) |
| Levels | YES | WARN (level still copied by filename) |
| Templates | YES | WARN (template still copied by name) |

Every meta entity MUST have a `guid` field. This is already the case for all existing files. The build script validates this as a safety net.

## Migration from build-bundle.ps1

`build-bundle.ps1` can be kept temporarily for comparison testing but should be removed once the three-layer system is validated.

## Implementation Notes for Smithers

1. **Start with build-engine.ps1** — the existing `build-bundle.ps1` has the file-walking and module-wrapping logic. Fork it, strip the meta files, output Lua instead of JS, add gzip compression.

2. **build-meta.ps1 is simple** — it's mostly `Copy-Item` with GUID extraction for objects. The tricky part is the GUID regex — test it against all object files to make sure none are missed.

3. **Test the compressed bundle locally** — decompress `engine.lua.gz` manually and verify it's valid Lua before wiring up the bootstrapper.

4. **Room paths** — source and URL paths both use `rooms/`. Make sure the JIT loader uses `/play/meta/rooms/`.

5. **Clean builds** — always clear `web/dist/meta/` before running `build-meta.ps1`. Stale files from deleted objects will break the game.

---

# docs/architecture/web/jit-loader.md

## Layer 3: JIT Loader (Lua, Inside Fengari)

**Module:** `src/engine/loader/web.lua`

A Lua module that runs inside Fengari after the engine is loaded. It fetches individual meta files (objects, rooms, levels, templates) on demand as the player explores.

### Module Structure

```
src/engine/loader/
├── init.lua       -- existing: load_source(), resolve_template(), resolve_instance()
└── web.lua        -- NEW: fetch_room(), fetch_level(), fetch_object(), fetch_template()
```

The web loader wraps the existing loader — it does NOT replace it. CLI mode continues to use `require()` / `io.open` unchanged.

### API

```lua
local web_loader = require("engine.loader.web")

-- Initialize with base URL and reference to core loader
web_loader.init({
    base_url = "/play/meta",
    loader = require("engine.loader"),
})

-- Fetch individual meta files (async, yields coroutine)
web_loader.fetch_object(guid, callback)     -- e.g., guid = "41eb8a2f-..."
web_loader.fetch_room(room_id, callback)    -- e.g., room_id = "cellar"
web_loader.fetch_level(level_num, callback) -- e.g., level_num = 1
web_loader.fetch_template(name, callback)   -- e.g., name = "small-item"

-- Synchronous cache check (returns nil if not yet fetched)
web_loader.get_cached_object(guid)
web_loader.get_cached_room(room_id)

-- Bulk fetch (for room entry — fetches room + all its objects)
web_loader.fetch_room_bundle(room_id, callback)
```

### Status Messages (from Lua)

Once the JIT loader takes over, it shows its own status messages (light gray, same style as the bootstrapper):

```
Loading Level 1...
Loading Room: Bedroom...
Loading Object: Matchbox...
Loading Object: Candle...
Ready.
```

These messages come from Lua code running inside Fengari, using the same display output mechanism as the game itself.

### Callback Pattern

Browser HTTP is inherently async. The web loader uses a callback pattern that integrates with the existing coroutine architecture:

```lua
web_loader.fetch_room("cellar", function(room_data, err)
    if err then
        -- handle error (see Error Handling below)
        return
    end
    -- room_data is the parsed Lua table, ready for use
end)
```

`fetch_room_bundle()` is the primary call site. It:
1. Fetches the room `.lua` file
2. Reads the `instances` table to discover which object GUIDs are needed
3. Checks the cache — skips objects already loaded
4. Fetches missing objects in parallel
5. Calls back when everything is ready

### Caching

Once fetched, meta files stay in memory for the session. No re-fetch.

```lua
local cache = {
    objects   = {},  -- keyed by GUID
    rooms     = {},  -- keyed by room id
    levels    = {},  -- keyed by level number
    templates = {},  -- keyed by template name
}
```

**Cache policy:** Write-once, read-many. Objects are never evicted during a session. For Level 1 (~7 rooms, ~80 objects), peak memory is well under 1MB of parsed Lua tables.

## HTTP Cache Strategy

### Cache API

The loader exposes this interface for managing the cache:

```lua
web_loader.fetch(type, id)        -- fetch with conditional headers, returns content
                                  -- checks memory cache first
                                  -- sends If-None-Match/If-Modified-Since on HTTP request
                                  -- uses cached version on 304

web_loader.invalidate(type, id)   -- force re-fetch on next access
                                  -- clears stored headers, triggers full fetch
                                  -- use if metadata schema changes mid-session

web_loader.clear()                -- clear entire cache
                                  -- used when engine version changes (see Versioning)
```

### Versioning Integration

The loader integrates with the engine version system (`versions.json`):

**Same version:** Trust HTTP cache headers
- Store and check ETags/Last-Modified across browser sessions (if persistent storage is added later)
- Revisits rely on conditional fetches
- Changes between deploys are detected automatically by the server (ETag changes)

**Version mismatch:** Clear all cached meta
- If the engine version from `versions.json` changes, call `web_loader.clear()`
- Forces a full re-fetch of all meta files (assume everything may have changed)
- New ETag/Last-Modified headers stored for the new version

### Browser Session vs. Persistent Storage

**Current (V1): In-memory cache only**
- Cache persists only during the current browser tab session
- Page reload clears the cache
- Conditional fetches save bandwidth within a session

**Future (V2): Service Worker + persistent IndexedDB**
- Service Worker caches fetched files across page reloads
- `If-None-Match` headers catch changes pushed by new deploys
- Provides offline capability and near-instant revisits
- No work needed now — layer 3 design supports this upgrade path

## Complete Loading Sequence

**Target:** <2 seconds from page load to "Ready." on broadband.

Cached rooms load instantly. First visits: ~200-500ms with loading messages.

## Error Handling

### Fetch Failures

| Scenario | Behavior |
|----------|----------|
| Network timeout | Retry once after 2 seconds. If second attempt fails, show error in game output. |
| 404 (file not found) | Log to console. Show "Something went wrong" in game output. Do NOT retry. |
| Parse error (bad Lua) | Log full error to console. Show "Something went wrong loading [room/object]" in game output. |
| Template not found | Fatal — templates load at init. If missing, game cannot start. Show error on loading screen. |
| Engine bundle fetch fails | Fatal — bootstrapper shows error. Game cannot start without the engine. |
| Decompression fails | Fatal — bootstrapper falls back to uncompressed fetch if available, else shows error. |

### Graceful Degradation

If a single object fails to load, the room still loads — that object is simply absent. The player can continue playing.

```lua
for _, guid in ipairs(needed_guids) do
    web_loader.fetch_object(guid, function(obj, err)
        if err then
            console_warn("Failed to load object " .. guid .. ": " .. err)
        else
            cache.objects[guid] = obj
        end
        check_all_done()
    end)
end
```

## Implementation Order

For Smithers to implement:

1. **`web/build-engine.ps1`** — bundle `src/engine/` + `src/assets/` into `engine.lua`, compress to `engine.lua.gz`
2. **`web/build-meta.ps1`** — copy meta files to static file tree (objects renamed by GUID)
3. **`bootstrapper.js`** — the JavaScript bootstrapper (fetch, decompress, load into Fengari)
4. **`src/engine/loader/web.lua`** — the JIT loader module (fetch, cache, parallel loading)
5. **Adapter refactor** — modify `game-adapter.lua` boot sequence for three-layer flow
6. **Room transition hook** — wire `fetch_room_bundle()` into the movement verb flow
7. **`index.html` update** — replace `game-bundle.js` script tag with `bootstrapper.js`
8. **Test** — verify a full play-through of Level 1 with three-layer delivery

Steps 1-3 can be done in parallel. Steps 4-6 are sequential. Step 7 is independent. Step 8 validates the whole chain.

## Open Questions

1. **Pre-fetching adjacent rooms** — Should the loader speculatively fetch rooms connected by exits? **Recommendation:** Not for V1. Room fetches are fast enough (<500ms).

2. **Service Worker caching** — A service worker could cache fetched `.lua` files across page reloads. **Recommendation:** V2. Browser HTTP cache headers suffice for now.

3. **DecompressionStream fallback** — If the browser doesn't support `DecompressionStream`, should we ship a small JS gzip library (~3KB)? **Recommendation:** Yes — include pako or fflate as fallback. All modern browsers support `DecompressionStream`, but the fallback costs almost nothing.

4. **Content-hashed filenames** — Should `engine.lua.gz` include a content hash for cache-busting? **Recommendation:** V2. Version query params (`?v=abc123`) are simpler for now.

---

# docs/architecture/web/versioning.md

## Cache-Busting: Timestamp Query Params

### URLs

| File | URL Without Cache-Bust | URL With Cache-Bust |
|------|------------------------|---------------------|
| Bootstrapper | `/play/bootstrapper.js` | `/play/bootstrapper.js?t=20260321164500` |
| Engine | `/play/engine.lua.gz` | `/play/engine.lua.gz?t=20260321164500` |
| Adapter | `/play/game-adapter.lua` | `/play/game-adapter.lua?t=20260321164500` |
| Room | `/play/meta/rooms/cellar.lua` | `/play/meta/rooms/cellar.lua?t=20260321164500` |
| Object | `/play/meta/objects/{guid}.lua` | `/play/meta/objects/{guid}.lua?t=20260321164500` |

## Version Display: Bootstrap Messages

### JIT Loader (Lua) Messages

After engine loads, the JIT loader shows its own messages:

```
Loading Level 1 (2026-03-21 16:45)...
Loading Room: Cellar...
Loading Object: Barrel...
Loading Object: Match...
Ready (2026-03-21 16:45).
```

**Implementation:**
```lua
local buildTimestamp = "2026-03-21 16:45"  -- Embedded at build time

jit_loader.init({
    base_url = "/play/meta",
    timestamp = buildTimestamp
})

-- Later, in jit_loader.fetch_room_bundle():
print(string.format("Loading Level %d (%s)...", level, buildTimestamp))
print("Loading Room: " .. room_name .. "...")
print("Loading Object: " .. object_name .. "...")
print(string.format("Ready (%s).", buildTimestamp))
```

## Cache Validation

When a player's cached version differs from the server version, re-fetch:

```javascript
const cachedTimestamp = localStorage.getItem("gameTimestamp");    // "20260320150000"
const serverTimestamp = "20260321164500";                          // From URL or manifest

if (cachedTimestamp !== serverTimestamp) {
    // Clear cache and re-fetch with new timestamp
    localStorage.setItem("gameTimestamp", serverTimestamp);
    fetch(`/play/engine.lua.gz?t=${serverTimestamp}`);
}
```

Simple comparison: if timestamps differ, the server version is fresher. No complex version logic needed.

## Build Pipeline Integration

### `web/build-meta.ps1` Changes

1. Capture timestamp (same as engine build)
2. Embed timestamp in generated version constant
3. Rewrite meta file URLs with compact timestamp
4. Report: "Meta built (2026-03-21 16:45) → 7 rooms, 80+ objects"

## Cache Control Headers (Future)

For production, GitHub Pages allows setting cache headers:

```
# .github/workflows/deploy.yml (pseudocode)

engine.lua.gz:        Cache-Control: public, max-age=604800  (7 days)
bootstrapper.js:      Cache-Control: public, max-age=3600    (1 hour)
index.html:           Cache-Control: public, no-cache, must-revalidate
meta/rooms/*.lua:     Cache-Control: public, max-age=604800  (7 days)
```

With timestamp query params, aggressive caching is safe — every build gets a new timestamp → new URL → fresh download.

## Recommendations for Smithers

### V1 Implementation (MVP)

1. **Update `web/build-engine.ps1`** — Capture timestamp, embed in bootstrapper.js, append to URLs
2. **Update `web/build-meta.ps1`** — Same timestamp, apply to meta file URLs
3. **Update `bootstrapper.js`** — Use `buildTimestamp` constant in messages, convert to compact format for URLs
4. **Update `src/main.lua`** — Add `--version` flag to show build timestamp (CLI)
5. **DELETE `src/version.lua`** — No longer needed. Timestamps replace it entirely.
6. **Update `web/index.html`** — Rewrite URLs with `?t=TIMESTAMP` query params (or wire into build scripts)

### Ongoing

- Just run the build script. Timestamp is automatic.
- No version file to maintain.
- Each build automatically gets a unique version.
