# Material Properties

Materials are property bags, not labels. An object says what it is made of, and behavior follows from the numbers: what burns, what shatters, what turns a blade. This is how [Principle 9](../meta/core-principles.md) (material consistency) is enforced.

The idea comes from Dwarf Fortress: the engine never needs to know what "wax" or "steel" *is*, only how hard, dense or flammable it is.

```lua
-- object
material = "iron",
```

```lua
-- src/meta/materials/iron.lua
return {
    guid = "{...}",
    name = "iron",
    density = 7870, melting_point = 1538, ignition_point = nil,
    hardness = 8, flexibility = 0.3, absorbency = 0.0, opacity = 1.0,
    flammability = 0.0, conductivity = 0.8, fragility = 0.1,
    rust_susceptibility = 0.9, value = 5,
}
```

A new material is just a new file; `src/engine/materials/` loads them all and offers `get(name)`, `get_by_guid(guid)` and `get_property(name, property)`. Some carry extra properties where they matter, such as `max_edge` for natural weapons.

## Where Properties Drive Behavior

| System | Uses |
|--------|------|
| Burning and fire spread | `flammability`: above a threshold a thing can burn; spread chance also depends on proximity and the source |
| Dropping | `fragility` of the object against `hardness` of the floor |
| Combat | `hardness`, `density`, `flexibility` of weapons and body layers |
| [Armor](armor-system.md) | Protection derived from the armor's material |
| State thresholds | Melting and ignition points |

Fire spreads once per turn among burning and flammable things, closer neighbors being likelier, with a cap on ignitions so a room is not consumed at once.

## Thresholds

An object can declare that a condition in its surroundings changes its state:

```lua
thresholds = {
    {
        property = "temperature",           -- room environment value
        above_material = "melting_point",   -- limit read from the object's material
        transition = "melted",
        message = "The candle slumps into a pool of wax.",
    },
},
```

`above` and `below` give a literal limit; `above_material` and `below_material` name a material property instead. The [FSM](../../design/fsm-object-lifecycle.md) checks thresholds each tick against `temperature`, `wetness`, `moisture` and `light_level`, and fires the matching transition from the current state.

## Why

One rule over shared numbers covers every object made of a material, including objects not yet written. Object files state only what is special about them.
