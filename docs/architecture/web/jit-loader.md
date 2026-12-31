# Web Delivery System — Three-Layer Architecture

The web version runs the same Lua engine as the CLI, inside Fengari (a Lua VM written in JavaScript). Downloading every object and room up front would make the first load grow with every piece of content, so delivery is split into three layers.

| Layer | Where | Responsibility |
|-------|-------|----------------|
| 1. [Bootstrapper](bootstrapper.md) | `web/bootstrapper.js` | Fetch, decompress and start the engine; host the browser terminal |
| 2. Engine bundle | `engine.lua.gz` | All of `src/engine/` and the parser assets in one compressed file |
| 3. JIT loader | `web/game-adapter.lua` | Fetch content files as the game needs them |

The engine does not know how content arrived: rooms and objects look the same whether they came from disk or HTTP. All web-specific behavior lives in the adapter and the bootstrapper.

## Adapter

`game-adapter.lua` is the web counterpart of `src/main.lua`:

- Replaces `print`, `io.read`, `io.open` and `os.exit` with browser equivalents. Asset files resolve from `_G.__VFS`.
- Adds a `package.searchers` entry so `require("meta.…")` (injuries, for example) is fetched over HTTP.
- Builds the player, game context, parser and sound driver (Web Audio when available, otherwise a null driver).
- Runs `loop.run` inside a coroutine. `io.read` yields; `_gameProcessCommand` resumes it with the next line of input. This turns a blocking game loop into an event-driven one without changing the loop.

## Boot Order

1. Templates (needed before anything can be resolved).
2. World definition: `meta/worlds/{id}/world.lua`, chosen by `?world=`, default `manor`. An unknown world falls back to the manor with a message.
3. The world's `object-ids.lua`.
4. The level file, which names the starting room (`?room=` overrides it if the room belongs to the level).
5. The starting room and its objects.
6. The intro text, then the game loop.

## Loading on Demand

`context.rooms` is a table with an `__index` metamethod. The first time the engine reads `rooms[id]`, the adapter:

1. Fetches `meta/rooms/{id}.lua` and resolves its template.
2. Flattens the deep-nested instance tree.
3. Fetches the definition of each `type_id` not already loaded, trying `meta/objects/` and then `meta/creatures/`.
4. Loads any material those definitions name, the first time it is seen.
5. Resolves the instances, registers them and wires containment.

Movement therefore needs no web-specific hook.

**Mutation and spawn targets** (`becomes = "matchbox-open"`) are named by id, and no room places most of them. `context.object_sources` has its own `__index`: a miss looks the id up in `object-ids.lua` and fetches that file.

## Why Synchronous Fetches

The metamethods above must return a value immediately, so content is fetched with synchronous XHR. Files are small and served from the same origin, and this keeps the engine free of callbacks.

## Caching

- **Parsed data** stays in memory for the session. A revisited room or an already-loaded object is not fetched again, so room state persists.
- **HTTP responses** are remembered per URL with their `ETag` and `Last-Modified`. A repeat request sends `If-None-Match` and `If-Modified-Since`, and a `304` reuses the stored content. Static hosting supplies these headers without server code.

Both caches live only as long as the page; reloading starts a new game.

## Addressing

| Content | URL | Key |
|---------|-----|-----|
| Objects, creatures | `meta/objects/{guid}.lua`, `meta/creatures/{guid}.lua` | GUID (the room instance's `type_id`) |
| Rooms | `meta/rooms/{room-id}.lua` | Room id (used by exits and levels) |
| Levels | `meta/worlds/{world}/levels/{file}.lua` | Filename |
| Templates, materials, injuries | `meta/{kind}/{name}.lua` | Name |

URLs are relative to the page. The GUID identifies a definition; the instance `id` identifies one occurrence of it.

The [build pipeline](build-pipeline.md) produces this layout.
