-- test/parser/test-verb-typo.lua
-- Verb typo correction must not guess: tied verbs (#519) and lines made only
-- of courtesy words (#535). Runs the real game loop with recording handlers.
--
-- Usage: lua test/parser/test-verb-typo.lua
-- Must be run from the repository root.

package.path = "./src/?.lua;./src/?/init.lua;./test/parser/?.lua;" .. package.path

local t = require("test-helpers")
local loop = require("engine.loop")
local registry_mod = require("engine.registry")
local parser = require("engine.parser").init("src/assets", false)
local real_verbs = require("engine.verbs").create()

-- Run one line of input; returns "verb noun, ..." and the printed output
local function play(input, world)
    local calls, output = {}, {}
    local function record(context, noun)
        calls[#calls + 1] = (context.current_verb .. " " .. noun):match("^(.-)%s*$")
    end
    -- Aliases must keep sharing one handler, as they do in the game
    local wrappers, verbs = {}, {}
    for name, handler in pairs(real_verbs) do
        wrappers[handler] = wrappers[handler] or function(...) return record(...) end
        verbs[name] = wrappers[handler]
    end

    local real_print, real_read, real_write = print, io.read, io.write
    local read = false
    io.read = function()
        if read then return nil end
        read = true
        return input
    end
    io.write = function() end
    _G.print = function(line) output[#output + 1] = tostring(line) end

    local ok, err = pcall(loop.run, {
        registry = registry_mod.new(), verbs = verbs, parser = parser,
        headless = true, transcript = {}, world = world,
        current_room = { id = "test-room", name = "Test Room", contents = {}, exits = {} },
        player = { hands = {}, worn = {}, state = {}, injuries = {} },
    })
    _G.print, io.read, io.write = real_print, real_read, real_write
    assert(ok, err)
    return table.concat(calls, ", "), table.concat(output, "\n")
end

t.suite("#519: a tie with one harmless verb runs it")

for _, case in ipairs({
    { "lok", "look" },
    { "loko", "look" },
    { "fel", "feel" },
    { "opn drawer", "open drawer" },
}) do
    t.test("'" .. case[1] .. "' runs '" .. case[2] .. "'", function()
        t.assert_eq(case[2], (play(case[1])))
    end)
end

t.suite("#519: any other tie asks")

for _, case in ipairs({
    { "ligt candle", "Did you mean 'lift' or 'light'?" },
    { "pul candle", "Did you mean 'pull' or 'put'?" },
    { "eet candle", "Did you mean 'eat', 'get' or 'set'?" },
}) do
    t.test("'" .. case[1] .. "' asks and runs nothing", function()
        local calls, output = play(case[1])
        t.assert_eq("", calls)
        t.assert_eq(case[2], output)
    end)
end

t.suite("#519: what counts as a choice")

t.test("a one-letter shortcut is not a choice", function()
    t.assert_eq("sew cloak", (play("ew cloak")))
end)

t.test("an E-rated world never offers a violent verb", function()
    local calls, output = play("lash hands", { rating = "E" })
    t.assert_eq("wash hands", calls, output)
end)

t.suite("#535: courtesy words alone run nothing")

local REPLY = "What would you like to do? Try 'look', 'feel', or 'help'."

for _, input in ipairs({
    "please", "Please.", "thanks", "thank you", "kindly", "maybe", "perhaps",
    "could you", "may I", "please please", "please, thanks",
}) do
    t.test("'" .. input .. "' gets a prompt", function()
        local calls, output = play(input)
        t.assert_eq("", calls)
        t.assert_eq(REPLY, output)
    end)
end

t.test("a greeting still opens help", function()
    t.assert_eq("help", (play("hello")))
end)

os.exit(t.summary() > 0 and 1 or 0)
