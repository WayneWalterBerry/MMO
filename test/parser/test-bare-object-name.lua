-- test/parser/test-bare-object-name.lua
-- Typing only an object's name must never run a verb. Drives the real game
-- loop and Tier 2 parser; verb handlers are replaced with recorders.
--
-- Usage: lua test/parser/test-bare-object-name.lua
-- Must be run from the repository root.

package.path = "./src/?.lua;./src/?/init.lua;./test/parser/?.lua;" .. package.path

local t = require("test-helpers")
local loop = require("engine.loop")
local loader = require("engine.loader")
local registry_mod = require("engine.registry")
local parser = require("engine.parser").init("src/assets", false)

local SEP = package.config:sub(1, 1)

local registry = registry_mod.new()
local object_names = {}
do
    local dir = table.concat({ "src", "meta", "worlds", "manor", "objects" }, SEP)
    local cmd = SEP == "\\" and ('dir /b "' .. dir .. '\\*.lua" 2>nul')
        or ('ls "' .. dir .. '" 2>/dev/null')
    local handle = io.popen(cmd)
    for line in handle:lines() do
        local f = io.open(dir .. SEP .. line:match("[^\r\n]+"), "r")
        local def = loader.load_source(f:read("*a"))
        f:close()
        registry:register(def.id, def)
        for _, keyword in ipairs(def.keywords or {}) do
            object_names[#object_names + 1] = keyword
            object_names[#object_names + 1] = "the " .. keyword
        end
        object_names[#object_names + 1] = def.name
    end
    handle:close()
end

local verb_names = {}
for name in pairs(require("engine.verbs").create()) do verb_names[name] = true end

-- Feed inputs through one game session; returns a record per input:
-- { calls = { "verb noun", ... }, output = "..." }
local function play(inputs)
    local records, current = {}, nil
    local verbs = {}
    for name in pairs(verb_names) do
        verbs[name] = function(_, noun)
            current.calls[#current.calls + 1] = (name .. " " .. noun):match("^(.-)%s*$")
        end
    end

    local real_print, real_read, real_write = print, io.read, io.write
    local i = 0
    io.read = function()
        i = i + 1
        if inputs[i] then
            current = { calls = {}, output = "" }
            records[i] = current
        end
        return inputs[i]
    end
    io.write = function() end
    _G.print = function(line)
        if current then current.output = current.output .. tostring(line) .. "\n" end
    end

    local ok, err = pcall(loop.run, {
        registry = registry, verbs = verbs, parser = parser,
        headless = true, transcript = {},
        player = { hands = {}, worn = {}, state = {}, injuries = {} },
    })
    _G.print, io.read, io.write = real_print, real_read, real_write
    assert(ok, err)
    return records
end

local function calls_of(record)
    return table.concat(record.calls, ", ")
end

local function assert_asks(input, noun)
    local record = play({ input })[1]
    t.assert_eq("", calls_of(record), "'" .. input .. "' ran a verb")
    t.assert_eq("What do you want to do with the " .. noun .. "?",
        record.output:match("^(.-)%s*$"), "reply to '" .. input .. "'")
end

t.suite("bare object name: asks instead of acting")

for _, case in ipairs({
    -- Tier 2 resolved these to "drop"
    { "candle", "candle" }, { "the mirror", "mirror" },
    { "matchbox", "matchbox" }, { "nightstand", "nightstand" },
    -- Verb typo correction turned these into doff, walk east and pass
    { "wolf meat", "wolf meat" }, { "a bear trap", "bear trap" },
    { "brass spittoon", "brass spittoon" },
    -- Partial names, capitals and punctuation
    { "small matchbox", "small matchbox" }, { "The Matchbox.", "matchbox" },
}) do
    t.test("'" .. case[1] .. "' asks what to do", function()
        assert_asks(case[1], case[2])
    end)
end

t.test("no object name or keyword runs a verb, unless it starts with one", function()
    local inputs = {}
    for _, name in ipairs(object_names) do
        -- "open matchbox" is a command even though it is also a keyword
        if not verb_names[name:lower():match("^%S+")] then inputs[#inputs + 1] = name end
    end
    local records, acted = play(inputs), {}
    for i, input in ipairs(inputs) do
        if #records[i].calls > 0 then
            acted[#acted + 1] = input .. " -> " .. calls_of(records[i])
        end
    end
    t.assert_eq(0, #acted, #acted .. " of " .. #inputs .. " ran a verb, e.g. "
        .. table.concat(acted, "; ", 1, math.min(#acted, 5)))
end)

t.suite("unrecognised noun: never guesses a verb")

for _, input in ipairs({ "candel", "matchbx", "the dragon", "a unicorn",
    -- Not an exact object name, so Tier 2 sees them: it used to pick "drop"
    "the old mirror", "a golden bear trap", "silver matchbox", "wooden dragon" }) do
    t.test("'" .. input .. "' runs nothing", function()
        t.assert_eq("", calls_of(play({ input })[1]))
    end)
end

t.suite("bare object name: existing behaviour is kept")

t.test("the named object can be referred to as 'it' next", function()
    local records = play({ "matchbox", "open it" })
    t.assert_eq("open matchbox", calls_of(records[2]))
end)

for _, case in ipairs({
    { "light", "light" },
    { "take matchbox", "take matchbox" },
    { "lock", "lock" },
    { "invetory", "inventory" },
    { "examin matchbox", "examine matchbox" },
}) do
    t.test("'" .. case[1] .. "' still runs " .. case[2], function()
        t.assert_eq(case[2], calls_of(play({ case[1] })[1]))
    end)
end

os.exit(t.summary() > 0 and 1 or 0)
