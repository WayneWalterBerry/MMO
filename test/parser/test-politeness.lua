-- test/parser/test-politeness.lua
-- Parser Tier 1: conversational wording is removed before any other tier.
-- Covers politeness.strip and the real game loop with recording verb handlers.
--
-- Usage: lua test/parser/test-politeness.lua
-- Must be run from the repository root.

package.path = "./src/?.lua;./src/?/init.lua;./test/parser/?.lua;" .. package.path

local t = require("test-helpers")
local loop = require("engine.loop")
local loader = require("engine.loader")
local registry_mod = require("engine.registry")
local parser = require("engine.parser").init("src/assets", false)

-- Optional so that a missing module fails each test instead of the whole file
local ok_module, politeness = pcall(require, "engine.parser.politeness")

local function strip(input)
    assert(ok_module, "engine.parser.politeness is missing")
    return politeness.strip(input)
end

---------------------------------------------------------------------------
-- politeness.strip
---------------------------------------------------------------------------

local function strips(group, cases)
    t.suite("strip: " .. group)
    for _, case in ipairs(cases) do
        t.test("'" .. case[1] .. "' -> '" .. case[2] .. "'", function()
            local text, changed = strip(case[1])
            t.assert_eq(case[2], text)
            t.assert_eq(true, changed, "changed")
        end)
    end
end

local function keeps(group, inputs)
    t.suite("strip: " .. group)
    for _, input in ipairs(inputs) do
        t.test("'" .. input .. "' is unchanged", function()
            local text, changed = strip(input)
            t.assert_eq(input, text)
            t.assert_eq(false, changed, "changed")
        end)
    end
end

local starts = {}
for _, phrase in ipairs({
    "hey", "hi", "hello", "ok", "okay", "hey there",
    "please", "kindly", "maybe", "perhaps",
    "can you", "could you", "would you", "would you mind", "will you",
    "can I", "could I", "may I", "should I", "is it possible to",
    "let me", "try to", "attempt to", "maybe I should", "I think I'll",
    "I wonder if I can",
    "I want to", "I need to", "I'd like to", "I would like to", "I'll",
    "I want", "I need",
    "I want to know", "I need to know", "I'd like to know",
    "I would like to know",
}) do
    starts[#starts + 1] = { phrase .. " open the drawer", "open the drawer" }
end
strips("start of a command", starts)

local ends = {}
for _, phrase in ipairs({ "please", "thanks", "thank you", "for me", "if you would" }) do
    ends[#ends + 1] = { "open the drawer " .. phrase, "open the drawer" }
    ends[#ends + 1] = { "open the drawer, " .. phrase, "open the drawer" }
end
strips("end of a command", ends)

strips("combined wording", {
    { "hey, open the drawer", "open the drawer" },
    { "hey, I wonder if I can open the drawer", "open the drawer" },
    { "could you please open the drawer for me, thanks", "open the drawer" },
    { "Please Open The Drawer, Thank You.", "Open The Drawer" },
    { "please write \"thank you\" on the paper", "write \"thank you\" on the paper" },
})

keeps("guards", {
    "open the drawer",
    "find the please and thank you sign",
    "write \"thank you\" on the paper",
    "say \"open sesame, please",
    "write please",
    "type thank you",
    "hello", "hey there", "thanks", "please", "i want to",
    "try on the cloak",
    "search for me",
    "can i find a candle",
    "what can i do",
    "where am i",
    "do i have a key",
})

---------------------------------------------------------------------------
-- Game loop
---------------------------------------------------------------------------

local SEP = package.config:sub(1, 1)

local registry = registry_mod.new()
do
    local dir = table.concat({ "src", "meta", "worlds", "manor", "objects" }, SEP)
    for _, file in ipairs({ "matchbox.lua", "nightstand.lua", "candle.lua" }) do
        local f = assert(io.open(dir .. SEP .. file, "r"))
        local def = loader.load_source(f:read("*a"))
        f:close()
        registry:register(def.id, def)
    end
end

local verb_names = {}
for name in pairs(require("engine.verbs").create()) do verb_names[name] = true end

-- Run one line of input; returns "verb noun, ..." and the printed output
local function play(input)
    local calls, output = {}, {}
    local verbs = {}
    for name in pairs(verb_names) do
        verbs[name] = function(_, noun)
            calls[#calls + 1] = (name .. " " .. noun):match("^(.-)%s*$")
        end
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
        registry = registry, verbs = verbs, parser = parser,
        headless = true, transcript = {},
        current_room = { id = "test-room", name = "Test Room", contents = {}, exits = {} },
        player = { hands = {}, worn = {}, state = {}, injuries = {} },
    })
    _G.print, io.read, io.write = real_print, real_read, real_write
    assert(ok, err)
    return table.concat(calls, ", "), table.concat(output, "\n")
end

local function same_as(input, clean)
    t.test("'" .. input .. "' acts like '" .. clean .. "'", function()
        local calls, output = play(input)
        local clean_calls, clean_output = play(clean)
        assert(clean_calls ~= "", "'" .. clean .. "' ran no verb")
        t.assert_eq(clean_calls, calls, "verbs run")
        t.assert_eq(clean_output, output, "output")
    end)
end

t.suite("game loop: The Politeness Problem")

same_as("may I look around", "look around")
same_as("I wonder if I can open the drawer", "open the drawer")
same_as("open the drawer please", "open the drawer")
same_as("open the drawer, please", "open the drawer")
same_as("hey, open the drawer", "open the drawer")

t.suite("game loop: other polite wording")

same_as("may I look around?", "look around")
same_as("open the drawer for me", "open the drawer")
same_as("open the drawer, thank you", "open the drawer")
same_as("please carefully open the drawer", "open the drawer")

t.suite("game loop: each command in a line")

same_as("open the drawer then please take the match",
    "open the drawer then take the match")
same_as("open the drawer please then take the match",
    "open the drawer then take the match")
same_as("open the drawer, please, then take the match",
    "open the drawer then take the match")
same_as("open the drawer and please take the match",
    "open the drawer and take the match")

t.test("'the matchbox please' still asks what to do", function()
    local calls, output = play("the matchbox please")
    t.assert_eq("", calls)
    t.assert_eq("What do you want to do with the matchbox?", output)
end)

os.exit(t.summary() > 0 and 1 or 0)
