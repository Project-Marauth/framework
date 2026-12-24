--- The kit's input pieces and dialogs: underline text fields, the search field, and the modal with its confirmation shortcut. Dialogs open over a dimmed backdrop, rise into place, and close on Escape or a click outside.
---@realm client

local kit = marauth.kit

--- Styles a `DTextEntry` as a boxless underline field: light text, a placeholder in faint white, and a hairline that brightens while focused.
---@realm client
---@param entry Panel A `DTextEntry`.
---@param placeholder? string
---@return Panel entry
function kit.StyleEntry(entry, placeholder)
    placeholder = marauth.language:Translate(placeholder)

    entry:SetFont("marauth.kit.body")
    entry:SetTextColor(MARAUTH_COLOR_WHITE)
    entry:SetCursorColor(MARAUTH_COLOR_WHITE)
    entry:SetHighlightColor(MARAUTH_COLOR_WHITE_30)
    entry:SetPaintBackground(false)
    entry:SetDrawLanguageID(false)

    if ( isstring(placeholder) ) then
        entry:SetPlaceholderText(placeholder)
    end

    entry.Paint = kit.PaintEntry

    return entry
end

--- Paints a field styled by `marauth.kit.StyleEntry`.
---@realm client
---@param entry Panel
---@param width number
---@param height number
function kit.PaintEntry(entry, width, height)
    local focus = kit.Hover(entry, entry:HasFocus())
    local hover = kit.Damp(entry.kitFieldHover or 0, entry:IsHovered() and 1 or 0)
    entry.kitFieldHover = hover

    entry:DrawTextEntryText(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE)

    local hint = entry:GetPlaceholderText()
    if ( entry:GetText() == "" and isstring(hint) and hint != "" ) then
        draw.SimpleText(hint, "marauth.kit.body", ScreenScale(1), height / 2, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    marauth.render.Draw(0, 0, height - 1, width, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 + 20 * hover))

    if ( focus > 0.01 ) then
        local lineWide = width * kit.Ease(focus)
        marauth.render.Draw(0, ( width - lineWide ) / 2, height - 1, lineWide, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 200 * focus))
    end
end

--- Docks a labelled field: a micro caption over an underline entry.
---@realm client
---@param parent Panel
---@param caption string
---@param placeholder? string
---@param hint? string Tooltip body explaining what the field accepts.
---@return Panel entry The `DTextEntry`.
function kit.Field(parent, caption, placeholder, hint)
    kit.Caption(parent, caption)

    local entry = parent:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, ScreenScale(1), 0, ScreenScale(5))
    entry:SetTall(ScreenScale(11))
    kit.StyleEntry(entry, placeholder)

    if ( isstring(hint) ) then
        kit.Tip(entry, caption, hint)
    end

    return entry
end

---@class marauth.kit.area : DTextEntry
--- Multi-line field for writing more than a line: the same underline as a kit field, a faint wash while focused, the placeholder at the top, and a height that follows what is written between a minimum and a maximum number of lines, scrolling past that. Fires `OnHeightChanged(tall)` when it grows or shrinks, so whatever holds it can lay out again.
local AREA = {}

--- Pixels between the field's edge and its text, matching the engine's own text inset so the placeholder sits where typing starts.
local AREA_INSET_X = 3
local AREA_INSET_Y = 3

function AREA:Init()
    self:SetMultiline(true)
    self:SetUpdateOnType(true)
    self:SetFont("marauth.kit.body")
    self:SetTextColor(MARAUTH_COLOR_WHITE)
    self:SetCursorColor(MARAUTH_COLOR_WHITE)
    self:SetHighlightColor(MARAUTH_COLOR_WHITE_30)
    self:SetPaintBackground(false)

    self.minLines = 3
    self.maxLines = 8
    self:SetTall(self:GetHeightForLines(self.minLines))
end

--- Sets how many lines the field shows at least and at most before it scrolls.
---@realm client
---@param minLines number
---@param maxLines number
function AREA:SetLines(minLines, maxLines)
    self.minLines = math.max(1, math.floor(minLines))
    self.maxLines = math.max(self.minLines, math.floor(maxLines))
    self.fitKey = nil
    self:FitHeight()
end

--- The height that shows a number of lines.
---@realm client
---@param lines number
---@return number tall
function AREA:GetHeightForLines(lines)
    local _, lineTall = kit.TextSize("Ag", "marauth.kit.body")

    return math.ceil(lines * lineTall + AREA_INSET_Y * 2 + ScreenScale(1))
end

--- Sizes the field to its text, within its line limits, only when the text or the width changed.
---@realm client
function AREA:FitHeight()
    local text = self:GetValue() or ""
    local width = self:GetWide()
    local key = width .. "\0" .. text
    if ( key == self.fitKey ) then return end

    self.fitKey = key

    local lines = width > 0 and #kit.WrapText(text, "marauth.kit.body", width - AREA_INSET_X * 2 - ScreenScale(2)) or 1
    local tall = self:GetHeightForLines(math.Clamp(lines, self.minLines, self.maxLines))
    if ( tall == self:GetTall() ) then return end

    self:SetTall(tall)
    self:InvalidateParent()
    self:OnHeightChanged(tall)
end

--- Called when the field grows or shrinks to fit its text. Override it.
---@realm client
---@param tall number
function AREA:OnHeightChanged(tall)
end

local EntryBase = baseclass.Get("DTextEntry")

function AREA:Think()
    if ( isfunction(EntryBase.Think) ) then
        EntryBase.Think(self)
    end

    self:FitHeight()
end

function AREA:Paint(width, height)
    local focus = kit.Hover(self, self:HasFocus())
    local hover = kit.Damp(self.kitFieldHover or 0, self:IsHovered() and 1 or 0)
    self.kitFieldHover = hover

    if ( focus > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 6 * focus))
    end

    self:DrawTextEntryText(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE)

    local hint = self:GetPlaceholderText()
    if ( self:GetText() == "" and isstring(hint) and hint != "" ) then
        draw.SimpleText(hint, "marauth.kit.body", AREA_INSET_X, AREA_INSET_Y, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    marauth.render.Draw(0, 0, height - 1, width, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 + 20 * hover))

    if ( focus > 0.01 ) then
        local lineWide = width * kit.Ease(focus)
        marauth.render.Draw(0, ( width - lineWide ) / 2, height - 1, lineWide, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 200 * focus))
    end
end

vgui.Register("marauth.kit.area", AREA, "DTextEntry")

--- Docks a labelled multi-line field: a micro caption over a `marauth.kit.area`.
---@realm client
---@param parent Panel
---@param caption? string Omit for a field with no caption, such as a reply box.
---@param placeholder? string
---@param hint? string Tooltip body explaining what the field is for.
---@return Panel area The `marauth.kit.area`.
function kit.TextArea(parent, caption, placeholder, hint)
    placeholder = marauth.language:Translate(placeholder)
    hint = marauth.language:Translate(hint)

    if ( isstring(caption) and caption != "" ) then
        kit.Caption(parent, caption)
    end

    local area = parent:Add("marauth.kit.area")
    area:Dock(TOP)
    area:DockMargin(0, ScreenScale(1), 0, ScreenScale(5))

    if ( isstring(placeholder) ) then
        area:SetPlaceholderText(placeholder)
    end

    if ( isstring(hint) ) then
        kit.Tip(area, isstring(caption) and caption or marauth.language:Get("kit.message"), hint)
    end

    return area
end

--- Docks a search field that reports every keystroke. A small lens sits at its right end.
---@realm client
---@param parent Panel
---@param placeholder? string Defaults to the phrase for "Search".
---@param onChange fun(text: string)
---@return Panel entry The `DTextEntry`.
function kit.Search(parent, placeholder, onChange)
    local entry = parent:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, 0, 0, ScreenScale(4))
    entry:SetTall(ScreenScale(11))
    entry:SetUpdateOnType(true)
    kit.StyleEntry(entry, placeholder or marauth.language:Get("kit.search"))

    entry.OnValueChange = function(this, value)
        if ( isfunction(onChange) ) then
            onChange(string.Trim(value or ""))
        end
    end

    entry.Paint = function(this, width, height)
        kit.PaintEntry(this, width, height)

        local size = ScreenScale(4)
        local x = width - size - ScreenScale(1)
        local y = height / 2 - size / 2 - ScreenScale(0.5)
        local color = ColorAlpha(MARAUTH_COLOR_WHITE, 70 + 120 * ( this.kitHover or 0 ))

        marauth.render.DrawCircleOutlined(x + size * 0.42, y + size * 0.42, size * 0.84, color, 1)
        surface.SetDrawColor(color)
        surface.DrawLine(x + size * 0.72, y + size * 0.72, x + size, y + size)
    end

    return entry
end

---@class marauth.kit.backdrop : EditablePanel
--- Full-screen dim behind a dialog. Clicking it closes the dialog; it fades with the dialog it hosts.
local BACKDROP = {}

function BACKDROP:Init()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self.openFrac = 0
    self.bClosing = false
end

function BACKDROP:Think()
    self.openFrac = kit.Damp(self.openFrac, self.bClosing and 0 or 1, MARAUTH_KIT_DAMP_FAST)

    if ( self.bClosing and self.openFrac <= 0.02 ) then
        self:Remove()
        return
    end

    local dialog = self.dialog
    if ( !IsValid(dialog) ) then return end

    dialog:SetAlpha(255 * self.openFrac)

    local x = ( self:GetWide() - dialog:GetWide() ) / 2
    local y = ( self:GetTall() - dialog:GetTall() ) / 2 + ( 1 - kit.Ease(self.openFrac) ) * ScreenScale(4)
    dialog:SetPos(math.floor(x), math.floor(y))
end

function BACKDROP:OnMousePressed()
    if ( IsValid(self.dialog) ) then
        self.dialog:Close()
    end
end

function BACKDROP:OnKeyCodePressed(key)
    if ( key == KEY_ESCAPE and IsValid(self.dialog) ) then
        self.dialog:Close()
    end
end

function BACKDROP:Paint(width, height)
    marauth.render().Rect(0, 0, width, height):Color(0, 0, 0, 150 * self.openFrac):Draw()
end

vgui.Register("marauth.kit.backdrop", BACKDROP, "EditablePanel")

---@class marauth.kit.modal : EditablePanel
--- A dialog: near-black body, hairline outline, letterspaced heading over a fading rule, and a close link in the corner. Dock content into it; the padding is already set.
local MODAL = {}

function MODAL:Init()
    kit.KeepDockOrder(self)
    self:DockPadding(ScreenScale(8), ScreenScale(18), ScreenScale(8), ScreenScale(8))

    self.closeButton = vgui.Create("marauth.kit.inline", self)
    self.closeButton:SetAction(marauth.language:Get("kit.close"))

    self.closeButton:SetCallback(function()
        self:Close()
    end)
end

--- Sets the heading, letterspaced here.
---@realm client
---@param text string
function MODAL:SetHeading(text)
    self.heading = kit.Spaced(text)
end

--- Closes the dialog with its fade, then removes it. Safe to call more than once.
---@realm client
function MODAL:Close()
    if ( self.bClosing ) then return end

    self.bClosing = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    if ( isfunction(self.OnClose) ) then
        self:OnClose()
    end

    local backdrop = self:GetParent()
    if ( IsValid(backdrop) and backdrop.dialog == self ) then
        backdrop.bClosing = true
        return
    end

    self:Remove()
end

function MODAL:OnKeyCodePressed(key)
    if ( key != KEY_ESCAPE ) then return end

    self:Close()
end

function MODAL:PerformLayout(width, height)
    if ( !IsValid(self.closeButton) ) then return end

    self.closeButton:SetPos(width - ScreenScale(6) - self.closeButton:GetWide(), ScreenScale(5))
end

function MODAL:Paint(width, height)
    marauth.render.Draw(4, 0, 0, width, height, MARAUTH_COLOR_BLACK_90)
    marauth.render.DrawOutlined(4, 0, 0, width, height, MARAUTH_COLOR_WHITE_10, 1)

    if ( isstring(self.heading) ) then
        draw.SimpleText(self.heading, "marauth.kit.section", ScreenScale(8), ScreenScale(9.5), MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    kit.Rule(ScreenScale(4), ScreenScale(14), width - ScreenScale(8), MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.kit.modal", MODAL, "EditablePanel")

--- Opens a dialog over a dimmed backdrop and returns it for content to be docked into.
---@realm client
---@param title string
---@param wide number Pixels.
---@param tall number Pixels.
---@return Panel modal
function kit.Modal(title, wide, tall)
    local backdrop = vgui.Create("marauth.kit.backdrop")
    backdrop:MakePopup()
    backdrop:SetKeyboardInputEnabled(true)

    local modal = backdrop:Add("marauth.kit.modal")
    modal:SetSize(math.min(wide, ScrW() - ScreenScale(16)), math.min(tall, ScrH() - ScreenScale(16)))
    modal:SetHeading(title)
    modal:SetAlpha(0)
    modal.OnMousePressed = function() end

    backdrop.dialog = modal
    backdrop:Think()

    return modal
end

--- Opens a two-action confirmation dialog. Nothing happens unless the confirming action is picked.
---@realm client
---@param title string
---@param body string
---@param confirmText string
---@param accent? Color Accent of the confirming action; defaults to the error red.
---@param onConfirm fun()
---@return Panel modal
function kit.Confirm(title, body, confirmText, accent, onConfirm)
    local wide = math.min(ScreenScale(170), ScrW() * 0.9)
    local lines = kit.WrapText(body, "marauth.kit.body", wide - ScreenScale(16))
    local _, lineTall = kit.TextSize("A", "marauth.kit.body")

    local modal = kit.Modal(title, wide, ScreenScale(46) + math.max(1, #lines) * lineTall)

    kit.Body(modal, body, MARAUTH_COLOR_WHITE_70)

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(11))

    local cancel = kit.Action(row, marauth.language:Get("kit.cancel"), function()
        modal:Close()
    end)

    cancel:Dock(LEFT)
    cancel:DockMargin(0, 0, ScreenScale(3), 0)

    local confirm = kit.Action(row, confirmText, function()
        modal:Close()

        if ( isfunction(onConfirm) ) then
            onConfirm()
        end
    end, { accent = accent or MARAUTH_COLOR_ERROR })

    confirm:Dock(FILL)

    row.PerformLayout = function(_, width)
        cancel:SetWide(math.floor(width * 0.35))
    end

    return modal
end
