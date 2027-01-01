-- engine/loop/init.lua
-- Terminal REPL game loop.
-- Routes player input through the parser pipeline and dispatches to verb handlers.
--
-- Ownership:
--   Smithers (UI Engineer): REPL I/O, parse pipeline (Tier 1→2→3→4), scroll, quit
--   Bart (Architect): Post-command FSM tick phase, timed events
--
-- Parser pipeline lives in engine/parser/preprocess.lua (Smithers owns).

local loop = {}

-- Parser preprocessing (Smithers owns — see engine/parser/preprocess.lua)
local preprocess = require("engine.parser.preprocess")
-- Tier 1: conversational wording is removed before anything reads the words
local politeness = require("engine.parser.politeness")
local rating = require("engine.rating")
local find_visible = require("engine.verbs.helpers").find_visible

-- Tier 4: goal-oriented prerequisite planner (optional module)
local planner_ok, goal_planner = pcall(require, "engine.parser.goal_planner")
if not planner_ok then goal_planner = nil end

-- Tier 5: context window for recent interaction memory
local cw_ok, context_window = pcall(require, "engine.parser.context")
if not cw_ok then context_window = nil end

-- run(context)
-- context fields:
--   registry     -- live registry instance
--   current_room -- room table (must have .id, .name, .description)
--   verbs        -- table of { [verb_string] = handler_function }
--   ui           -- (optional) engine.ui module instance
--   on_quit      -- optional callback fired before exit
-- Words that open a noun phrase and are never a mistyped verb
local ARTICLES = { a = true, an = true, the = true, some = true, my = true }

-- Verbs that only look around, so guessing one for a typo is safe (#519)
local HARMLESS_VERBS = {
  look = true, examine = true, feel = true, smell = true, listen = true,
  search = true, inventory = true, help = true,
}
-- With more equally close verbs than this, a typo is not worth asking about
local MAX_TYPO_CHOICES = 3

local WHAT_IS_THIS = {
  ["whats this"] = true, ["what is this"] = true,
  ["whats that"] = true, ["what is that"] = true,
}

-- BUG-060: Pronouns that resolve to the last referenced noun
-- Tier 5: Added discovery reference patterns
local PRONOUNS = {
  it = true, them = true, that = true, this = true, those = true,
  ["the same"] = true, ["the same thing"] = true,
  ["thing i found"] = true, ["the thing i found"] = true,
  ["one i found"] = true, ["the one i found"] = true,
  ["what i found"] = true, ["item i found"] = true,
  ["thing i discovered"] = true, ["one i discovered"] = true,
  ["the one i discovered"] = true,
}

function loop.run(context)
  assert(context and context.registry, "loop: context.registry is required")
  context.verbs = context.verbs or {}

  -- Context tracking for Tier 4 planner
  context.last_tool = context.last_tool or nil
  context.known_objects = context.known_objects or {}

  -- BUG-060: last referenced noun for context retention between commands
  context.last_noun = context.last_noun or nil

  -- Session transcript for "report bug" (last 100 exchanges)
  context.transcript = context.transcript or {}

  -- Print welcome/help message unless headless or skip_welcome is set
  -- skip_welcome allows main.lua to provide its own intro help text
  if not context.headless and not context.skip_welcome then
    print("Type 'look' to look around. Type 'report bug' to report issues. Type 'quit' to exit.")
    if context.ui and context.ui.is_enabled() then
      print("Scroll: /up  /down  /bottom")
    end
    print("")
  end

  while true do
    -- Update status bar if UI is active
    if context.ui and context.ui.is_enabled() and context.update_status then
      context.update_status(context)
    end

    -- ═══ CONSCIOUSNESS GATE ═══
    -- If unconscious, skip input and run forced ticks until wake or death
    local player = context.player
    if player and player.consciousness
       and player.consciousness.state == "unconscious" then
      local inj_ok2, inj_mod2 = pcall(require, "engine.injuries")

      -- Tick injuries during unconsciousness
      if inj_ok2 and inj_mod2 then
        local msgs, died = inj_mod2.tick(player)
        for _, msg in ipairs(msgs or {}) do
          print(msg)
        end
        if died then
          -- Death during unconsciousness
          local cause = player.consciousness.cause or "your injuries"
          local death_messages = {
            ["blow-to-head"] = "You never wake up. The bleeding was too much.",
            ["poison-gas"]   = "The gas fills your lungs. You stop breathing.",
            ["knockout"]     = "Darkness takes you, and this time it doesn't let go.",
          }
          print("")
          print(death_messages[cause] or "You never wake up. Your injuries were too much.")
          print("")
          print("YOU HAVE DIED.")
          context.game_over = true
          if context.headless then io.write("---END---\n"); io.flush() end
          break
        end
      end

      -- Decrement wake timer
      player.consciousness.wake_timer = player.consciousness.wake_timer - 1

      -- Check wake-up
      if player.consciousness.wake_timer <= 0 then
        -- Transition: waking → conscious
        local cause = player.consciousness.cause or "unknown"
        local wake_narrations = {
          ["blow-to-head"] = "Your eyes flutter open. Your head throbs with a dull, persistent ache. Stars still dance at the edges of your vision.",
          ["poison-gas"]   = "You gasp and cough. Your throat is raw. The poison has run its course.",
          ["knockout"]     = "Pain drags you back to consciousness. Every muscle aches.",
        }
        print("")
        print(wake_narrations[cause] or "You slowly regain consciousness.")

        -- Health status on wake
        if inj_ok2 and inj_mod2 then
          local health = inj_mod2.compute_health(player)
          local max_hp = player.max_health or 100
          if health < max_hp * 0.5 then
            print("You feel weak. Something is very wrong.")
          elseif health < max_hp * 0.75 then
            print("You feel battered but alive.")
          end
        end
        print("")

        -- Reset consciousness state
        player.consciousness.state = "conscious"
        player.consciousness.wake_timer = 0
        player.consciousness.cause = nil
        player.consciousness.unconscious_since = nil
      else
        -- Still unconscious — emit a brief sensory fragment
        if context.headless then io.write("---END---\n"); io.flush() end
      end
      goto continue
    end

    -- ═══ UNCONSCIOUS INPUT REJECTION ═══
    -- (This is a safety check — normally the gate above handles it)

    -- If search is active and no input yet, process one search step
    local search_ok, search_mod = pcall(require, "engine.search")
    if search_ok and search_mod and search_mod.is_searching() then
      if _G.TRACE then io.stderr:write("[TRACE] search tick (active)\n") end
      -- Safety net: limit consecutive search ticks to prevent infinite spin
      local search_tick_limit = 0
      while search_mod.is_searching() and search_tick_limit < 200 do
        local continue_search = search_mod.tick(context)
        search_tick_limit = search_tick_limit + 1
        if _G.TRACE and search_tick_limit % 10 == 0 then
          io.stderr:write("[TRACE] search tick #" .. search_tick_limit .. " result: " .. tostring(continue_search) .. "\n")
        end
        if not continue_search then break end
      end
      if search_mod.is_searching() then
        -- Search exceeded tick limit — force abort
        if _G.TRACE then io.stderr:write("[TRACE] search force-aborted after " .. search_tick_limit .. " ticks\n") end
        search_mod.abort(context)
      end
      -- Search completed or aborted — fall through to normal input
    end

    -- Read input (UI-aware, headless, or fallback)
    local input
    if context.ui and context.ui.is_enabled() then
      input = context.ui.input()
    elseif context.headless then
      input = io.read()
    else
      io.write("> ")
      io.flush()
      input = io.read()
    end
    if not input then break end -- EOF / piped input exhausted

    local trimmed = input:match("^%s*(.-)%s*$")
    if trimmed == "" then goto continue end
    
    -- If search is active and user entered a command, abort search
    if search_ok and search_mod and search_mod.is_searching() then
      search_mod.abort(context)
    end

    -- Handle scroll commands before game processing
    if context.ui and context.ui.handle_scroll(trimmed) then
      goto continue
    end

    -- Echo command into the output window
    if context.ui and context.ui.is_enabled() then
      context.ui.output("> " .. trimmed)
    end

    -- Strip trailing question marks before parsing. Phones type a curly
    -- apostrophe, which the parser's patterns do not know.
    trimmed = trimmed:gsub("\226\128\153", "'")
    trimmed = trimmed:gsub("%?+$", ""):match("^%s*(.-)%s*$")
    if trimmed == "" then goto continue end

    -- Tier 1 on the whole line, before "drawer, please" is split at the comma
    local command, was_polite = politeness.strip(trimmed)
    local polite_line = was_polite and trimmed or nil
    trimmed = command

    -- ═══ OPTIONS NUMBER SELECTION ═══
    -- When pending_options is active (player just called "options"), intercept
    -- numeric input 1-N and substitute the corresponding command string.
    -- Architecture: section 4.3 — precedence rule keeps numbers normal otherwise.
    do
      local player = context.player
      if player and player.pending_options then
        local num = tonumber(trimmed)
        if num then
          if player.pending_options[num] then
            trimmed = player.pending_options[num].command
            player.pending_options = nil
          else
            print("Please choose a number between 1 and " .. #player.pending_options .. ".")
            if context.headless then io.write("---END---\n"); io.flush() end
            goto continue
          end
        else
          -- Non-numeric input clears pending options
          player.pending_options = nil
        end
      end
    end

    -- BUG-105/106: Direct transform for common help/confusion phrases.
    -- Safety net: preprocess.natural_language() handles these patterns, but
    -- the live game reportedly hangs on them. This early bailout guarantees
    -- they never reach Tier 3 regardless of pipeline state or input encoding.
    do
      local lc = trimmed:lower()
      if lc == "what do i do" or lc == "what now"
          or lc == "now what" or lc == "what can i do"
          or lc == "what should i do" then
        trimmed = "help"
      end
    end

    -- Multi-command splitting: commas, semicolons, "then" (Issue #1)
    -- BUG-066: Added safety limits to prevent infinite loops or hangs
    local command_parts = preprocess.split_commands(politeness.split_negations(trimmed))

    -- Global safety net: detect CPU-bound hangs in verb handlers.
    -- BUG-105/106/116/117/118: makes it architecturally impossible to hang.
    local _cmd_deadline = os.clock() + 2  -- 2-second timeout
    debug.sethook(function()
      if os.clock() > _cmd_deadline then
        debug.sethook()
        error("__COMMAND_TIMEOUT__")
      end
    end, "", 500000)

    -- Issue #168: Verb-aware "and" compound splitting.
    -- Uses preprocess.split_compound to only split "X and Y" when Y starts
    -- with a recognized verb. Prevents breaking "get candle and matchbox".
    local sub_commands = {}
    local dropped_filler = false
    for _, part in ipairs(command_parts) do
      local compounds = preprocess.split_compound(part)
      for _, c in ipairs(compounds) do
        -- Tier 1 on each command; a command that is only "please" is dropped
        if politeness.is_filler(c) and (#command_parts > 1 or #compounds > 1) then
          dropped_filler = true
        else
          sub_commands[#sub_commands + 1] = (politeness.strip(c))
        end
      end
    end
    -- "please, thanks" is all filler: keep the line so it still gets a reply
    if #sub_commands == 0 and dropped_filler then
      sub_commands[1] = trimmed
    end

    -- "don't ..." must never run the thing it forbids, so it ends the line:
    -- "don't take it and drop it" does neither. Negated cries for help
    -- ("don't know what to do") are still answered. Runs before the GOAP
    -- shortcut, which would keep only the last command.
    for i, sub in ipairs(sub_commands) do
      if politeness.is_negated(sub) and preprocess.natural_language(sub) ~= "help" then
        for j = #sub_commands, i + 1, -1 do sub_commands[j] = nil end
        sub_commands[i] = "__negated__"
        break
      end
    end

    -- If compound command's last part has a GOAP plan, let GOAP handle everything.
    -- e.g. "get match from matchbox and light candle" → GOAP plans "light candle"
    -- end-to-end, making the first part redundant.
    if #sub_commands > 1 and goal_planner then
      local last = sub_commands[#sub_commands]
      local lv, ln = preprocess.natural_language(last)
      if not lv then lv, ln = preprocess.parse(last) end
      if lv == "light" or lv == "ignite" or lv == "burn" then
        local clean = ln:match("^(.-)%s+with%s+.+$")
        if clean and clean ~= "" then ln = clean end
      end
      -- BUG-084: Resolve pronouns in last sub-command from earlier fragments.
      -- "find a match and light it" → resolve "it" to "match" from first sub-cmd.
      if PRONOUNS[ln] then
        for i = #sub_commands - 1, 1, -1 do
          local pv, pn = preprocess.natural_language(sub_commands[i])
          if not pv then pv, pn = preprocess.parse(sub_commands[i]) end
          if pn and pn ~= "" then
            ln = pn
            break
          end
        end
      end
      local plan = goal_planner.plan(lv, ln, context)
      if plan and #plan > 0 then
        sub_commands = { last }
      end
    end

    -- Issue #16: Detect conditional clauses in compound commands.
    -- "if", "when", "unless" etc. signal clauses we can't handle yet.
    -- Trim everything from the conditional onward and give ONE helpful message.
    if #sub_commands > 1 then
      local conditional_idx = nil
      for ci = 1, #sub_commands do
        local lc = sub_commands[ci]:lower():match("^%s*(.-)%s*$")
        if lc:match("^if%s+") or lc:match("^when%s+") or lc:match("^unless%s+")
            or lc:match("^once%s+") or lc:match("^after%s+you%s+")
            or lc:match("^in%s+case%s+") then
          conditional_idx = ci
          break
        end
      end
      if conditional_idx then
        -- Keep everything before the conditional; drop the rest
        local kept = {}
        for ci = 1, conditional_idx - 1 do
          kept[#kept + 1] = sub_commands[ci]
        end
        if #kept == 0 then
          -- The very first part was conditional — nothing actionable
          print("I can only handle one action at a time. Try the first step on its own.")
          goto continue
        end
        sub_commands = kept
        -- Queue a single helpful message after the kept commands execute
        sub_commands[#sub_commands + 1] = "__conditional_trimmed__"
      end
    end

    local should_quit = false
    -- BUG-066: Safety limit to prevent hanging on pathological multi-command input
    if #sub_commands > 50 then
      print("Error: Too many commands at once (limit: 50). Try breaking them into smaller groups.")
      goto continue
    end
    
    for _, sub_input in ipairs(sub_commands) do
      -- Issue #16: sentinel from conditional trimming
      if sub_input == "__conditional_trimmed__" then
        print("I understood the first part, but I can only do one thing at a time. Try each step separately.")
        goto next_sub
      end

      if sub_input == "__negated__" then
        print("Okay, you hold off.")
        goto next_sub
      end

      -- BUG-084: Drain any active search before processing the next sub-command.
      -- "find a match and light it" — search must complete before "light" runs.
      if search_ok and search_mod and search_mod.is_searching() then
        local drain_limit = 0
        while search_mod.is_searching() and drain_limit < 150 do
          search_mod.tick(context)
          drain_limit = drain_limit + 1
        end
      end

      -- Try natural language preprocessing first (Smithers's parser pipeline)
      if _G.TRACE then io.stderr:write("[TRACE] parsing: " .. tostring(sub_input) .. "\n") end
      local verb, noun = preprocess.natural_language(sub_input)
      if _G.TRACE then io.stderr:write("[TRACE] natural_language => verb=" .. tostring(verb) .. " noun=" .. tostring(noun) .. "\n") end
      if not verb then
        verb, noun = preprocess.parse(sub_input)
        if _G.TRACE then io.stderr:write("[TRACE] parse fallback => verb=" .. tostring(verb) .. " noun=" .. tostring(noun) .. "\n") end
      end
      
      -- "what's this?" asks about the object last touched, if it is still
      -- here; with no such object it means "look around" (#542)
      if WHAT_IS_THIS[(sub_input:lower():gsub("[^%w%s]", ""))] then
        verb, noun = "look", ""
        local recent = context_window and context_window.peek()
        local subject = recent and recent.id or context.last_noun
        if subject then
          local exact_only = context._exact_only
          context._exact_only = true
          if find_visible(context, subject) then
            verb, noun = "examine", subject
          end
          context._exact_only = exact_only
        end
      end

      -- Issue #436: If raw input is just a number, give helpful context message
      if not verb or verb == "" then
        local num = tonumber(sub_input)
        if num then
          -- In E-rated worlds (Wyatt's World), suggest puzzle context
          if context.world and context.world.rating == "E" then
            print("Just the number " .. num .. "? Try 'type " .. num .. "' to enter it on a keypad, or 'look' to see what's around!")
          else
            print("Try 'type " .. num .. "' to enter that number, or 'look' to see what you can interact with.")
          end
          goto next_sub
        end
      end

      if verb == "" then goto next_sub end

      if verb == "quit" then
        should_quit = true
        break
      end

      -- "please" or "could you" alone is not a command. Answer, rather than let
      -- typo correction or Tier 3 guess a verb (#535).
      if not context.verbs[verb] and politeness.is_filler(sub_input) then
        print("What would you like to do? Try 'look', 'feel', or 'help'.")
        goto next_sub
      end

      -- A bare object name ("matchbox", "the mirror") has no verb. Ask, rather
      -- than let typo correction or Tier 3 guess one and act on the object.
      -- Tests the typed words: preprocessing reads "looking glass" as "look glass".
      local name = sub_input:lower():gsub("[^%w%s%-']", ""):match("^%s*(.-)%s*$")
      local first, rest = name:match("^(%S+)%s*(.*)$")
      if not context.verbs[first] then
        if ARTICLES[first] then name = rest end
        if context.registry:names_object(name) then
          print("What do you want to do with the " .. name .. "?")
          context.last_noun = name
          goto next_sub
        end
      end

      -- BUG-060: Context noun resolution — resolve pronouns and empty nouns
      -- Verbs that operate on the room (no noun expected) are excluded.
      local no_noun_verbs = {
        look = true, feel = true, smell = true, listen = true, taste = true,
        inventory = true, i = true, help = true, options = true, time = true, quit = true,
        sleep = true, rest = true, nap = true, wait = true, score = true,
        report_bug = true, injuries = true, injury = true, wounds = true, health = true, appearance = true,
        -- Direction verbs should never inherit a context noun
        north = true, south = true, east = true, west = true,
        up = true, down = true, n = true, s = true, e = true, w = true,
        u = true, d = true, go = true, enter = true, walk = true, run = true,
        climb = true, ascend = true, descend = true,
        -- Tier 5: "back"/"return" handle their own noun semantics
        back = true, ["return"] = true,
        -- #288: goto/teleport should never inherit a context noun
        ["goto"] = true, teleport = true,
        -- Drop/put verbs inherit noun correctly from their own grammar
        drop = true,
        -- BUG-105b: Bare "examine" (no noun) should prompt the player, not
        -- silently fill in a stale context noun that may fail to resolve.
        examine = true, x = true, inspect = true,
      }
      if noun ~= "" and PRONOUNS[noun] and context.last_noun then
        -- Tier 5: discovery references resolve from context window
        if context_window and (noun == "thing i found" or noun == "the thing i found"
            or noun == "one i found" or noun == "the one i found"
            or noun == "what i found" or noun == "item i found"
            or noun == "thing i discovered" or noun == "one i discovered"
            or noun == "the one i discovered") then
          local disc = context_window.last_discovery()
          if disc then
            noun = disc.id
          else
            noun = context.last_noun
          end
        else
          noun = context.last_noun
        end
      elseif noun == "" and not no_noun_verbs[verb] then
        -- Tier 5: bare noun fallback — try last_noun, then context window
        if context.last_noun then
          noun = context.last_noun
        elseif context_window then
          local ctx_obj = context_window.peek()
          if ctx_obj then
            noun = ctx_obj.id
          end
        end
      end

      -- BUG-049, #169: extract "with Y" tool for verbs that use tools
      context.tool_noun = nil
      if verb == "open" or verb == "pry"
          or verb == "light" or verb == "ignite" or verb == "burn" then
        local obj_noun, tool = noun:match("^(.-)%s+with%s+(.+)$")
        if obj_noun and obj_noun ~= "" and tool and tool ~= "" then
          noun = obj_noun
          context.tool_noun = tool
        end
      end

      -- #108: extract "into Y" target for pour and stash on context
      context.pour_target = nil
      if verb == "pour" or verb == "spill" or verb == "dump" then
        local source, target = noun:match("^(.-)%s+into%s+(.+)$")
        if source and source ~= "" and target and target ~= "" then
          noun = source
          context.pour_target = target
        end
      end

      -- #112: extract "in Y" target for wash and stash on context
      context.wash_target = nil
      if verb == "wash" then
        local item, target = noun:match("^(.-)%s+in%s+(.+)$")
        if item and item ~= "" and target and target ~= "" then
          noun = item
          context.wash_target = target
        end
      end

      -- #109: extract "to Y" target for apply/treat and stash on context
      context.apply_target = nil
      if verb == "apply" or verb == "treat" then
        local source, target = noun:match("^(.-)%s+to%s+(.+)$")
        if source and source ~= "" and target and target ~= "" then
          noun = source
          context.apply_target = target
        end
      end

      -- Tier 4: goal-oriented prerequisite planning
      if goal_planner then
        if _G.TRACE then io.stderr:write("[TRACE] GOAP plan: verb=" .. verb .. " noun=" .. noun .. "\n") end
        local goap_ok, plan_or_err = pcall(goal_planner.plan, verb, noun, context)
        if not goap_ok then
          if type(plan_or_err) == "string" and plan_or_err:find("__COMMAND_TIMEOUT__") then
            print("That took longer than expected. Try a simpler command, or type 'help'.")
            _G.print = old_print or _G.print
            debug.sethook()
            goto next_sub
          end
        end
        local plan = goap_ok and plan_or_err or nil
        if _G.TRACE then io.stderr:write("[TRACE] GOAP result: " .. tostring(plan and #plan or "nil") .. " steps\n") end
        if plan then
          if not goal_planner.execute(plan, context) then
            goto next_sub
          end
        end
      end

      -- Capture print output for transcript recording (BUG-060 / report bug)
      local old_print = _G.print
      local response_lines = {}
      _G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
          parts[i] = tostring(select(i, ...))
        end
        local line = table.concat(parts, "\t")
        response_lines[#response_lines + 1] = line
        old_print(...)
      end

      -- Issue #435/#437: Fuzzy verb matching for common typos (lok→look, feal→feel, etc.)
      -- Only fires if exact verb lookup fails. Uses Levenshtein distance.
      local handler = context.verbs[verb]
      if not handler and verb and not ARTICLES[verb] then
        local function levenshtein(a, b)
          local la, lb = #a, #b
          if la == 0 then return lb end
          if lb == 0 then return la end
          local prev = {}
          local curr = {}
          for j = 0, lb do prev[j] = j end
          for i = 1, la do
            curr[0] = i
            for j = 1, lb do
              local cost = (a:sub(i, i) == b:sub(j, j)) and 0 or 1
              curr[j] = math.min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            end
            prev, curr = curr, prev
          end
          return prev[lb]
        end
        
        -- Try fuzzy matching against known verbs (max distance = 2 for verbs ≥4 chars)
        local max_dist = (#verb >= 4) and 2 or 1
        local closest = {}
        local best_dist = max_dist
        
        for known_verb, _ in pairs(context.verbs) do
          -- One-letter shortcuts (n, u, i) are never what a longer word meant
          if #known_verb > 1 and math.abs(#known_verb - #verb) <= max_dist then
            local dist = levenshtein(verb, known_verb)
            if dist > 0 and dist <= best_dist then
              if dist < best_dist then closest = {} end
              best_dist = dist
              closest[#closest + 1] = known_verb
            end
          end
        end
        
        -- Ties must not depend on pairs() order (#519). Aliases share a
        -- handler and count as one choice.
        table.sort(closest)
        local e_rated = rating.is_e_rated(context)
        local choices, harmless, seen = {}, {}, {}
        for _, name in ipairs(closest) do
          local h = context.verbs[name]
          if not seen[h] and not (e_rated and rating.RESTRICTED_VERBS[name]) then
            seen[h] = true
            choices[#choices + 1] = name
          end
          if HARMLESS_VERBS[name] then harmless[#harmless + 1] = name end
        end
        -- Only violent verbs are close: dispatch one so E-rating refuses it
        if #choices == 0 then choices[1] = closest[1] end

        local best_match = nil
        if #harmless == 1 then
          best_match = harmless[1]
        elseif #choices == 1 then
          best_match = choices[1]
        elseif #choices > 1 and #choices <= MAX_TYPO_CHOICES then
          for i, name in ipairs(choices) do choices[i] = "'" .. name .. "'" end
          local last = table.remove(choices)
          print("Did you mean " .. table.concat(choices, ", ") .. " or " .. last .. "?")
          goto record
        end

        if best_match then
          if _G.TRACE then io.stderr:write("[TRACE] fuzzy verb: " .. verb .. " → " .. best_match .. "\n") end
          verb = best_match
          handler = context.verbs[verb]
        end
      end
      
      if handler then
        -- Issue #433/#438/#439: Kid-friendly Easter egg responses in E-rated worlds
        -- Check if the original input was a greeting, MrBeast catchphrase, or frustration phrase
        if context.world and context.world.rating == "E" and verb == "help" then
          local lc = sub_input:lower()
          -- Greetings (#433)
          if lc == "hello" or lc == "hi" or lc == "hi there" or lc == "hey" or lc == "hey there" 
              or lc == "greetings" or lc == "sup" or lc == "whats up" or lc == "yo" then
            print("Hey there! 👋 Ready to explore? Try 'look' to see what's around you!")
            _G.print = old_print
            goto next_sub
          end
          -- MrBeast catchphrases (#438)
          if lc == "subscribe" then
            print("Haha! Wrong app! 😄 But I like your energy! Try 'look' to see what you can do here.")
            _G.print = old_print
            goto next_sub
          end
          if lc == "beast mode" or lc == "lets go" or lc == "let's go" then
            print("BEAST MODE ACTIVATED! 💪 Now try 'examine' to inspect objects around you!")
            _G.print = old_print
            goto next_sub
          end
          if lc == "smash like" or lc == "smash that like" or lc == "hit that bell" then
            print("Save that for YouTube! 😆 Here, try 'search' to find cool stuff!")
            _G.print = old_print
            goto next_sub
          end
          -- Frustration phrases (#439)
          if lc == "im confused" or lc == "i am confused" or lc == "i'm confused" then
            print("No worries! You got this! 🌟 Try 'feel' to explore by touch, or 'options' for hints.")
            _G.print = old_print
            goto next_sub
          end
          if lc == "this is dumb" or lc == "this is stupid" then
            print("Hey, I believe in you! 💪 Every expert was once a beginner. Try 'look' to get started!")
            _G.print = old_print
            goto next_sub
          end
          if lc == "i dont get it" or lc == "dont get it" or lc == "i don't get it" then
            print("That's totally okay! 😊 Try 'options' for a hint, or 'feel' to explore what's nearby.")
            _G.print = old_print
            goto next_sub
          end
          if lc == "im stuck" or lc == "i am stuck" or lc == "i'm stuck" or lc == "im lost" or lc == "i am lost" then
            print("You're not stuck — just taking your time! 🎯 Try 'options' for hints, or 'search' to find clues.")
            _G.print = old_print
            goto next_sub
          end
        end
        
        -- E-rating enforcement: refuse before the dispatch side effects below
        if rating.is_e_rated(context) and rating.RESTRICTED_VERBS[verb] then
          print(rating.refusal())
          _G.print = old_print
          goto next_sub
        end
        if _G.TRACE then io.stderr:write("[TRACE] dispatch handler: " .. verb .. "(" .. noun .. ")\n") end
        context.current_verb = verb
        local h_ok, h_err = pcall(handler, context, noun)
        if not h_ok then
          if type(h_err) == "string" and h_err:find("__COMMAND_TIMEOUT__") then
            print("That took longer than expected. Try a simpler command, or type 'help'.")
          elseif _G.TRACE then
            io.stderr:write("[TRACE] handler error: " .. tostring(h_err) .. "\n")
          end
          _G.print = old_print
          debug.sethook()
          goto next_sub
        end
        if _G.TRACE then io.stderr:write("[TRACE] handler complete: " .. verb .. "\n") end
        -- Sound: fire generic on_verb_{verb} event after successful dispatch
        -- Resolve noun → object so trigger() can check object-specific sounds
        -- before falling back to defaults (WAVE-2 Track 2B)
        if context.sound_manager then
            local sound_obj = nil
            if noun ~= "" and context.registry then
                local bare = noun:match("^%a+%s+(.+)$") or noun
                sound_obj = context.registry:find_by_keyword(bare)
            end
            context.sound_manager:trigger(sound_obj, "on_verb_" .. verb)
        end
        -- BUG-060: Update last_noun after successful handler with a real noun
        -- ("around" in "search around" is not an object)
        if noun ~= "" and noun ~= "around" and not no_noun_verbs[verb] then
          -- Strip prepositions for context: "in wardrobe" → "wardrobe"
          local bare = noun:match("^%a+%s+(.+)$")
          context.last_noun = bare or noun
        end
      elseif context.parser then
        -- Tier 3 fallback: try embedding-based phrase matching
        if _G.TRACE then io.stderr:write("[TRACE] Tier 3 fallback entry: " .. sub_input .. "\n") end
        local parser_fallback = require("engine.parser")
        local t2_ok, t2_result = pcall(parser_fallback.fallback, context.parser, sub_input, context)
        if not t2_ok then
          if type(t2_result) == "string" and t2_result:find("__COMMAND_TIMEOUT__") then
            print("That took longer than expected. Try a simpler command, or type 'help'.")
          end
          _G.print = old_print
          debug.sethook()
          goto next_sub
        end
        local handled = t2_result
        if _G.TRACE then io.stderr:write("[TRACE] Tier 3 fallback result: " .. tostring(handled) .. "\n") end
        if not handled then
          -- Tier 3 failed — restore print and skip
          _G.print = old_print
          goto next_sub
        end
      else
        -- No Tier 3 available -- original behaviour
        local question_words = { what = true, where = true, how = true, who = true, why = true }
        if question_words[verb] then
          print("Try 'feel' to explore by touch, or 'look' if you have light. Type 'help' for a full list of commands.")
        else
          print("That's not something you can do here. Try 'look', 'examine', 'take', or type 'help' for a full list.")
        end
      end

      -- Restore print and record transcript entry
      ::record::
      _G.print = old_print
      if #response_lines > 0 then
        local entry = {
          -- Bug reports should show what the player typed
          input = #sub_commands == 1 and polite_line or sub_input,
          output = table.concat(response_lines, "\n"),
        }
        local transcript = context.transcript
        transcript[#transcript + 1] = entry
        -- Keep only last 100 exchanges
        while #transcript > 100 do
          table.remove(transcript, 1)
        end
      end

      ::next_sub::
    end

    -- Clear the command timeout hook
    debug.sethook()

    if should_quit then
      if context.on_quit then context.on_quit() end
      print("Goodbye.")
      if context.headless then io.write("---END---\n"); io.flush() end
      break
    end

    -- Post-command FSM tick phase: process auto-transitions (burn countdown, etc.)
    local fsm_ok, fsm_mod = pcall(require, "engine.fsm")
    if fsm_ok and fsm_mod and context.registry then
      local tick_targets = {}
      local reg = context.registry
      local room = context.current_room
      -- Room contents + their surface/container contents
      for _, obj_id in ipairs(room and room.contents or {}) do
        tick_targets[#tick_targets + 1] = obj_id
        local obj = reg:get(obj_id)
        if obj and obj.surfaces then
          for _, zone in pairs(obj.surfaces) do
            for _, item_id in ipairs(zone.contents or {}) do
              tick_targets[#tick_targets + 1] = item_id
            end
          end
        end
        if obj and obj.contents then
          for _, item_id in ipairs(obj.contents) do
            tick_targets[#tick_targets + 1] = item_id
          end
        end
      end
      -- Player hands (extract IDs from object instances)
      if context.player then
        for i = 1, 2 do
          local hand = context.player.hands[i]
          if hand then
            tick_targets[#tick_targets + 1] = type(hand) == "table" and hand.id or hand
          end
        end
      end
      -- Tick all FSM objects (legacy on_tick callbacks + threshold checks)
      -- Build environment context from room properties for threshold evaluation
      local env_context = {
          temperature = room and room.temperature or 20,
          wetness = room and room.wetness or 0,
          moisture = room and room.moisture or 0,
          light_level = room and room.light_level or 0,
      }
      for _, obj_id in ipairs(tick_targets) do
        local obj = reg:get(obj_id)
        if obj and obj._state then
          local msg = fsm_mod.tick(reg, obj_id, env_context)
          if msg then
            print(msg)
          end
        end
      end

      -- Timed events engine: each command tick = 360 game seconds
      -- (consistent with SLEEP: 10 ticks per game hour = 3600s / 10 = 360s)
      local SECONDS_PER_TICK = 360
      local timer_msgs = fsm_mod.tick_timers(reg, SECONDS_PER_TICK)
      for _, entry in ipairs(timer_msgs) do
        print(entry.message)
        -- Remove spent consumables from player's hands after auto-transition
        if context.player then
          local obj = reg:get(entry.obj_id)
          if obj and obj._state then
            local st = obj.states and obj.states[obj._state]
            if st and st.terminal and st.consumable then
              for i = 1, 2 do
                local hand = context.player.hands[i]
                local hand_id = hand and (type(hand) == "table" and hand.id or hand)
                if hand_id == entry.obj_id then
                  context.player.hands[i] = nil
                end
              end
              if context.current_room then
                context.current_room.contents[#context.current_room.contents + 1] = entry.obj_id
                obj.location = context.current_room.id
              end
            end
          end
        end
      end
    end

    -- Post-command tick (flame countdown, candle burn, etc.)
    if context.on_tick then
      context.on_tick(context)
    end

    -- Fire propagation tick (#121): spread fire from burning to nearby flammable objects
    local fp_ok, fire_propagation = pcall(require, "engine.fire_propagation")
    if fp_ok and fire_propagation then
      local fire_msgs = fire_propagation.tick(context)
      for _, msg in ipairs(fire_msgs) do
        print(msg)
      end
    end

    -- Creature tick: evaluate behavior for all animate objects
    -- C14: During combat_active, creature tick still runs but wander is suppressed
    -- (suppression handled inside creatures.score_actions via context.combat_active)
    local creature_ok, creature_mod = pcall(require, "engine.creatures")
    if creature_ok and creature_mod then
      local creature_msgs = creature_mod.tick(context)
      for _, msg in ipairs(creature_msgs or {}) do
        print(msg)
      end
    end

    -- Injury tick: advance injury FSMs, accumulate damage, check death
    -- Issue #29: Skip if game_over already set (e.g., sleep bleedout death)
    if not context.game_over
       and context.player and context.player.injuries and #context.player.injuries > 0 then
      local inj_ok, injury_mod = pcall(require, "engine.injuries")
      if inj_ok and injury_mod then
        local msgs, died = injury_mod.tick(context.player)
        for _, msg in ipairs(msgs) do
          print(msg)
        end
        if died then
          print("")
          print("Your injuries have overwhelmed you.")
          print("YOU HAVE DIED.")
          context.game_over = true
        end
      end
    end

    -- Game over check (death by poison, etc.)
    if context.game_over then
      print("Game over. Thanks for playing.")
      if context.headless then io.write("---END---\n"); io.flush() end
      break
    end

    -- Headless response delimiter: marks end of output for this command
    if context.headless then io.write("---END---\n"); io.flush() end

    ::continue::
  end
end

return loop
