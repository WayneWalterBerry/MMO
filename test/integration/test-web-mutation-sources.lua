-- test/integration/test-web-mutation-sources.lua
-- Web build: mutation and spawn targets must be loadable even when no room
-- places them. Runs the real build-meta.ps1 output through the real
-- web/game-adapter.lua with only the browser faked.
--
-- Usage: lua test/integration/test-web-mutation-sources.lua
-- Must be run from the repository root. Needs PowerShell (pwsh on Linux/macOS).

package.path = "./src/?.lua;./src/?/init.lua;./test/parser/?.lua;" .. package.path

local t = require("test-helpers")

local SEP = package.config:sub(1, 1)
local WINDOWS = SEP == "\\"

-- game-adapter.lua replaces these for the browser; keep the originals
local native = {
    print = print, open = io.open, popen = io.popen, read = io.read,
    write = io.write, flush = io.flush, stderr = io.stderr, exit = os.exit,
}

local function restore_natives()
    _G.print = native.print
    io.open, io.popen, io.read = native.open, native.popen, native.read
    io.write, io.flush, io.stderr = native.write, native.flush, native.stderr
    os.exit = native.exit
end

local function read_file(path)
    local f = native.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

---------------------------------------------------------------------------
-- Build the web meta tree into a temp directory
---------------------------------------------------------------------------
local tmp = (os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp")
    .. SEP .. "mmo-web-meta-" .. os.time() .. "-" .. math.random(100000)

local build_cmd = (WINDOWS and "powershell -ExecutionPolicy Bypass" or "pwsh")
    .. ' -NoProfile -File web/build-meta.ps1 -SkipStamp -OutDir "' .. tmp .. '"'
    .. (WINDOWS and " >nul" or " >/dev/null")
assert(os.execute(build_cmd), "build-meta.ps1 failed")

---------------------------------------------------------------------------
-- Boot the web adapter against the build, like a browser tab would
---------------------------------------------------------------------------
local context

package.preload["engine.loop"] = function()
    local loop = assert(loadfile("src/engine/loop/init.lua"))("engine.loop")
    local run = loop.run
    loop.run = function(ctx)
        context = ctx
        return run(ctx)
    end
    return loop
end

local function boot(world_id, commands)
    local output, replies = {}, {}
    local noop = function() end
    local element = { focus = noop }
    local window = {
        _selectedWorld = world_id,
        document = { getElementById = function() return element end },
        console = { log = noop, warn = noop, error = noop },
        Date = { now = function() return os.time() * 1000 end },
        performance = { now = function() return os.clock() * 1000 end },
        _appendOutput = function(_, text) output[#output + 1] = tostring(text) end,
        _logStatus = noop,
        _updateStatusBar = noop,
        _openUrl = noop,
        _cachedFetch = function(_, url)
            local content = read_file(tmp .. SEP .. url)
            return { status = content and 200 or 404, content = content }
        end,
    }
    package.loaded["js"] = { global = window }
    _G.__VFS = {
        ["src/assets/parser/embedding-index.json"] =
            read_file("src/assets/parser/embedding-index.json"),
    }

    local ok, err = pcall(function()
        dofile("web/game-adapter.lua")
        for _, command in ipairs(commands or {}) do
            output = {}
            window._gameProcessCommand(command)
            replies[command] = table.concat(output, "\n")
        end
    end)
    restore_natives()
    assert(ok, err)
    return context, replies
end

---------------------------------------------------------------------------
-- Every object/creature id the CLI loads for a world
---------------------------------------------------------------------------
local function world_ids(world_id)
    local ids = {}
    for _, category in ipairs({ "objects", "creatures" }) do
        local dir = table.concat({ "src", "meta", "worlds", world_id, category }, SEP)
        local cmd = WINDOWS and ('dir /b "' .. dir .. '\\*.lua" 2>nul')
            or ('ls "' .. dir .. '" 2>/dev/null')
        local handle = native.popen(cmd)
        for line in handle:lines() do
            local source = read_file(dir .. SEP .. line:match("[^\r\n]+"))
            local def = require("engine.loader").load_source(source)
            if def and def.id then ids[#ids + 1] = def.id end
        end
        handle:close()
    end
    return ids
end

local function assert_all_resolvable(world_id, ctx)
    local ids = world_ids(world_id)
    t.assert_truthy(#ids > 0, "no ids found for " .. world_id)
    local materials = require("engine.materials")
    local missing = {}
    for _, id in ipairs(ids) do
        local source = ctx.object_sources[id]
        if not source then
            missing[#missing + 1] = id
        else
            local def = ctx.loader.resolve_template(ctx.loader.load_source(source), ctx.templates)
            -- Some materials (e.g. "plastic") have no definition for any build to load
            if def.material and not materials.registry[def.material]
                    and read_file("src/meta/materials/" .. def.material .. ".lua") then
                missing[#missing + 1] = id .. " (material " .. def.material .. ")"
            end
        end
    end
    table.sort(missing)
    t.assert_eq(0, #missing, #missing .. " of " .. #ids .. " unresolvable, e.g. "
        .. table.concat(missing, ", ", 1, math.min(#missing, 5)))
end

---------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------
t.suite("web: mutation and spawn sources")

local manor, replies = boot("manor", {
    "find matchbox", "take matchbox", "open matchbox", "break mirror",
})

t.test("opening the matchbox swaps in the open matchbox", function()
    local reply = replies["open matchbox"]
    t.assert_truthy(reply:find("slide the matchbox tray open", 1, true), reply)
end)

t.test("breaking the mirror leaves a glass shard in the room", function()
    local found = false
    for _, id in ipairs(manor.current_room.contents) do
        if id:match("^glass%-shard") then found = true end
    end
    t.assert_truthy(found, "no glass shard after: " .. replies["break mirror"])
end)

t.test("every manor object is loadable by id", function()
    assert_all_resolvable("manor", manor)
end)

local wyatt = boot("wyatt-world")

t.test("every wyatt-world object is loadable by id", function()
    assert_all_resolvable("wyatt-world", wyatt)
end)

os.execute(WINDOWS and ('rmdir /s /q "' .. tmp .. '"') or ('rm -rf "' .. tmp .. '"'))

os.exit(t.summary() > 0 and 1 or 0)
