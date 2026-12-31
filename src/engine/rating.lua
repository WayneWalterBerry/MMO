-- engine/rating.lua
-- E-rating enforcement: the verbs that rating="E" worlds refuse.

local M = {}

-- Aliases sharing a handler with one of these are refused too (verbs/init.lua).
M.RESTRICTED_VERBS = {
    -- Direct violence verbs
    attack = true, fight = true, kill = true,
    harm = true, hurt = true, injure = true, wound = true,

    -- Blunt trauma (hit + aliases)
    hit = true, punch = true, kick = true, slap = true,
    bash = true, bonk = true, thump = true, smack = true,
    bang = true, whack = true, headbutt = true,

    -- Sharp weapons (stab, cut, slash + aliases)
    stab = true, jab = true, pierce = true, stick = true,
    cut = true, slice = true, nick = true,
    slash = true,

    -- Self-harm
    prick = true,

    -- Fire-based violence (burn has crafting uses, but not in E-worlds)
    burn = true,
}

local REFUSALS = {
    "Whoa! This is a friendly zone. Try exploring instead!",
    "No fighting here! Try looking around or solving a puzzle.",
    "Let's keep this fun and friendly! What else can you try?",
    "That's not how we solve puzzles here! Try examining things.",
}

function M.is_e_rated(ctx)
    return ctx ~= nil and ctx.world ~= nil and ctx.world.rating == "E"
end

function M.refusal()
    return REFUSALS[math.random(#REFUSALS)]
end

return M
