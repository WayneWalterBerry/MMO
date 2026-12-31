# Injury Definition Format

One Lua file per injury type, in `src/meta/worlds/<world>/injuries/`, returning a single table. Injuries declare behavior and the engine executes it (Principle 8).

---

## Example: Bleeding

```lua
return {
    guid = "{windows-guid}",
    id = "bleeding",                  -- matches the filename; used by cures
    name = "Bleeding Wound",
    category = "physical",
    description = "An open wound that bleeds continuously.",

    damage_type = "over_time",        -- "one_time" | "over_time" | "degenerative"
    initial_state = "active",

    on_inflict = {
        initial_damage = 5,
        damage_per_tick = 5,
        message = "Blood wells from the wound.",
    },

    states = {
        active = {
            name = "bleeding",
            description = "A deep gash. Blood flows freely.",
            on_feel = "The wound is wet and warm.",
            on_look = "A deep gash, still bleeding freely.",
            on_smell = "The metallic tang of blood.",
            damage_per_tick = 5,
            restricts = { climb = true },
            timed_events = {
                { event = "transition", delay = 5400, to_state = "worsened" },
            },
        },
        treated = {
            name = "bandaged wound",
            description = "The bandage is holding. The bleeding has stopped.",
            damage_per_tick = 0,
            timed_events = {
                { event = "transition", delay = 3600, to_state = "healed" },
            },
        },
        worsened = {
            name = "infected wound",
            description = "The untreated wound festers.",
            damage_per_tick = 10,
            restricts = { climb = true, run = true },
        },
        -- critical: damage_per_tick = 20
        fatal  = { name = "fatal blood loss", terminal = true },
        healed = { name = "healed wound", terminal = true },
    },

    transitions = {
        {
            from = "active", to = "treated",
            verb = "use", requires_item_cures = "bleeding",
            message = "You press the bandage against the wound.",
            mutate = { damage_per_tick = 0 },
        },
        {
            from = "active", to = "worsened",
            trigger = "auto", condition = "timer_expired",
            message = "The wound is getting worse.",
            mutate = { damage_per_tick = 10 },
        },
    },

    healing_interactions = {
        ["bandage"] = {
            transitions_to = "treated",
            from_states = { "active", "worsened" },
        },
        ["healing-poultice"] = {
            transitions_to = "treated",
            from_states = { "active", "worsened", "critical" },
        },
    },
}
```

`timed_events` and `auto` transitions describe progression over time; the injury tick advances them for `disease`-category injuries (see [injuries.md](injuries.md#ticking)).

---

## Template vs. Instance

The file is the immutable template. Each infliction creates a runtime instance holding only per-occurrence data: `id`, `type`, `_state`, `source`, `location`, `turns_active`, `damage`, `damage_per_tick` and, when treated, `treatment`. States and transitions are read from the template.

---

## Fields

| Field | Description |
|---|---|
| `guid` | Windows GUID in braces, unique per type |
| `id` | String ID matching the filename |
| `name`, `description` | Player-facing text |
| `category` | e.g. `physical`, `environmental`, `toxin`, `disease`, `unconsciousness`, `mental` |
| `damage_type` | How damage behaves (see [injuries.md](injuries.md#damage-types)) |
| `initial_state` | State on infliction |
| `on_inflict` | `{ initial_damage, damage_per_tick, message }` |
| `states` | State definitions; terminal states end the injury |
| `transitions` | `{ from, to, verb or trigger, condition, message, mutate }` |
| `healing_interactions` | Healing object ID → `{ transitions_to, from_states }` |

Optional:

| Field | Description |
|---|---|
| `degenerative` | `{ base_damage, increment, max_damage }` |
| `interpolation_defaults` | Fallbacks for `{location}` and `{source}` |
| `curable_in` | States in which healing still works |
| `hidden_until_state` | Disease stays unnoticed until this state |
| `unconscious_duration` | Turns by severity (`minor`, `moderate`, `severe`) |
| `states[X].restricts` | Capability restrictions |
| `states[X].on_feel/on_look/on_smell/on_listen` | Sensory text |
| `states[X].auto_heal_turns` | Turns before the injury heals by itself |
| `states[X].death_message` | Shown when a `fatal` state is reached |

---

## Healing Objects

Healing objects refer to injury types by exact `id` (`cures`), and the injury lists those objects in `healing_interactions`. Keep both sides consistent.

---

## Related

- [injuries.md](injuries.md)
- [health.md](health.md)
- [Injury design docs](../../design/injuries/README.md)
- [Object Core Principles](../meta/core-principles.md)
