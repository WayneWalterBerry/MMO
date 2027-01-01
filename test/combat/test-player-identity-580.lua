-- test/combat/test-player-identity-580.lua
-- #580: combat must address the real player as "you" (never "someone").
-- #566: the player's stance scales damage dealt once, and damage taken.
--
-- The real player table has no `id` or `name`, so these tests do not use
-- the `id = "player"` shortcut.

package.path = "src/?.lua;src/?/init.lua;" .. package.path

local t = require("test.parser.test-helpers")
local narration = require("engine.combat.narration")
local resolution = require("engine.combat.resolution")

local function real_player()
    return {
        is_player = true,
        combat = { size = "medium" },
        body_tree = { torso = { size = 1, tissue = { "skin", "flesh", "bone" } } },
    }
end

local function creature(pattern)
    return {
        id = "rat",
        name = "a brown rat",
        combat = { size = "medium", behavior = { attack_pattern = pattern } },
        body_tree = { torso = { size = 1, tissue = { "skin", "flesh", "bone" } } },
    }
end

-- Every template line, by forcing math.random to each list index in turn
local function all_lines(attacker, defender, verb)
    local original = math.random
    local lines = {}
    for severity = 0, 4 do
        for _, light in ipairs({ true, false }) do
            for i = 1, 3 do
                math.random = function(n) return n and math.min(i, n) or 0 end
                local ok, line = pcall(narration.generate, {
                    attacker = attacker, defender = defender, severity = severity,
                    action_verb = verb, zone = "torso", material_name = "bone",
                }, light)
                math.random = original
                assert(ok, line)
                lines[#lines + 1] = line
            end
        end
    end
    return lines
end

t.suite("#580 — the player is addressed as you")

t.test("player as defender is 'your', never 'someone'", function()
    local text = table.concat(all_lines(creature(), real_player(), "sinks its fangs into"), "\n")
    t.assert_truthy(not text:lower():find("someone"), "found 'someone':\n" .. text)
    t.assert_truthy(not text:find("you's"), "found \"you's\":\n" .. text)
    t.assert_truthy(text:find("your "), "expected 'your':\n" .. text)
end)

t.test("player as attacker uses second-person verbs", function()
    local verbs = {
        punches = "punch", kicks = "kick", slashes = "slash", cuts = "cut",
        smashes = "smash", bashes = "bash", hits = "hit",
    }
    for third, second in pairs(verbs) do
        for _, line in ipairs(all_lines(real_player(), creature(), third)) do
            t.assert_truthy(not line:find("%l You "), "mid-sentence 'You': " .. line)
            local used = line:match("[Yy]ou (%a+)")
            t.assert_truthy(not used or used == second or used == "drive"
                or used == "hack" or used == "plunge" or used == "hear" or used == "feel",
                "'" .. third .. "' -> unexpected verb after you: " .. line)
        end
    end
end)

t.test("creature attackers keep third-person verbs", function()
    local text = table.concat(all_lines(creature(), real_player(), "bites"), "\n")
    t.assert_truthy(text:find("A brown rat bites"), text)
    t.assert_truthy(text:find("A brown rat drives"), text)
end)

t.test("real game never calls the player 'someone'", function()
    local input = "test_player_identity_input.txt"
    local f = assert(io.open(input, "w"))
    f:write("teleport hallway\nwait\nwait\nwait\nquit\n")
    f:close()
    local handle = io.popen('lua src/main.lua --headless < "' .. input .. '" 2>&1')
    local output = handle:read("*a")
    handle:close()
    os.remove(input)
    t.assert_truthy(output:find("wolf"), "no wolf attack:\n" .. output)
    t.assert_truthy(not output:lower():find("someone"), "found 'someone':\n" .. output)
    t.assert_truthy(output:find("your %a+"), "player never addressed:\n" .. output)
end)

t.suite("#566 — player stance is applied once, and to damage taken")

-- Severity for each weapon force, so a multiplier shows up as a shifted curve
local function severities(attacker, defender, stance, scale)
    local out = {}
    for force = 1, 300 do
        local result = resolution.resolve_damage(attacker, defender, {
            id = "club", material = "bone",
            combat = { type = "blunt", force = force * scale },
        }, "torso", "none", { light = true, stance = stance })
        out[#out + 1] = result.severity
    end
    return table.concat(out)
end

for stance, mod in pairs({ aggressive = 1.3, defensive = 0.7 }) do
    t.test(stance .. " scales the player's damage dealt once", function()
        local player, rat = real_player(), creature()
        t.assert_eq(severities(player, rat, stance, 1),
            severities(player, rat, "balanced", mod))
    end)

    t.test(stance .. " scales the damage the player takes", function()
        local player, rat = real_player(), creature()
        t.assert_eq(severities(rat, player, stance, 1),
            severities(rat, player, "balanced", mod))
    end)
end

os.exit(t.summary() > 0 and 1 or 0)
