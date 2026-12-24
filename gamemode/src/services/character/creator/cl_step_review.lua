DEFINE_BASECLASS("marauth.create.step")

--- The confirmation step (`marauth.create.step.review`): the finished character at full height with their name set beneath them. Takes the whole screen rather than the form column, because there is nothing left to choose here and the point of the screen is the body itself, wearing everything that was picked.
---@class marauth.create.step.review : marauth.create.step
local PANEL = {}

PANEL.framing = "hero"
PANEL.bFullWidth = true
PANEL.bFillHeight = true

--- Builds the name card, which ignores the mouse so the mannequin behind it can still be turned.
---@realm client
function PANEL:Build()
    self.card = vgui.Create("Panel", self)
    self.card:SetMouseInputEnabled(false)
    self.card.Paint = function(_, width, height) self:PaintCard(width, height) end
end

--- Re-reads the name and faction onto the card.
---@realm client
function PANEL:Refresh()
    local session = self:GetSession()
    if ( !istable(session) ) then return end

    self.displayName = string.upper(string.Trim(session.name or ""))

    local faction = marauth.create:GetFaction(session)
    local factionName = istable(faction) and marauth.language:Translate(faction.name or faction.Name) or nil

    self.displayFaction = marauth.typography.LetterSpace(isstring(factionName) and factionName or marauth.language:Get("character.common.unaffiliated"))
end

--- Draws the card straight on the stage: the name large over a pool of shade, flanked by hairlines that fade outward, with the faction letterspaced beneath.
---@realm client
---@param width number Card width in pixels.
---@param height number Card height in pixels.
function PANEL:PaintCard(width, height)
    local kit = marauth.kit
    local name = self.displayName or ""
    local nameY = height * 0.4

    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_60, MARAUTH_MATERIAL_GRADIENT_RADIAL)

    draw.SimpleText(name, "marauth.main.display", width / 2, nameY, MARAUTH_COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local nameWide = kit.TextSize(name, "marauth.main.display")
    local gap = ScreenScale(6)
    local ruleWide = math.max(0, math.min(ScreenScale(40), ( width - nameWide ) / 2 - gap))

    marauth.render.DrawMaterial(0, width / 2 - nameWide / 2 - gap - ruleWide, nameY, ruleWide, 1, MARAUTH_COLOR_WHITE_30, MARAUTH_MATERIAL_GRADIENT_RIGHT)
    marauth.render.DrawMaterial(0, width / 2 + nameWide / 2 + gap, nameY, ruleWide, 1, MARAUTH_COLOR_WHITE_30, MARAUTH_MATERIAL_GRADIENT_LEFT)

    draw.SimpleText(self.displayFaction or "", "marauth.kit.nav", width / 2, height * 0.82, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Anchors the card to the bottom of the step. Deliberately does not call the base layout: this step is sized to fill by the creator rather than measured from its children.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    local cardWidth = math.min(ScreenScale(220), width)
    local cardHeight = ScreenScale(36)

    self.card:SetSize(cardWidth, cardHeight)
    self.card:SetPos(math.floor(( width - cardWidth ) / 2), height - cardHeight)
end

vgui.Register("marauth.create.step.review", PANEL, "marauth.create.step")

marauth.create:RegisterStep({
    id = "review",
    order = 50,
    panel = "marauth.create.step.review",
    title = "@character.review.tab",
})
