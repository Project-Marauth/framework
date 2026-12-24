--- The radio menu's two interactive pieces, both in the framework's cinematic-mono treatment: the channel row (ghost index numeral, letterspaced name, right-flush frequency, hairline underrule) and the boxed-invert footer button. Both sit on `marauth.button.base` for its hover easing and click sounds, so both chain up to its `Init` rather than replacing it, and both read their presentation out of `marauth.radio.settings` so every element stays individually switchable.
---@realm client

DEFINE_BASECLASS("marauth.button.base")

---@class marauth.radio.channel : marauth.button.base
local CHANNEL = {}

function CHANNEL:Init()
    BaseClass.Init(self)

    self:SetText("")
    self:SetCursor("hand")

    self.channel = nil
    self.name = ""
    self.indexText = "00"
end

--- Binds the row to a channel table from the registry and its 1-based position in the list, which becomes the ghost numeral.
---@realm client
---@param channel table Channel table from `marauth.radio.channels`.
---@param index number 1-based list position.
function CHANNEL:SetChannel(channel, index)
    self.channel = channel
    self.name = channel.name
    self.indexText = string.format("%02d", index)
end

function CHANNEL:Paint(width, height)
    local channel = self.channel
    if ( !istable(channel) ) then return end

    local radio = marauth.radio
    local settings = radio.settings

    local reveal = radio:RevealFrac(self)
    if ( reveal <= 0 ) then return end

    local frac = settings.bInvert and self:UpdateHoverFrac() or 0
    local bSelected = self:GetSelected()
    local metrics = radio.metrics
    local slide = ( 1 - reveal ) * metrics.rowSlide
    local centerY = height * 0.5
    local inset = metrics.inset + slide

    local fillWidth = width * frac
    if ( fillWidth > 1 ) then
        marauth.render.Draw(0, 0, 0, fillWidth, height, radio:White(230 * reveal))
    end

    if ( bSelected ) then
        marauth.render.Draw(0, 0, height * 0.15, math.max(1, ScreenScale(1)), height * 0.7, radio:White(200 * reveal))
    end

    local level = Lerp(frac, 255, 0)
    local function shade(alpha)
        return radio:Tint(Color(level, level, level), alpha * reveal)
    end

    local nameX = inset

    if ( settings.bGhost ) then
        draw.SimpleText(self.indexText, "marauth.radio.index", inset, centerY, shade(Lerp(frac, 22, 45)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        surface.SetFont("marauth.radio.index")
        nameX = inset + surface.GetTextSize(self.indexText) + metrics.indexGap
    end

    draw.SimpleText(radio:Letterspace(self.name), "marauth.radio.entry", nameX, centerY, shade(bSelected and 255 or 160), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( settings.bFrequencies ) then
        draw.SimpleText(radio:FormatFrequency(channel.frequency), "marauth.radio.meta", width - metrics.inset - slide, centerY, shade(Lerp(frac, 90, 150)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    if ( !settings.bRules ) then return end

    marauth.render.Draw(0, metrics.inset, height - 1, width - metrics.inset * 2, 1, radio:White(14 * reveal))
end

vgui.Register("marauth.radio.channel", CHANNEL, "marauth.button.base")

--- Boxed-invert footer button: a hairline box with a letterspaced label that fills white and inverts its text on hover.
---@class marauth.radio.button : marauth.button.base
local BUTTON = {}

function BUTTON:Init()
    BaseClass.Init(self)

    self:SetText("")
    self:SetCursor("hand")

    self.label = ""
end

--- Sets the button's label. Deliberately not `SetText`: the base button auto-sizes there, which fights the menu's fixed footer layout.
---@realm client
---@param text string
function BUTTON:SetLabel(text)
    self.label = tostring(text)
end

function BUTTON:Paint(width, height)
    local radio = marauth.radio

    local reveal = radio:RevealFrac(self)
    if ( reveal <= 0 ) then return end

    local frac = radio.settings.bInvert and self:UpdateHoverFrac() or 0

    marauth.render.Draw(0, 0, 0, width, height, radio:White(230 * frac * reveal))
    marauth.render.DrawOutlined(0, 0, 0, width, height, radio:White(Lerp(frac, 40, 0) * reveal), math.max(1, ScreenScale(0.5)))

    local level = Lerp(frac, 200, 0)
    draw.SimpleText(radio:Letterspace(self.label), "marauth.radio.button", width * 0.5, height * 0.5, radio:Tint(Color(level, level, level), 255 * reveal), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.radio.button", BUTTON, "marauth.button.base")
