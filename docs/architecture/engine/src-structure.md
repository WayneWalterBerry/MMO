# Source Tree Architecture

The central split in `src/` is between the **engine**, which knows how to run a world, and **meta**, which declares what is in one. The engine contains no object-specific logic: objects declare behavior and the engine executes it.

```
src/
├── main.lua                  terminal entry point
├── engine/
│   ├── loader/               sandboxed load of Lua source; template resolution
│   ├── registry/             every live object, by ID and GUID
│   ├── mutation/             hot-swaps one object definition for another
│   ├── containment/          placement rules: capacity, size, weight, categories
│   ├── fsm/                  states, transitions, timers, thresholds
│   ├── loop/                 read input → dispatch → tick → output
│   ├── verbs/                verb handlers (sensory/, helpers/ and one file per family)
│   ├── parser/               input normalization, matching, planning, context
│   ├── search/               progressive object discovery
│   ├── creatures/            autonomous creature behavior
│   ├── combat/               combat exchange and narration
│   ├── injuries/             injury progression and cures
│   ├── materials/            material registry
│   ├── fire_propagation/     spread of fire between objects
│   ├── sound/                sound manager and platform drivers
│   ├── traverse_effects/     handler registry for effects of passing an exit
│   ├── ui/                   terminal UI, status bar, game time
│   ├── player/               appearance description
│   ├── factory/              object instantiation
│   ├── options/              action hints
│   ├── world/                world discovery and loading
│   ├── effects.lua           effect processing pipeline
│   ├── traverse_effects.lua  entry point for exit and portal effects
│   ├── armor.lua             damage reduction from worn items
│   ├── display.lua           word-wrapped output
│   ├── errors.lua            player-facing error messages
│   └── rating.lua            content rating checks
├── meta/
│   ├── templates/            base shapes: room, furniture, container, small-item,
│   │                         sheet, portal, creature, world
│   ├── materials/            one file per material
│   └── worlds/<world>/
│       ├── world.lua         world definition
│       ├── levels/           level metadata
│       ├── rooms/            room definitions and their instance trees
│       ├── objects/          object definitions
│       ├── creatures/        creature definitions
│       └── injuries/         injury definitions (manor)
└── assets/
    └── parser/               precomputed data for semantic matching
```

The browser build wraps this same tree: `web/` holds the adapter and build scripts that run the engine under Fengari.

## Why the Engine and Meta Are Separate

The mutation model (D-14) only works if there is a clear line between the thing that rewrites and the thing that is rewritten:

- **`engine/`** is stable code.
- **`meta/`** holds definitions. The engine loads them into the registry and replaces registry entries at runtime; the files on disk are not modified.

```
loader.load_source(source of "cloth")  →  registry["cloth"] = live object
player makes a bandage
mutation.mutate(registry, loader, "cloth", source of "bandage")
                                       →  registry["cloth"] = bandage definition
```

Each variant is its own authored file, so what an object can become is visible in content and needs no engine change.

Worlds are self-contained directories under `meta/worlds/`, so a new world is new content rather than new engine code. Templates and materials are shared by all worlds.

See [architecture-decisions.md](architecture-decisions.md).
