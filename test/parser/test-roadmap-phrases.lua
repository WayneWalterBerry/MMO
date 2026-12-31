-- test/parser/test-roadmap-phrases.lua
-- Phrases the Prime Directive roadmap listed as failing (#540-#545).
-- Runs the real game loop with recording handlers.
--
-- Usage: lua test/parser/test-roadmap-phrases.lua
-- Must be run from the repository root.

package.path = "./src/?.lua;./src/?/init.lua;./test/parser/?.lua;" .. package.path

local t = require("test-helpers")
local loop = require("engine.loop")
local registry_mod = require("engine.registry")
local context_window = require("engine.parser.context")
local real_verbs = require("engine.verbs").create()
local find_visible = require("engine.verbs.helpers").find_visible

-- Run lines of input in a room holding a candle; returns "verb noun, ..." for
-- every handler reached. Handlers look up their noun, as the real ones do.
-- "north" moves to an empty room.
local function play(...)
    context_window.reset()
    local lines, calls = { ... }, {}
    local function record(context, noun)
        calls[#calls + 1] = (context.current_verb .. " " .. noun):match("^(.-)%s*$")
        if context.current_verb == "north" then
            context.current_room = { id = "hall", name = "Hall", contents = {}, exits = {} }
        elseif noun ~= "" then
            find_visible(context, noun)
        end
    end
    local verbs = {}
    for name in pairs(real_verbs) do verbs[name] = record end

    local registry = registry_mod.new()
    registry:register("candle", { name = "a candle", keywords = { "candle" } })

    local real_print, real_read, real_write = print, io.read, io.write
    local index = 0
    io.read = function()
        index = index + 1
        return lines[index]
    end
    io.write = function() end
    _G.print = function() end

    local ok, err = pcall(loop.run, {
        registry = registry, verbs = verbs, headless = true,
        current_room = { id = "test-room", name = "Test Room",
                         contents = { "candle" }, exits = {} },
        player = { hands = {}, worn = {}, state = {}, injuries = {} },
    })
    _G.print, io.read, io.write = real_print, real_read, real_write
    assert(ok, err)
    return table.concat(calls, ", ")
end

local function runs(input, expected)
    t.test("'" .. input .. "' runs '" .. expected .. "'", function()
        t.assert_eq(expected, play(input))
    end)
end

t.suite("#540: leading adverb")

runs("carefully examine the nightstand", "examine the nightstand")

t.suite("#541: 'more closely'")

runs("look at the bed more closely", "examine the bed")
runs("examine the bed more carefully", "examine the bed")
runs("look at the bed a little more closely", "examine the bed")
runs("look more closely at the bed", "examine the bed")
runs("look closely at the bed", "examine the bed")

t.suite("#542: 'what's this?'")

local function then_runs(lines, expected)
    t.test("'" .. table.concat(lines, "' then '") .. "' runs '" .. expected .. "'", function()
        t.assert_eq(expected, play(table.unpack(lines)))
    end)
end

then_runs({ "feel candle", "what's this?" }, "feel candle, examine candle")
then_runs({ "feel candle", "what is that?" }, "feel candle, examine candle")
then_runs({ "candle", "what's this?" }, "examine candle")
then_runs({ "what's this?" }, "look")
then_runs({ "feel candle", "north", "what's this?" }, "feel candle, north, look")

t.suite("#543: 'is X locked?'")

runs("is the door locked?", "examine the door")
runs("is the wardrobe open?", "examine the wardrobe")
runs("is the oak door unlocked", "examine the oak door")
runs("is the window closed?", "examine the window")
then_runs({ "feel candle", "is it locked?" }, "feel candle, examine it")

t.suite("#544: 'set fire to'")

runs("set fire to the candle", "light the candle")
runs("please set fire to the candle", "light the candle")

t.suite("#545: 'examine everything'")

runs("examine everything", "search around")
runs("look at everything", "search around")
runs("inspect all", "search around")
runs("check everything", "search around")
runs("x anything", "search around")
runs("examine everything in the room", "search around")
runs("examine everything around me", "search around")
runs("examine everything in here", "search around")
runs("examine the candle", "examine the candle")
then_runs({ "open candle", "examine everything", "close" },
    "open candle, search around, close candle")

os.exit(t.summary() > 0 and 1 or 0)
