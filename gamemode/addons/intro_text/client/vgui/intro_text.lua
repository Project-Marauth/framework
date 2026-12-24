local PANEL = {}

local FADE_IN = 2
local HOLD_TIME = 6
local FADE_OUT = 2
local TITLE_ALPHA = 235
local SUBTITLE_ALPHA = 160
local SUBTITLE_COLOR = Color(255, 255, 255, 160)
local SHADOW_COLOR = Color(0, 0, 0, 125)

--- Initialises the intro text panel, replaces any existing one, and sizes it to the screen.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.introText) ) then
        marauth.ui.introText:Remove()
    end

    marauth.ui.introText = self

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:SetZPos(32000)

    self.startTime = CurTime()
    self.fadeOutAt = self.startTime + FADE_IN + HOLD_TIME

    self:BuildLabels()
end

--- Builds the title and subtitle labels and starts their fade-in animations.
---@realm client
function PANEL:BuildLabels()
    self.title = vgui.Create("marauth.text", self)
    self.title:SetFont("marauth.introtext.title")
    self.title:SetTextColor(MARAUTH_COLOR_WHITE)
    self.title:SetExpensiveShadow(2, SHADOW_COLOR)
    self.title:SetText("")
    self.title:SetAlpha(0)
    self.title:AlphaTo(TITLE_ALPHA, FADE_IN, 0.2)

    self.subtitle = vgui.Create("marauth.text", self)
    self.subtitle:SetFont("marauth.introtext.subtitle")
    self.subtitle:SetTextColor(SUBTITLE_COLOR)
    self.subtitle:SetExpensiveShadow(2, SHADOW_COLOR)
    self.subtitle:SetText("")
    self.subtitle:SetAlpha(0)
    self.subtitle:AlphaTo(SUBTITLE_ALPHA, FADE_IN, 0.2)
end

--- Sets the title and subtitle text on the panel and re-lays out the labels.
---@realm client
---@param title string|nil Primary title text.
---@param subtitle string|nil Secondary subtitle text.
function PANEL:SetIntroText(title, subtitle)
    if ( !IsValid(self.title) or !IsValid(self.subtitle) ) then return end

    self.title:SetText(isstring(title) and title or "")
    self.title:SizeToContents()

    self.subtitle:SetText(isstring(subtitle) and subtitle or "")
    self.subtitle:SizeToContents()

    self:InvalidateLayout(true)
    self:LayoutText()
end

--- Positions the title and subtitle labels centred on the screen.
---@realm client
function PANEL:LayoutText()
    if ( !IsValid(self.title) or !IsValid(self.subtitle) ) then return end

    local centerX = ScrW() * 0.5
    local centerY = ScrH() * 0.5

    self.title:SetPos(centerX - self.title:GetWide() * 0.5, centerY - self.title:GetTall())
    self.subtitle:SetPos(centerX - self.subtitle:GetWide() * 0.5, centerY)
end

function PANEL:PerformLayout(width, height)
    self:LayoutText()
end

function PANEL:Think()
    if ( CurTime() < self.fadeOutAt ) then return end

    if ( !self.bFadingOut ) then
        self.bFadingOut = true

        if ( IsValid(self.title) ) then self.title:AlphaTo(0, FADE_OUT, 0) end
        if ( IsValid(self.subtitle) ) then self.subtitle:AlphaTo(0, FADE_OUT, 0) end
    end

    if ( CurTime() >= self.fadeOutAt + FADE_OUT ) then
        self:Remove()
    end
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.introtext", PANEL, "EditablePanel")

--- Create and display the intro text panel for the given map. Skips maps that have no intro registered so unknown maps stay silent. The panel fades in, holds, then fades out before removing itself.
---@realm client
---@param map? string Map name; defaults to the current map.
function marauth.introText:Show(map)
    if ( !self:HasMapIntro(map) ) then return end

    local data = self:GetMapIntro(map)
    if ( !istable(data) ) then return end

    local panel = vgui.Create("marauth.introtext")
    if ( !IsValid(panel) ) then return end

    panel:SetIntroText(marauth.language:Translate(data.title), marauth.language:Translate(data.subtitle))
end
