--- Registers the Credits page under F1 Help and retains its film-credits presentation, linked contributors, staggered reveal, and optional auto-roll.
---@realm client

hook.Remove("CreateTabButtons", "marauth.tab.buttons.credits")

hook.Add("CreateHelpTabs", "marauth.help.credits", function(tabs)
    tabs[#tabs + 1] = {
        id = "credits",
        title = "@credits.tab.title",
        panel = "marauth.tab.credits",
        order = 100,
    }
end)

-- Letterspacing and the staggered reveal cascade live on `marauth.typography` (`src/ui/cl_typography.lua`) so this tab and the character selection screen share one implementation. Resolved through thin locals because the framework UI files load after addons are registered but before any of this paints.
local function LetterSpace(text)
    return marauth.typography.LetterSpace(text)
end

local function SetRevealIndex(panel, index)
    marauth.typography.SetRevealIndex(panel, index)
end

local function GetRevealFrac(panel)
    return marauth.typography.GetRevealFrac(panel)
end

-- ---------------------------------------------------------------------------
-- Section header: ghost index number, letterspaced title, hairline rules
-- ---------------------------------------------------------------------------

---@class marauth.credits.header : DPanel
local HEADER = {}

HEADER.SetRevealIndex = SetRevealIndex
HEADER.GetRevealFrac = GetRevealFrac

function HEADER:Init()
    self:SetTall(ScreenScale(18))
    self:SetMouseInputEnabled(false)
end

--- Binds the header to a section title and its 1-based index (rendered as the ghost "01" numeral).
---@realm client
---@param title string Section title.
---@param number number 1-based section index.
function HEADER:SetInfo(title, number)
    self.spacedTitle = LetterSpace(marauth.language:Translate(title))
    self.numberText = string.format("%02d", number)
end

function HEADER:Paint(width, height)
    if ( !isstring(self.spacedTitle) ) then return end

    local a = self:GetRevealFrac()
    if ( a <= 0 ) then return end

    local yOffset = (1 - a) * ScreenScale(3)
    local centerY = height / 2 + yOffset

    surface.SetFont("marauth.credits.ghost")
    local ghostWidth = surface.GetTextSize(self.numberText)
    draw.SimpleText(self.numberText, "marauth.credits.ghost", 0, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, 15 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    surface.SetFont("marauth.credits.section")
    local titleWidth = surface.GetTextSize(self.spacedTitle)
    draw.SimpleText(self.spacedTitle, "marauth.credits.section", width / 2, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, 153 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local gap = ScreenScale(6)
    local ruleColor = ColorAlpha(MARAUTH_COLOR_WHITE, 26 * a)
    local leftStart = ghostWidth + gap
    local leftEnd = width / 2 - titleWidth / 2 - gap
    local rightStart = width / 2 + titleWidth / 2 + gap

    if ( leftEnd > leftStart ) then
        marauth.render.Draw(0, leftStart, centerY, leftEnd - leftStart, 1, ruleColor)
    end

    marauth.render.Draw(0, rightStart, centerY, width - rightStart, 1, ruleColor)
end

vgui.Register("marauth.credits.header", HEADER, "DPanel")

-- ---------------------------------------------------------------------------
-- Entry row: centered name/role; URL rows sweep an underline and crossfade
-- ---------------------------------------------------------------------------

--- One credit entry in film-credit typography. Rows without a URL are inert (no mouse input, no hover sounds); URL rows underline-sweep beneath the name and crossfade the role line into the link on hover.
---@class marauth.credits.row : marauth.button.base
local ROW = {}

ROW.SetRevealIndex = SetRevealIndex
ROW.GetRevealFrac = GetRevealFrac

function ROW:Init()
    self:SetText("")
end

--- Binds the row to a credit entry and configures its height and interactivity from the entry's fields.
---@realm client
---@param entry table Entry record from `marauth.credits` (`name`, optional `role` and `url`).
function ROW:SetEntry(entry)
    self.entry = entry
    self.role = isstring(entry.role) and marauth.language:Translate(entry.role) or nil
    self:SetTall((isstring(entry.role) or isstring(entry.url)) and ScreenScale(20) or ScreenScale(12))

    local bClickable = isstring(entry.url)
    self:SetMouseInputEnabled(bClickable)
    self:SetCursor(bClickable and "hand" or "arrow")
end

--- Opens the entry's URL in the Steam overlay.
---@realm client
function ROW:DoClick()
    if ( !istable(self.entry) or !isstring(self.entry.url) ) then return end

    gui.OpenURL(self.entry.url)
end

function ROW:Paint(width, height)
    local entry = self.entry
    if ( !istable(entry) ) then return end

    local a = self:GetRevealFrac()
    if ( a <= 0 ) then return end

    local frac = self:UpdateHoverFrac()
    local yOffset = (1 - a) * ScreenScale(3)
    local bSubLine = isstring(entry.role) or isstring(entry.url)
    local nameY = height * (bSubLine and 0.34 or 0.5) + yOffset

    draw.SimpleText(entry.name, "marauth.credits.name", width / 2, nameY, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if ( isstring(entry.url) ) then
        surface.SetFont("marauth.credits.name")
        local nameWidth, nameTall = surface.GetTextSize(entry.name)

        draw.SimpleText("\xE2\x86\x92", "marauth.credits.role", width / 2 + nameWidth / 2 + ScreenScale(2), nameY, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 60, 200) * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local lineWidth = nameWidth * frac
        if ( lineWidth > 1 ) then
            marauth.render.Draw(0, (width - lineWidth) / 2, nameY + nameTall / 2 + 1, lineWidth, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 178 * a))
        end
    end

    if ( !bSubLine ) then return end

    local subY = height * 0.72 + yOffset
    if ( isstring(entry.role) ) then
        draw.SimpleText(self.role, "marauth.credits.role", width / 2, subY, ColorAlpha(MARAUTH_COLOR_WHITE, 128 * (1 - frac) * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if ( isstring(entry.url) and frac > 0 ) then
        draw.SimpleText(entry.url, "marauth.credits.url", width / 2, subY, ColorAlpha(MARAUTH_COLOR_WHITE, 204 * frac * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

vgui.Register("marauth.credits.row", ROW, "marauth.button.base")

-- ---------------------------------------------------------------------------
-- Centered line: reusable for the tagline and the closing wordmark card
-- ---------------------------------------------------------------------------

---@class marauth.credits.line : DPanel
local LINE = {}

LINE.SetRevealIndex = SetRevealIndex
LINE.GetRevealFrac = GetRevealFrac

function LINE:Init()
    self:SetMouseInputEnabled(false)
end

--- Configures the line's text, font, alpha, height, and optional letterspacing.
---@realm client
---@param text string The text to render.
---@param font string Font name.
---@param alpha number Text alpha (0-255).
---@param tall number Panel height in pixels.
---@param bLetterspace? boolean Apply the letterspacing treatment.
function LINE:SetLine(text, font, alpha, tall, bLetterspace)
    self.text = bLetterspace and LetterSpace(text) or text
    self.font = font
    self.alpha = alpha
    self:SetTall(tall)
end

function LINE:Paint(width, height)
    if ( !isstring(self.text) ) then return end

    local a = self:GetRevealFrac()
    if ( a <= 0 ) then return end

    local yOffset = (1 - a) * ScreenScale(3)
    draw.SimpleText(self.text, self.font, width / 2, height / 2 + yOffset, ColorAlpha(MARAUTH_COLOR_WHITE, self.alpha * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.credits.line", LINE, "DPanel")

-- ---------------------------------------------------------------------------
-- Roll button: boxed-invert toggle for the end-title auto-scroll
-- ---------------------------------------------------------------------------

local ROLL_LABEL = "credits.button.roll"
local STOP_LABEL = "credits.button.stop"

local labelKey = nil
local labelGeneration = nil
local labelText = nil

---@class marauth.credits.rollbutton : marauth.button.base
local BUTTON = {}

AccessorFunc(BUTTON, "pTabPanel", "TabPanel")

function BUTTON:Init()
    self:SetText("")
    self:SetSize(ScreenScale(30), ScreenScale(9))
    self:SetCursor("hand")
end

--- Toggles the owning tab's auto-roll.
---@realm client
function BUTTON:DoClick()
    local tab = self:GetTabPanel()
    if ( !IsValid(tab) ) then return end

    tab:ToggleRoll()
end

function BUTTON:Paint(width, height)
    local frac = self:UpdateHoverFrac()
    local tab = self:GetTabPanel()
    local bActive = IsValid(tab) and tab.bRolling == true

    local fill = bActive and 230 or Lerp(frac, 0, 200)
    if ( fill > 0 ) then
        marauth.render.Draw(2, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, fill))
    end

    marauth.render.DrawOutlined(2, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 102, 200)))

    local textColor = fill > 100 and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE
    local key = bActive and STOP_LABEL or ROLL_LABEL
    if ( labelKey != key or labelGeneration != marauth.language.generation ) then
        labelKey = key
        labelGeneration = marauth.language.generation
        labelText = LetterSpace(marauth.language:Get(key))
    end

    draw.SimpleText(labelText, "marauth.credits.button", width / 2, height / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.credits.rollbutton", BUTTON, "marauth.button.base")

-- ---------------------------------------------------------------------------
-- Tab panel
-- ---------------------------------------------------------------------------

---@class marauth.tab.credits : EditablePanel
--- Tab panel rendering the credit sections as a staggered-reveal film-credits column with an optional auto-roll.
local PANEL = {}

function PANEL:Init()
    self:DockPadding(ScreenScale(48), 0, ScreenScale(48), 0)

    self.scroll = self:Add("DScrollPanel")
    self.scroll:Dock(FILL)
    self.scroll:GetVBar():SetWide(0)

    self.rollButton = self:Add("marauth.credits.rollbutton")
    self.rollButton:SetTabPanel(self)
    self.rollButton:SetZPos(10)

    self:BuildSections()
end

function PANEL:PerformLayout(width, height)
    self.rollButton:SetPos(width - ScreenScale(48) - self.rollButton:GetWide(), ScreenScale(2))
end

--- Starts or stops the end-title auto-roll.
---@realm client
function PANEL:ToggleRoll()
    self.bRolling = !self.bRolling
    self.fExpectedScroll = self.scroll:GetVBar():GetScroll()
end

--- Drives the auto-roll: advances the scroll each frame, stops at the bottom, and yields to the player the moment they scroll manually. Also hides the roll button when everything fits on screen.
---@realm client
function PANEL:Think()
    local bCanScroll = self.scroll:GetCanvas():GetTall() > self.scroll:GetTall()
    self.rollButton:SetVisible(bCanScroll)

    if ( !self.bRolling ) then return end

    if ( !bCanScroll ) then
        self.bRolling = false
        return
    end

    local vbar = self.scroll:GetVBar()
    local current = vbar:GetScroll()

    if ( self.fExpectedScroll != nil and math.abs(current - self.fExpectedScroll) > ScreenScale(2) ) then
        self.bRolling = false
        return
    end

    local maxScroll = self.scroll:GetCanvas():GetTall() - self.scroll:GetTall()

    local speedUpKeyActive = input.IsKeyDown(KEY_DOWN)

    local target = math.min(current + FrameTime() * ScreenScale(speedUpKeyActive and 100 or 10), maxScroll)

    vbar:SetScroll(target)
    self.fExpectedScroll = target

    if ( target >= maxScroll ) then
        self.bRolling = false
    end
end

--- Adds a fixed-height invisible spacer to the scroll column.
---@realm client
---@param tall number Spacer height in pixels.
function PANEL:AddSpacer(tall)
    local spacer = self.scroll:Add("DPanel")
    spacer:Dock(TOP)
    spacer:SetTall(tall)
    spacer:SetPaintBackground(false)
    spacer:SetMouseInputEnabled(false)
end

--- Rebuilds the scroll column from the current `marauth.credits` registry contents: tagline, sections, and the closing wordmark card.
---@realm client
function PANEL:BuildSections()
    if ( !IsValid(self.scroll) ) then return end

    self.scroll:Clear()

    local revealIndex = 0
    local function nextIndex()
        revealIndex = revealIndex + 1
        return revealIndex - 1
    end

    local sections = marauth.credits:GetOrdered()
    if ( sections[1] == nil ) then
        local empty = self.scroll:Add("marauth.credits.line")
        empty:Dock(TOP)
        empty:SetLine(marauth.language:Get("credits.empty"), "marauth.credits.tagline", 102, ScreenScale(16))
        return
    end

    local tagline = self.scroll:Add("marauth.credits.line")
    tagline:Dock(TOP)
    tagline:DockMargin(0, ScreenScale(2), 0, ScreenScale(2))
    tagline:SetLine(marauth.language:Get("credits.tagline"), "marauth.credits.tagline", 102, ScreenScale(10))
    tagline:SetRevealIndex(nextIndex())

    for i, section in ipairs(sections) do
        local header = self.scroll:Add("marauth.credits.header")
        header:Dock(TOP)
        header:DockMargin(0, ScreenScale(4), 0, ScreenScale(2))
        header:SetInfo(section.title, i)
        header:SetRevealIndex(nextIndex())

        for _, entry in ipairs(section.entries) do
            local row = self.scroll:Add("marauth.credits.row")
            row:Dock(TOP)
            row:DockMargin(0, 0, 0, ScreenScale(1))
            row:SetEntry(entry)
            row:SetRevealIndex(nextIndex())
        end
    end

    self:AddSpacer(ScreenScale(10))

    local wordmark = self.scroll:Add("marauth.credits.line")
    wordmark:Dock(TOP)
    wordmark:SetLine("Marauth", "marauth.credits.wordmark", 51, ScreenScale(24), true)
    wordmark:SetRevealIndex(nextIndex())

    local closer = self.scroll:Add("marauth.credits.line")
    closer:Dock(TOP)
    closer:SetLine(marauth.language:Get("credits.closer"), "marauth.credits.section", 90, ScreenScale(10), true)
    closer:SetRevealIndex(nextIndex())

    self:AddSpacer(ScreenScale(12))
end

--- Transparent paint; the framework tab paints the chrome.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
end

vgui.Register("marauth.tab.credits", PANEL, "EditablePanel")
