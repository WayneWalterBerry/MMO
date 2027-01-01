-- test/verbs/test-prompt-visibility-586.lua
-- #586: follow-up questions (combat stance, what to write) must be visible
-- on every front end. The web adapter discards io.write, so a question
-- written that way leaves the game silently waiting for an answer.

package.path = "src/?.lua;src/?/init.lua;" .. package.path

local t = require("test.parser.test-helpers")
local handlers = require("engine.verbs").create()

local function make_ctx(objects, contents)
    return {
        registry = {
            _objects = objects,
            get = function(self, id) return self._objects[id] end,
            register = function(self, id, obj) self._objects[id] = obj end,
            remove = function(self, id) self._objects[id] = nil end,
            find_by_keyword = function() return nil end,
        },
        current_room = { id = "test-room", name = "Test Room", contents = contents, exits = {} },
        player = {
            is_player = true, health = 100, max_health = 100, injuries = {},
            hands = { nil, nil }, worn = {}, bags = {}, state = {}, location = "test-room",
        },
        time_offset = 20,
        game_start_time = os.time(),
        current_verb = "",
        known_objects = {},
        headless = false,
    }
end

local function spider_ctx()
    local spider = {
        id = "spider", name = "a large brown spider", keywords = { "spider" },
        animate = true, alive = true, location = "test-room",
        health = 1000, max_health = 1000,
        combat = { size = "tiny", speed = 3 },
        body_tree = { body = { size = 1, tissue = { "chitin" } } },
    }
    return make_ctx({ spider = spider }, { "spider" })
end

-- Run fn as the web adapter would: io.write is discarded and io.read waits for
-- the next answer. Returns everything printed, plus what was on screen when
-- the game first started waiting.
local function play(answers, fn)
    local shown, at_first_wait = {}, nil
    local old_print, old_write, old_read = _G.print, io.write, io.read
    local next_answer = 0
    local function screen() return table.concat(shown, "\n") end
    _G.print = function(...) shown[#shown + 1] = table.concat({ ... }, "\t") end
    io.write = function() end
    io.read = function()
        at_first_wait = at_first_wait or screen()
        next_answer = next_answer + 1
        return answers[next_answer] or answers[#answers]
    end
    local ok, err = pcall(fn, screen)
    _G.print, io.write, io.read = old_print, old_write, old_read
    assert(ok, err)
    return screen(), at_first_wait or ""
end

t.suite("#586 — follow-up questions are visible")

t.test("combat stance question is on screen before the game waits", function()
    local ctx = spider_ctx()
    local _, before = play({ "balanced" }, function() handlers["attack"](ctx, "spider") end)
    t.assert_truthy(before:find("Combat stance?", 1, true), "screen while waiting:\n" .. before)
    t.assert_truthy(before:find("aggressive"), "choices not shown:\n" .. before)
end)

t.test("an answer that is not a stance is reported, not silently swallowed", function()
    local ctx = spider_ctx()
    local output = play({ "kill spider", "balanced" }, function()
        handlers["attack"](ctx, "spider")
    end)
    t.assert_truthy(output:find('"kill spider" is not a stance. You fight balanced.', 1, true), output)
end)

t.test("a valid stance gets no correction", function()
    local ctx = spider_ctx()
    local output = play({ "  Aggressive " }, function() handlers["attack"](ctx, "spider") end)
    t.assert_truthy(not output:find("not a stance"), output)
end)

t.test("write question is on screen before the game waits", function()
    local ctx = make_ctx({
        paper = { id = "paper", name = "a sheet of paper", keywords = { "paper" }, writable = true },
        lamp = { id = "lamp", name = "a lamp", keywords = { "lamp" }, casts_light = true },
    }, { "paper", "lamp" })
    local output, before = play({ "" }, function() handlers["write"](ctx, "on paper") end)
    t.assert_truthy(before:find("What do you want to write?", 1, true), "screen while waiting:\n" .. output)
    t.assert_truthy(output:find("Never mind."), output)
end)

t.test("terminal UI reads the stance from its own input line", function()
    local ctx = spider_ctx()
    local asked = 0
    ctx.ui = {
        is_enabled = function() return true end,
        input = function() asked = asked + 1 return "balanced" end,
    }
    local output = play({ "balanced" }, function() handlers["attack"](ctx, "spider") end)
    t.assert_truthy(asked > 0, "ui.input was not used")
    t.assert_truthy(output:find("Combat stance?", 1, true), output)
end)

os.exit(t.summary() > 0 and 1 or 0)
