--- Progression feedback on the HUD: floating gain tickers, standing banners and skill advances delegated to the above-VGUI cinematic. Everything rides the client hooks `cl_net.lua` already re-fires, so nothing new crosses the network.
---@realm client

---@class marauth.progression.hud
--- Owns the ticker queue and the current banner. Both are plain state read once per frame by the paint hook.
---@field entries table Live ticker entries, oldest first.
---@field banner table|nil The banner currently showing, if any.
marauth.progression.hud = marauth.progression.hud or {}
marauth.progression.hud.entries = marauth.progression.hud.entries or {}

local hud = marauth.progression.hud
local ui = marauth.progression.ui

-- Seconds a ticker entry lives, and how far it drifts upward over that life.
local TICKER_LIFETIME = 2.5
local TICKER_RISE = 40

-- Seconds a banner holds before it fades.
local BANNER_LIFETIME = 5

-- Hard cap on the queue. A staff member granting a million experience across five skills should not be able to paper the screen; the oldest entries fall off instead.
local TICKER_MAX = 6

--- Whether progression feedback should draw at all this frame. Suppressed with the HUD, while the F1 menu owns the screen, and while an interaction dial is running, because the dial sits in the same part of the screen and is the more urgent of the two.
---@realm client
---@return boolean bVisible
function hud:ShouldDraw()
    if ( !marauth.option:Get("progression.hudFeedback", true) ) then return false end
    if ( !IsValid(marauth.client) ) then return false end
    if ( IsValid(marauth.ui.tab) ) then return false end
    if ( istable(marauth.interactionHUD) and marauth.interactionHUD:IsActive() ) then return false end

    return hook.Run("HUDShouldDraw", "CHudHealth") != false
end

--- Queues one floating gain. Anything that did not actually move a whole point is dropped, so rounding noise never reaches the screen.
---@realm client
---@param text string
---@param color Color
function hud:Push(text, color)
    if ( !isstring(text) or text == "" ) then return end

    self.entries[#self.entries + 1] = {
        text  = text,
        color = IsColor(color) and color or MARAUTH_COLOR_GRAY_LIGHT,
        born  = CurTime(),
    }

    while ( #self.entries > TICKER_MAX ) do
        table.remove(self.entries, 1)
    end
end

--- Raises a banner, superseding whatever is on screen. A milestone always outranks the level that carried it, because arriving at a capability is the more interesting half of the same instant.
---@realm client
---@param eyebrow string Letterspaced here.
---@param title string
---@param color Color
---@param bPriority? boolean Whether this may replace a banner raised the same frame.
function hud:Raise(eyebrow, title, color, bPriority)
    if ( istable(self.banner) and self.banner.bPriority and !bPriority ) then return end

    self.banner = {
        eyebrow   = ui.Spaced(eyebrow),
        title     = title,
        color     = IsColor(color) and color or MARAUTH_COLOR_WHITE,
        born      = CurTime(),
        bPriority = bPriority == true,
    }
end

--- Plays the level or milestone chime, honouring the sound toggle.
---@realm client
---@param sound string
function hud:EmitChime(sound)
    if ( !marauth.option:Get("progression.levelSounds", true) ) then return end
    if ( !IsValid(marauth.client) ) then return end

    marauth.client:EmitSound(sound, 60, 100, 0.5, CHAN_STATIC)
end

--- Draws the ticker column. Entries stack upward from the anchor so three quick container searches read as three gains rather than one flickering line.
---@realm client
function hud:PaintTicker()
    local now = CurTime()
    local x = ScrW() * 0.5
    local y = ScrH() * 0.72

    for i = #self.entries, 1, -1 do
        local entry = self.entries[i]
        local age = now - entry.born

        if ( age >= TICKER_LIFETIME ) then
            table.remove(self.entries, i)
            continue
        end

        local frac = age / TICKER_LIFETIME

        local alpha = 255 * ( 1 - math.max(0, ( frac - 0.33 ) / 0.67 ) )
        local offset = ( #self.entries - i ) * ScreenScale(9)

        draw.SimpleText(entry.text, "marauth.progression.ticker", x, y - offset - frac * TICKER_RISE, ColorAlpha(entry.color, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- Draws the banner: a letterspaced eyebrow over the new standing, with the hairline rules the rest of the tab uses.
---@realm client
function hud:PaintBanner()
    local banner = self.banner
    if ( !istable(banner) ) then return end

    local age = CurTime() - banner.born
    if ( age >= BANNER_LIFETIME ) then
        self.banner = nil
        return
    end

    local alpha = 255 * math.Clamp(age / 0.2, 0, 1) * math.Clamp(BANNER_LIFETIME - age, 0, 1)

    local x = ScrW() * 0.5
    local y = ScrH() * 0.28

    draw.SimpleText(banner.eyebrow, "marauth.progression.section", x, y, ColorAlpha(banner.color, alpha * 0.8), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(banner.title, "marauth.progression.banner", x, y + ScreenScale(9), ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    surface.SetFont("marauth.progression.banner")
    local ruleWidth = math.max(surface.GetTextSize(banner.title), ScreenScale(60)) * 0.5 + ScreenScale(6)

    marauth.render.Draw(0, x - ruleWidth, y + ScreenScale(16), ruleWidth * 2, 1, ColorAlpha(banner.color, alpha * 0.35))
end

--- One frame of progression feedback.
---@realm client
function hud:Paint()
    if ( !self:ShouldDraw() ) then return end

    self:PaintTicker()
    self:PaintBanner()
end

-- ---------------------------------------------------------------------------
-- Sources
-- ---------------------------------------------------------------------------

hook.Add("OnSkillXPChanged", "marauth.progression.hud.ticker", function(character, skillID, xp, previous)
    local skill = marauth.progression.skill:Get(skillID)
    if ( !skill ) then return end

    local delta = math.floor(( tonumber(xp) or 0 ) - ( tonumber(previous) or 0 ))
    if ( delta <= 0 ) then return end

    marauth.progression.hud:Push(marauth.language:Get("progression.ticker.gain", ui.Number(delta), skill.name), skill.color)
end)

-- Practice rides the same queue in a paler line, so a gain that has not become experience yet never reads as one.
hook.Add("OnSkillPracticeChanged", "marauth.progression.hud.ticker", function(character, skillID, value, previous)
    local skill = marauth.progression.skill:Get(skillID)
    if ( !skill ) then return end

    local delta = math.floor(( tonumber(value) or 0 ) - ( tonumber(previous) or 0 ))
    if ( delta <= 0 ) then return end

    marauth.progression.hud:Push(marauth.language:Get("progression.ticker.practice", ui.Number(delta), skill.name), ColorAlpha(skill.color or MARAUTH_COLOR_GRAY_LIGHT, 150))
end)

-- Pools ride the same queue: loyalty is paid by the same actions that pay a skill, and hiding one half of that would break the link the ticker exists to show.
hook.Add("OnPointsChanged", "marauth.progression.hud.ticker", function(character, poolID, value, previous)
    local pool = marauth.progression.points:Get(poolID)
    if ( !pool ) then return end

    local delta = math.floor(( tonumber(value) or 0 ) - ( tonumber(previous) or 0 ))
    if ( delta == 0 ) then return end

    local sign = delta > 0 and "+" or "-"
    marauth.progression.hud:Push(marauth.language:Get("progression.ticker.pool", sign, ui.Number(math.abs(delta)), pool.label), delta > 0 and pool.color or MARAUTH_COLOR_ERROR)
end)

-- Faction standing rides the same queue, so experience earned a little at a time during a shift is seen as it lands instead of only at the next level.
hook.Add("OnFactionXPChanged", "marauth.progression.hud.ticker", function(character, faction, xp, previous)
    if ( !istable(faction) ) then return end

    local delta = math.floor(( tonumber(xp) or 0 ) - ( tonumber(previous) or 0 ))
    if ( delta <= 0 ) then return end

    marauth.progression.hud:Push(marauth.language:Get("progression.ticker.gain", ui.Number(delta), faction.name or faction.id), faction.color)
end)

hook.Add("OnSkillLevelUp", "marauth.progression.hud.banner", function(character, skillID, level, previous)
    local cinematic = marauth.progression.cinematic
    if ( istable(cinematic) and isfunction(cinematic.QueueAdvance) ) then
        cinematic:QueueAdvance(character, skillID, level, previous)
        return
    end

    if ( !IsValid(marauth.client) or character != marauth.client:GetCharacter() ) then return end
    if ( !isnumber(level) or level <= ( tonumber(previous) or 0 ) ) then return end

    local skill = marauth.progression.skill:Get(skillID)
    if ( !skill ) then return end

    marauth.progression.hud:Raise(marauth.language:Get("progression.banner.skill"), marauth.language:Get("progression.banner.level", skill.name, level), skill.color)
    marauth.progression.hud:EmitChime(MARAUTH_SOUNDS_PROGRESSION_LEVEL)
end)

hook.Add("OnFactionLevelUp", "marauth.progression.hud.banner", function(character, faction, level, previous)
    if ( !istable(faction) or level <= ( tonumber(previous) or 0 ) ) then return end

    marauth.progression.hud:Raise(marauth.language:Get("progression.banner.standing"), marauth.language:Get("progression.banner.level", faction.name or faction.id, level), faction.color)
    marauth.progression.hud:EmitChime(MARAUTH_SOUNDS_PROGRESSION_LEVEL)
end)

hook.Add("OnSkillMilestoneReached", "marauth.progression.hud.banner", function(character, skillID, milestone)
    if ( !istable(milestone) or milestone.bHidden ) then return end

    local cinematic = marauth.progression.cinematic
    if ( istable(cinematic) and isfunction(cinematic.ContainsMilestone)
        and cinematic:ContainsMilestone(character, skillID, milestone) ) then return end

    local skill = marauth.progression.skill:Get(skillID)

    marauth.progression.hud:Raise(marauth.language:Get("progression.banner.milestone"), marauth.language:Translate(milestone.name), skill and skill.color, true)
    marauth.progression.hud:EmitChime(MARAUTH_SOUNDS_PROGRESSION_MILESTONE)
end)

hook.Add("OnPointTierChanged", "marauth.progression.hud.banner", function(character, poolID, tier, previousTier)
    if ( !istable(tier) ) then return end

    local pool = marauth.progression.points:Get(poolID)
    if ( !pool ) then return end

    if ( istable(previousTier) and tier.threshold <= previousTier.threshold ) then return end

    marauth.progression.hud:Raise(marauth.language:Translate(pool.name), marauth.language:Translate(tier.name), tier.color or pool.color)
    marauth.progression.hud:EmitChime(MARAUTH_SOUNDS_PROGRESSION_LEVEL)
end)

hook.Add("HUDPaintShaded", "marauth.progression.hud", function()
    marauth.progression.hud:Paint()
end)
