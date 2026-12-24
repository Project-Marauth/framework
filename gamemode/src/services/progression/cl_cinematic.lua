--- Skill advancement feedback rendered above VGUI without capturing input.
---@realm client

---@class marauth.progression.cinematic
---@field queue table Pending advances, coalesced by skill and character.
---@field current table|nil The advance being presented.
marauth.progression.cinematic = marauth.progression.cinematic or {}
marauth.progression.cinematic.queue = marauth.progression.cinematic.queue or {}

local cinematic = marauth.progression.cinematic
local LIFETIME = 4.8

--- Returns an eased reveal after an optional delay.
---@param age number
---@param delay number
---@param duration number
---@return number
local function Reveal(age, delay, duration)
    local fraction = math.Clamp((age - delay) / duration, 0, 1)
    return 1 - (1 - fraction) ^ 3
end

--- Draws a soft RNDX shadow sized to a centered text line and faded with its reveal.
---@param text string
---@param font string
---@param x number
---@param y number
---@param alpha number
local function PaintTextShadow(text, font, x, y, alpha)
    surface.SetFont(font)
    local width, height = surface.GetTextSize(text)
    local color = ColorAlpha(MARAUTH_COLOR_BLACK, alpha * 0.45)

    marauth.render.Rect(x - width * 0.5, y - height * 0.5 + ScreenScale(0.5), width, height):Rad(height):Color(color):Shadow(ScreenScale(5.8), ScreenScale(1), 0, 0, true):Draw()
end

--- Queues a local character's upward skill transition, including every visible milestone crossed.
---@param character CHARACTER
---@param skillID string
---@param level number
---@param previous number
function cinematic:QueueAdvance(character, skillID, level, previous)
    if ( !IsValid(marauth.client) or character != marauth.client:GetCharacter() ) then return end
    if ( !isnumber(level) or !isnumber(previous) or level <= previous ) then return end

    local skill = marauth.progression.skill:Get(skillID)
    if ( !skill ) then return end

    local entry

    for i = 1, #self.queue do
        local pending = self.queue[i]
        if ( pending.character == character and pending.skillID == skillID ) then
            entry = pending
            break
        end
    end

    if ( !entry ) then
        entry = {
            character = character,
            skillID = skillID,
            previous = previous,
        }

        self.queue[#self.queue + 1] = entry
    end

    entry.level = level
    entry.previous = math.min(entry.previous, previous)
    entry.name = marauth.language:Translate(skill.name)
    entry.color = skill.color
    entry.eyebrow = marauth.typography.LetterSpace(marauth.language:Get("progression.banner.skill"))
    entry.previousLabel = marauth.typography.LetterSpace(marauth.language:Get("progression.level", entry.previous))
    entry.levelLabel = marauth.typography.LetterSpace(marauth.language:Get("progression.level", level))
    entry.milestones = {}

    for _, milestone in ipairs(marauth.progression.skill:GetMilestones(skillID)) do
        if ( !milestone.bHidden and milestone.kind != "proficiency"
            and milestone.level > entry.previous and milestone.level <= level ) then
            entry.milestones[#entry.milestones + 1] = marauth.language:Translate(milestone.name)
        end
    end
end

--- Whether a milestone is already included in a queued or visible skill celebration.
---@param character CHARACTER
---@param skillID string
---@param milestone table
---@return boolean
function cinematic:ContainsMilestone(character, skillID, milestone)
    local current = self.current
    if ( current and current.character == character and current.skillID == skillID
        and milestone.level > current.previous and milestone.level <= current.level ) then
        return true
    end

    for i = 1, #self.queue do
        local entry = self.queue[i]
        if ( entry.character == character and entry.skillID == skillID
            and milestone.level > entry.previous and milestone.level <= entry.level ) then
            return true
        end
    end

    return false
end

--- Draws short rules growing outward from the advancement heading.
---@param entry table
---@param age number
---@param x number
---@param y number
---@param width number
---@param alpha number
function cinematic:PaintRules(entry, age, x, y, width, alpha)
    local reveal = Reveal(age, 0, 0.55)
    surface.SetFont("marauth.progression.section")
    local gap = surface.GetTextSize(entry.eyebrow) * 0.5 + ScreenScale(5)
    local ruleWidth = math.max(0, width * 0.5 - gap) * reveal
    local color = ColorAlpha(entry.color, alpha * 0.3)

    marauth.render.Draw(0, x - gap - ruleWidth, y - ScreenScale(17), ruleWidth, 1, color)
    marauth.render.Draw(0, x + gap, y - ScreenScale(17), ruleWidth, 1, color)

    local sweep = Reveal(age, 0.15, 1.1)
    local glintWidth = ScreenScale(5) * (1 - sweep)
    local glintColor = ColorAlpha(MARAUTH_COLOR_WHITE, alpha * (1 - sweep) * 0.7)
    local offset = gap + ruleWidth * sweep

    marauth.render.Draw(0, x - offset - glintWidth, y - ScreenScale(17), glintWidth, 1, glintColor)
    marauth.render.Draw(0, x + offset, y - ScreenScale(17), glintWidth, 1, glintColor)
end

--- Reveals each title glyph with staggered upward motion and settling letter spacing.
---@param entry table
---@param age number
---@param x number
---@param y number
---@param width number
---@param alpha number
function cinematic:PaintTitle(entry, age, x, y, width, alpha)
    local font = "marauth.progression.cinematic.title"
    local title = marauth.kit.Ellipsize(entry.name, font, width)
    surface.SetFont(font)

    if ( entry.displayTitle != title or entry.displayScreenHeight != ScrH() ) then
        entry.displayTitle = title
        entry.displayScreenHeight = ScrH()
        entry.glyphs = {}
        entry.titleWidth = 0

        for _, codepoint in utf8.codes(title) do
            local text = utf8.char(codepoint)
            local glyphWidth = surface.GetTextSize(text)
            entry.glyphs[#entry.glyphs + 1] = { text = text, width = glyphWidth }
            entry.titleWidth = entry.titleWidth + glyphWidth
        end
    end

    local tracking = ScreenScale(1) * (1 - Reveal(age, 0.1, 0.8))
    local left = x - (entry.titleWidth + tracking * (#entry.glyphs - 1)) * 0.5

    PaintTextShadow(title, font, x, y, alpha * Reveal(age, 0.1, 0.8))

    for i = 1, #entry.glyphs do
        local glyph = entry.glyphs[i]
        local reveal = Reveal(age, 0.1 + (i - 1) * 0.025, 0.45)
        local glyphY = y + ScreenScale(4) * (1 - reveal)

        draw.SimpleText(glyph.text, font, left, glyphY, ColorAlpha(MARAUTH_COLOR_WHITE, alpha * reveal), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        left = left + glyph.width + tracking
    end
end

--- Reveals the skill name, crossfades its level and announces new capabilities below it.
---@param entry table
---@param age number
---@param x number
---@param y number
---@param width number
---@param alpha number
function cinematic:PaintContent(entry, age, x, y, width, alpha)
    local levelReveal = Reveal(age, 0.4, 0.5)
    local contentWidth = width - ScreenScale(12)

    PaintTextShadow(entry.eyebrow, "marauth.progression.section", x, y - ScreenScale(17), alpha * 0.65)
    PaintTextShadow(entry.levelLabel, "marauth.progression.tier", x, y + ScreenScale(14), alpha * levelReveal * 0.85)

    draw.SimpleText(entry.eyebrow, "marauth.progression.section", x, y - ScreenScale(17), ColorAlpha(entry.color, alpha * 0.65), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    self:PaintTitle(entry, age, x, y, contentWidth, alpha)

    draw.SimpleText(entry.previousLabel, "marauth.progression.tier", x, y + ScreenScale(14) - ScreenScale(3) * levelReveal, ColorAlpha(entry.color, alpha * (1 - levelReveal) * 0.65), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(entry.levelLabel, "marauth.progression.tier", x, y + ScreenScale(14) + ScreenScale(3) * (1 - levelReveal), ColorAlpha(entry.color, alpha * levelReveal * 0.85), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if ( #entry.milestones == 0 ) then return end

    local milestoneReveal = Reveal(age, 0.85, 0.4)
    local detail = entry.milestones[1]
    if ( #entry.milestones > 1 ) then
        detail = marauth.language:Get("progression.cinematic.more", detail, #entry.milestones - 1)
    end

    local label = marauth.kit.Ellipsize(marauth.language:Get("progression.cinematic.unlocked", detail), "marauth.progression.meta", contentWidth)
    PaintTextShadow(label, "marauth.progression.meta", x, y + ScreenScale(25), alpha * milestoneReveal * 0.7)
    draw.SimpleText(label, "marauth.progression.meta", x, y + ScreenScale(25), ColorAlpha(entry.color, alpha * milestoneReveal * 0.7), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Advances the presentation queue and renders above menus, clearing feedback belonging to another character.
function cinematic:Paint()
    local character = IsValid(marauth.client) and marauth.client:GetCharacter() or nil

    for i = #self.queue, 1, -1 do
        if ( self.queue[i].character != character ) then
            table.remove(self.queue, i)
        end
    end

    if ( self.current and self.current.character != character ) then
        self.current = nil
    end

    if ( gui.IsGameUIVisible() ) then
        if ( self.current ) then
            self.current.born = self.current.born + RealFrameTime()
        end

        return
    end

    local now = RealTime()
    if ( self.current and now - self.current.born >= LIFETIME ) then
        self.current = nil
    end

    if ( !self.current and #self.queue > 0 ) then
        self.current = table.remove(self.queue, 1)
        self.current.born = now
        marauth.progression.hud:EmitChime(#self.current.milestones > 0 and MARAUTH_SOUNDS_PROGRESSION_MILESTONE or MARAUTH_SOUNDS_PROGRESSION_LEVEL)
    end

    local entry = self.current
    if ( !entry or !marauth.option:Get("progression.hudFeedback", true) ) then return end

    local age = now - entry.born
    local exit = Reveal(age, LIFETIME - 0.6, 0.6)
    local alpha = 255 * Reveal(age, 0, 0.25) * (1 - exit)
    local width = math.min(ScreenScale(130), ScrW() * 0.8)
    local x = ScrW() * 0.5
    local y = ScrH() * 0.25 + ScreenScale(3) * (1 - Reveal(age, 0, 0.5)) - ScreenScale(4) * exit

    self:PaintRules(entry, age, x, y, width, alpha)
    self:PaintContent(entry, age, x, y, width, alpha)
end

hook.Add("PostRenderVGUI", "marauth.progression.cinematic", function()
    marauth.progression.cinematic:Paint()
end)
