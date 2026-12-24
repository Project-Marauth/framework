--- User configuration for the progression HUD, surfaced in the F1 settings tab under "Interface". Both are client-only: the ticker and the banner are drawn locally in response to values the server already sent, so nothing here needs to leave the machine.
---@realm client

local CATEGORY = "@progression.category.interface"

-- The floating gain ticker and the level banner together. Off means progression only exists in the tab, which is a reasonable preference for someone who finds numbers on the screen distracting.
marauth.option:Add("progression.hudFeedback", "boolean", true, {
    networked     = false,
    category      = CATEGORY,
    name          = "@progression.option.hudfeedback",
    order         = 60,
})

-- Separate from the visuals, because the chime is the part most likely to wear out its welcome first.
marauth.option:Add("progression.levelSounds", "boolean", true, {
    networked     = false,
    category      = CATEGORY,
    name          = "@progression.option.levelsound",
    order         = 61,
})
