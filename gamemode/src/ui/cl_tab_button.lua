DEFINE_BASECLASS("marauth.button.base")

--- Rail button for the F1 menu: a bare line glyph with no box behind it. Hovering brightens it and slides its name in to its left; the open tab's glyph is full white with a short bar on its left. A badge count sits on its corner as a numbered disc.
---@class marauth.tab.button : marauth.button.base
local PANEL = {}

AccessorFunc(PANEL, "icon", "Icon")

--- Seconds between two reads of a badge's count, which may run a hook.
local BADGE_INTERVAL = 0.25

--- Seconds the ring off a badge takes after its count goes up.
local BADGE_RING_TIME = 0.9

--- Initialises the button with no label, the fallback cog icon and an empty badge.
---@realm client
function PANEL:Init()
    self:SetText("")
    self:SetIcon("icon16/cog.png")

    self.badgeCount = 0
    self.badgeNext = 0
    self.badgeRaisedAt = -BADGE_RING_TIME
    self.activeFrac = 0
end

--- Sets the fallback icon drawn when the button's glyph is missing, as a material or a material path. Resolved once here rather than on every paint.
---@realm client
---@param value string|IMaterial
function PANEL:SetIcon(value)
    self.icon = value

    self.iconMaterial = marauth.ui:GetMaterial(value)
end

--- Sets the line glyph the button draws (see `marauth.glyph`).
---@realm client
---@param name? string
function PANEL:SetGlyph(name)
    self.glyph = isstring(name) and name != "" and name or nil
end

--- Sets the name that slides in beside the button while it is hovered.
---@realm client
---@param title string
function PANEL:SetTitle(title)
    self.spacedTitle = marauth.kit.Spaced(marauth.language:Translate(title or ""))
end

--- Sets where the button's badge count comes from, a function returning a number or nil. A count above zero draws a numbered disc in the button's corner, and a ring goes off it whenever the count rises, so news reaches a player who has the menu open on another tab.
---@realm client
---@param source? fun(): number|nil
function PANEL:SetBadgeSource(source)
    self.badgeSource = isfunction(source) and source or nil
    self.badgeNext = 0
end

--- Polls the badge source at `BADGE_INTERVAL` and stamps the ring time when the count rises.
---@realm client
function PANEL:Think()
    if ( !self.badgeSource or RealTime() < ( self.badgeNext or 0 ) ) then return end

    self.badgeNext = RealTime() + BADGE_INTERVAL

    local bCalled, count = pcall(self.badgeSource)
    count = bCalled and math.max(0, math.floor(tonumber(count) or 0)) or 0

    if ( count > ( self.badgeCount or 0 ) ) then
        self.badgeRaisedAt = RealTime()
    end

    self.badgeCount = count
end

--- Draws the badge disc and the ring that marks a rising count.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintBadge(width, height)
    local count = self.badgeCount or 0
    if ( count <= 0 ) then return end

    local text = count > 99 and "99+" or tostring(count)
    local size = math.max(math.floor(height * 0.34), ScreenScale(5.5))
    local x = width - size * 0.45
    local y = size * 0.45

    local ring = ( RealTime() - ( self.badgeRaisedAt or -BADGE_RING_TIME ) ) / BADGE_RING_TIME
    if ( ring < 1 ) then
        marauth.render.DrawCircleOutlined(x, y, size + ScreenScale(6) * ring, ColorAlpha(MARAUTH_COLOR_WHITE, 160 * ( 1 - ring )), 1)
    end

    marauth.render.DrawCircle(x, y, size, MARAUTH_COLOR_WHITE)
    draw.SimpleText(text, "marauth.kit.meta", x, y, MARAUTH_COLOR_BLACK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Draws the hover glow and the glyph, brightened by hover and the open state.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local hover = marauth.kit.Hover(self, self:IsHovered())
    self.activeFrac = marauth.kit.Damp(self.activeFrac or 0, self:GetSelected() and 1 or 0)

    local active = self.activeFrac
    local size = math.floor(math.min(width, height) * 0.5)
    local alpha = math.max(Lerp(hover, 95, 235), Lerp(active, 0, 255))
    local cx, cy = width / 2, height / 2

    if ( hover > 0.01 ) then
        marauth.render().Rect(0, 0, width, height):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(255, 255, 255, 14 * hover):Draw()
    end

    marauth.glyph:DrawCentered(self.glyph or "", cx, cy, size, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), self.iconMaterial)
end

--- Draws the open-tab bar, the badge and the sliding hover title outside the button's left edge.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintOver(width, height)
    local hover = self.kitHover or 0
    local active = self.activeFrac or 0

    if ( active > 0.01 ) then
        local barTall = math.floor(height * 0.5 * marauth.kit.Ease(active))
        marauth.render.Draw(0, 0, math.floor(( height - barTall ) / 2), math.max(2, math.floor(ScreenScale(0.6))), barTall, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * active))
    end

    self:PaintBadge(width, height)

    if ( hover <= 0.01 or !self.spacedTitle ) then return end

    local bClipping = DisableClipping(true)
    local slide = ( 1 - marauth.kit.Ease(hover) ) * ScreenScale(3)

    draw.SimpleText(self.spacedTitle, "marauth.kit.meta", -ScreenScale(4) + slide, height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, 230 * hover), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    DisableClipping(bClipping)
end

vgui.Register("marauth.tab.button", PANEL, "marauth.button.base")
