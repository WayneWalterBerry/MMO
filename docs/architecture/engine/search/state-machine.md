# Search Lifecycle

A search is either idle or active.

```
            search() / find()
   IDLE ───────────────────────► ACTIVE ──┐
    ▲                              │      │ tick(): more entries
    │   found, queue exhausted,    │ ◄────┘
    └── aborted, or step limit ────┘
```

## Starting

1. A search already running is aborted.
2. The target is checked for a goal query.
3. The queue is built. An empty queue prints "There's nothing to search here." (or "there") and the search ends.
4. "You begin searching..." is printed.

## Ticking

The game loop ticks an active search until it ends, before it reads the next command. In a compound command such as `find a match and light it`, the search finishes before the next part runs. A new command aborts any search still active.

Each tick processes one queue entry, prints its narration, and advances the clock by one minute.

| Ends when | Output |
|-----------|--------|
| The target is found | `You have found: X.` |
| A targeted search runs out | `You finish searching. No <target> found.` |
| A goal search runs out | `You finish searching. Nothing matches what you need.` |
| A sweep runs out | `You finish searching the area.`, with `Nothing interesting.` when nothing was recorded as found |
| More than 100 steps | `[Search aborted: too many steps]` |

The loop also caps consecutive ticks as a guard against spinning.

## Queue order

For each object in the room's order:

1. the object itself
2. its surfaces that have `contents`, `top` first, then alphabetically
3. for an object with surfaces, contents held outside any surface, such as a drawer in a nightstand
4. in a scoped search, nested containers

A visited set and a depth limit of 3 protect against circular containment.

## One step

| Entry | Behaviour |
|-------|-----------|
| Object with surfaces | Tests only the object itself; its surfaces have their own entries |
| Open container | Tests contents, then the container |
| Closed, unlocked container | Narrates opening, peeks, tests contents |
| Locked container | Reports the lock |
| Other object | Tests the object and looks inside for a better match; otherwise narrates a miss |
| Accessible surface | Tests or lists its contents |
| Inaccessible surface of a container | Peeks the container, narrates the opening, then treats the surface as accessible |
| Inaccessible surface of a non-container with `covering` | Silent: what a rug covers stays hidden |
| Inaccessible surface of another non-container | Searched by hand without changing accessibility |
| Closed surface searched directly (`search drawer`) | Tells the player to open it first |

## Matching

A targeted search matches an object's id, name or keywords, including substrings, and category words (`clothing` matches the `wearable` category). It looks inside containers. When a container matches only loosely and something inside matches exactly, the inner object wins: `find candle` reports the candle, not the candle holder.
