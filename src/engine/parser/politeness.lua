-- engine/parser/politeness.lua
-- Parser Tier 1: removes conversational wording from the start and end of a
-- command, so later tiers see only the command. Pure functions, no dependencies.
-- See docs/architecture/engine/parser/parser-tier-1-politeness.md

local politeness = {}

-- Lua patterns, matched against lowercased text. Within a list, a longer
-- phrase must come before any shorter phrase that begins it.
local GREETINGS = {
    "hello there", "hey there", "hi there", "hello", "hey", "hi", "okay", "ok", "yo",
}

local POLITE_STARTS = {
    "i wonder if i can", "maybe i should", "i think i'?ll", "is it possible to",
    "would you mind", "would you", "could you", "can you", "will you",
    "would u", "could u", "can u", "will u",
    "can i", "could i", "may i", "should i",
    "let me", "lemme", "try to", "attempt to",
    "please", "kindly", "maybe", "perhaps",
}

local WISHES = {
    "i would like to know", "i'?d like to know", "i want to know", "i need to know",
    "i would like to", "i'?d like to", "i want to", "i need to",
    "i want", "i need", "i'?ll",
    "i'?m gonna", "i wanna", "i gotta", "gonna", "wanna", "gotta",
}

local NEGATIONS = { "^don'?t%s", "^do%s+not%s", "^never%s" }

local ENDINGS = { "thank you", "thanks", "please", "for me", "if you would" }

-- These verbs take free text: "write please" is about the word "please"
local FREE_TEXT_VERBS = { say = true, write = true, type = true, inscribe = true }

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function words_pattern(phrase)
    return (phrase:gsub(" ", "%%s+"))
end

-- Remove the first phrase of the list that opens the text, if words remain
local function strip_start(text, phrases)
    local lower = text:lower()
    for _, phrase in ipairs(phrases) do
        local _, stop = lower:find("^" .. words_pattern(phrase))
        -- Whole words only: "hi" must not match "hit" or "hi-hat"
        if stop and (stop == #lower or lower:find("^[%s,!]", stop + 1)) then
            -- "can i find X" is a search; Tier 2 turns it into one
            if phrase == "can i" and lower:find("^%s+find%f[^%w]", stop + 1) then
                return text
            end
            local rest = text:sub(stop + 1):gsub("^[%s,!]+", "")
            -- Stop at the longest phrase: "hey there" must not leave "there"
            if rest == "" then return text end
            return rest
        end
    end
    return text
end

local function strip_end(text)
    local lower = text:lower()
    for _, phrase in ipairs(ENDINGS) do
        local before = lower:match("^(.-)[%s,]+" .. words_pattern(phrase) .. "[%.!%?]*$")
        if before and before ~= "" then
            local quoted = select(2, before:gsub('"', "")) % 2 == 1
            local bare_for_me = phrase == "for me" and not before:find("%S%s+%S")
            if not (quoted or bare_for_me or FREE_TEXT_VERBS[before]) then
                return text:sub(1, #before)
            end
        end
    end
    return text
end

--- Softeners, requests and hedges at the start: "could you", "let me"
function politeness.strip_politeness(text)
    return strip_start(text, POLITE_STARTS)
end

--- Stated wishes at the start: "I want to", "I'd like to know"
function politeness.strip_preambles(text)
    return strip_start(text, WISHES)
end

--- True when a command says what not to do: "don't open the door"
function politeness.is_negated(command)
    local text = trim(command):lower()
    for _, pattern in ipairs(NEGATIONS) do
        if text:find(pattern) then return true end
    end
    return false
end

--- "open it but don't touch it" is two commands; put a comma between them
function politeness.split_negations(line)
    for _, join in ipairs({ "but", "and" }) do
        local pattern = ",?%s+" .. join .. "%s+"
        local start, stop = line:lower():find(pattern)
        while start do
            local rest = line:sub(stop + 1)
            if politeness.is_negated((politeness.strip(rest))) then
                line = line:sub(1, start - 1) .. ", " .. rest
            end
            start, stop = line:lower():find(pattern, start + 1)
        end
    end
    return line
end

--- strip(input) -> command, changed
--- Repeats until nothing more can be removed. Never returns an empty command
--- for non-empty input.
function politeness.strip(input)
    if not input then return "", false end
    local original = trim(input)
    local text = original
    repeat
        local previous = text
        text = strip_start(text, GREETINGS)
        text = politeness.strip_politeness(text)
        text = politeness.strip_preambles(text)
        text = strip_end(text)
    until text == previous
    return text, text ~= original
end

local COURTESY = {}
for _, list in ipairs({ GREETINGS, POLITE_STARTS, WISHES, ENDINGS }) do
    for _, phrase in ipairs(list) do COURTESY[#COURTESY + 1] = "^" .. words_pattern(phrase) end
end

--- True when a command is nothing but courtesy: "please", "could you",
--- "thank you, please"
function politeness.is_filler(command)
    local text = trim(command):lower()
    if text == "" then return false end
    repeat
        local length = 0
        for _, pattern in ipairs(COURTESY) do
            local _, stop = text:find(pattern)
            -- Longest whole-word match
            if stop and stop > length
                and (stop == #text or text:find("^[%s,!%.%?]", stop + 1)) then
                length = stop
            end
        end
        if length == 0 then return false end
        text = text:sub(length + 1):gsub("^[%s,!%.%?]+", "")
    until text == ""
    return true
end

return politeness
