--- Client-side command autocomplete preview for the chatbox. When the text entry starts with a command prefix (`/`, `!`), a compact floating panel docks just outside the chatbox listing matching commands (fuzzy-filtered live as you type) with their arguments and description. Once a command word is committed it expands to show every argument and highlights the one the caret is on. The panel sits outside the chatbox bounds so the recent message log is never covered, and can be docked Top / Right / Bottom (persisted). Data comes from `marauth.command:GetSuggestions`; the entry panel in `cl_ui_box.lua` drives it through the `marauth.chatbox` preview API defined at the bottom of this file.
---@realm client

local PREVIEW_DATA_PATH = "marauth/chat_preview.json"
local ROW_PADDING = 5

local DOCK_ORDER = { "top", "right", "bottom" }
local DOCK_GLYPH = {
    top    = "▲",
    right  = "▶",
    bottom = "▼",
}

--- Draws pagination buttons using the shared preview palette.
local function PaintPageButton(panel, width, height)
    if ( panel:IsHovered() and panel:IsEnabled() ) then
        marauth.render.Draw(2, 0, 0, width, height, MARAUTH_COLOR_WHITE_10)
    end
end

-- Cached text height per font so layout maths stay cheap across frames.
local fontHeights = {}
local function TextHeight(font)
    if ( fontHeights[font] ) then return fontHeights[font] end

    surface.SetFont(font)
    local _, h = surface.GetTextSize("Wg")
    fontHeights[font] = h

    return h
end

-- ---------------------------------------------------------------------------
-- Row: a single command entry (usage line + description, optionally expanded
-- into a per-argument breakdown when the command word is committed).
-- ---------------------------------------------------------------------------
local PANEL = {}

function PANEL:Init()
    self:SetMouseInputEnabled(true)
    self.bSelected = false
    self.bExpanded = false
    self.argIndex = 0
end

--- Binds a command definition to this row and recomputes its height.
---@param def table Command definition from the registry.
---@param bExpanded boolean Whether to show the per-argument breakdown.
---@param argIndex number Active argument index to highlight (0 for none).
function PANEL:SetCommand(def, bExpanded, argIndex)
    self.def = def
    self.bExpanded = bExpanded == true
    self.argIndex = argIndex or 0

    local tall = ROW_PADDING * 2 + TextHeight("marauth.chat.text.bold")
    if ( isstring(def.description) and def.description != "" ) then
        tall = tall + 1 + TextHeight("marauth.chat.command.desc")
    end

    if ( self.bExpanded and istable(def.arguments) ) then
        for i = 1, #def.arguments do
            tall = tall + 2 + TextHeight("marauth.chat.command.meta")
        end
    end

    self:SetTall(tall)
end

function PANEL:SetSelected(bSelected)
    self.bSelected = bSelected == true
end

function PANEL:DoClick()
    if ( !istable(self.def) ) then return end

    if ( IsValid(self.preview) ) then
        self.preview:Complete(self.def)
    else
        marauth.chatbox:CompleteWith(self.def)
    end
end

function PANEL:OnMousePressed(key)
    if ( key != MOUSE_LEFT ) then return end

    self:DoClick()
end

-- Renders the `/name <arg> [arg]` usage line, colouring the active argument with the accent colour.
function PANEL:PaintUsage(x, y)
    local def = self.def

    surface.SetFont("marauth.chat.text.bold")
    surface.SetTextColor(MARAUTH_COLOR_WHITE)
    surface.SetTextPos(x, y)
    surface.DrawText("/" .. def.name)

    local nameW = surface.GetTextSize("/" .. def.name)
    local cursorX = x + nameW

    if ( !istable(def.arguments) ) then return end

    surface.SetFont("marauth.chat.text")

    for i = 1, #def.arguments do
        local argDef = def.arguments[i]
        if ( !istable(argDef) ) then continue end

        local argName = argDef.name or ("arg" .. i)
        local token = argDef.optional and ("[" .. argName .. "]") or ("<" .. argName .. ">")

        local color = argDef.optional and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_60
        if ( i == self.argIndex ) then color = MARAUTH_COLOR_INFO end

        cursorX = cursorX + 5
        surface.SetTextColor(color)
        surface.SetTextPos(cursorX, y + 1)
        surface.DrawText(token)

        cursorX = cursorX + surface.GetTextSize(token)
    end
end

function PANEL:Paint(width, height)
    if ( !istable(self.def) ) then return end

    if ( self.bSelected ) then
        marauth.render.Draw(2, 0, 0, width, height, MARAUTH_COLOR_WHITE_10)
        marauth.render.Draw(0, 0, 0, 2, height, MARAUTH_COLOR_INFO)
    end

    local x = 8
    local y = ROW_PADDING

    self:PaintUsage(x, y)

    if ( isstring(self.def.category) and self.def.category != "" and width > ScreenScale(170) ) then
        draw.SimpleText(marauth.typography.Upper(marauth.language:Translate(self.def.category)), "marauth.chat.command.meta", width - 8, y + 2, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_RIGHT)
    end

    y = y + TextHeight("marauth.chat.text.bold")

    if ( isstring(self.def.description) and self.def.description != "" ) then
        y = y + 1
        draw.SimpleText(marauth.language:Translate(self.def.description), "marauth.chat.command.desc", x, y, MARAUTH_COLOR_WHITE_40)
        y = y + TextHeight("marauth.chat.command.desc")
    end

    if ( !self.bExpanded or !istable(self.def.arguments) ) then return end

    for i = 1, #self.def.arguments do
        local argDef = self.def.arguments[i]
        if ( !istable(argDef) ) then continue end

        y = y + 2

        local argName = argDef.name or ("arg" .. i)
        local typeName = marauth.command:GetTypeName(argDef.type)
        local req = argDef.optional and marauth.language:Get("chat.preview.optional") or marauth.language:Get("chat.preview.required")
        local line = marauth.language:Get("chat.preview.argument", argName, typeName, req)

        if ( istable(argDef.choices) ) then
            line = marauth.language:Get("chat.preview.argument.choices", argName, typeName, req, table.concat(argDef.choices, "/"))
        end

        local color = ( i == self.argIndex ) and MARAUTH_COLOR_INFO or MARAUTH_COLOR_WHITE_40
        draw.SimpleText(line, "marauth.chat.command.meta", x + 4, y, color)

        y = y + TextHeight("marauth.chat.command.meta")
    end
end

vgui.Register("marauth.chatbox.command.row", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- Preview container: header (hint + dock cycler) over a scrolling row list.
-- ---------------------------------------------------------------------------
PANEL = {}

function PANEL:Init()
    self.dock = "top"
    self.rows = {}
    self.selected = 1
    self.contentTall = 0
    self.headerTall = TextHeight("marauth.chat.command.meta") + 8

    self.footer = self:Add("EditablePanel")
    self.footer:Dock(BOTTOM)
    self.footer:SetTall(24)
    self.footer:SetVisible(false)
    self.previous = self.footer:Add("DButton")
    self.previous:Dock(LEFT)
    self.previous:SetWide(32)
    self.previous:SetFont("marauth.chat.command.meta")
    self.previous:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.previous.Paint = PaintPageButton
    self.previous:SetText("<")
    self.previous.DoClick = function() self:ChangePage(-1) end
    self.next = self.footer:Add("DButton")
    self.next:Dock(RIGHT)
    self.next:SetWide(32)
    self.next:SetFont("marauth.chat.command.meta")
    self.next:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.next.Paint = PaintPageButton
    self.next:SetText(">")
    self.next.DoClick = function() self:ChangePage(1) end
    self.pageLabel = self.footer:Add("DLabel")
    self.pageLabel:Dock(FILL)
    self.pageLabel:SetContentAlignment(5)
    self.pageLabel:SetFont("marauth.chat.command.meta")

    self.body = self:Add("marauth.scroller.vertical")
    self.body:Dock(FILL)
    self.body:DockMargin(2, self.headerTall, 2, 2)

    self:SetMouseInputEnabled(true)
    self:LoadDockSide()
end

function PANEL:LoadDockSide()
    local saved = marauth.util:ReadJSON(PREVIEW_DATA_PATH)
    if ( istable(saved) and isstring(saved.dock) and DOCK_GLYPH[saved.dock] ) then
        self.dock = saved.dock
    end
end

function PANEL:SaveDockSide()
    marauth.util:WriteJSON(PREVIEW_DATA_PATH, { dock = self.dock })
end

--- Cycles the dock side Bottom -> Right -> Top and persists the choice.
function PANEL:CycleDock()
    local current = 1
    for i = 1, #DOCK_ORDER do
        if ( DOCK_ORDER[i] == self.dock ) then
            current = i
            break
        end
    end

    self.dock = DOCK_ORDER[(current % #DOCK_ORDER) + 1]
    self:SaveDockSide()
    self:Reposition()
end

function PANEL:SetDock(side)
    if ( !DOCK_GLYPH[side] ) then return end

    self.dock = side
    self:SaveDockSide()
    self:Reposition()
end

--- Rebuilds the row list from a `marauth.command:GetSuggestions` result.
---@param result table The suggestion result table.
function PANEL:SetResult(result)
    if ( self.result == result ) then return end

    self.result = result
    self.selected = 1
    self:BuildPage()
end

--- Renders one page of a provider's suggestions using its row class or the command row.
---@realm client
function PANEL:BuildPage()
    local result = self.result
    self.body:Clear()
    self.rows = {}
    self.contentTall = 0
    local page = math.floor((self.selected - 1) / 8) + 1
    local pages = math.ceil(#result.suggestions / 8)
    self.footer:SetVisible(pages > 1)
    self.previous:SetEnabled(page > 1)
    self.next:SetEnabled(page < pages)
    self.pageLabel:SetText(page .. " / " .. pages)

    local bExpanded = result.bCommitted == true and #result.suggestions == 1

    for i = (page - 1) * 8 + 1, math.min(page * 8, #result.suggestions) do
        local def = result.suggestions[i]

        local row = self.body:Add(result.rowClass or "marauth.chatbox.command.row")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 1)
        row:SetCommand(def, bExpanded, bExpanded and result.argIndex or 0)
        row.preview = self
        row.suggestionIndex = i

        self.rows[#self.rows + 1] = row
        self.contentTall = self.contentTall + row:GetTall() + 1
    end

    self:UpdateSelection()
    self:Reposition()
end

--- Moves to another result page while retaining access to the full result set.
---@realm client
---@param direction number
function PANEL:ChangePage(direction)
    local page = math.floor((self.selected - 1) / 8) + 1
    page = math.Clamp(page + direction, 1, math.ceil(#self.result.suggestions / 8))
    self.selected = (page - 1) * 8 + 1
    self:BuildPage()
end

--- Delegates completion to the provider, preserving the normal command completion path.
---@realm client
---@param definition table
function PANEL:Complete(definition)
    if ( self.result and isfunction(self.result.Complete) ) then
        self.result:Complete(definition)
    else
        marauth.chatbox:CompleteWith(definition)
    end
end

function PANEL:HasRows()
    return #self.rows > 0
end

function PANEL:GetSelectedCommand()
    return self.result and self.result.suggestions[self.selected]
end

function PANEL:UpdateSelection()
    self.selected = math.Clamp(self.selected, 1, math.max(1, #self.result.suggestions))

    for i = 1, #self.rows do
        self.rows[i]:SetSelected(self.rows[i].suggestionIndex == self.selected)
    end

    local row = self.rows[(self.selected - 1) % 8 + 1]
    if ( IsValid(row) ) then
        self.body:ScrollToChild(row)
    end
end

--- Moves the highlighted suggestion by `delta`, wrapping at the ends.
---@param delta number Direction to move (negative up, positive down).
function PANEL:MoveSelection(delta)
    if ( #self.rows == 0 ) then return end

    local oldPage = math.floor((self.selected - 1) / 8)
    self.selected = (self.selected - 1 + delta) % #self.result.suggestions + 1
    if ( oldPage != math.floor((self.selected - 1) / 8) ) then self:BuildPage() else self:UpdateSelection() end
end

-- Docks the panel inside the chatbox's message area so it overlays old/new messages without escaping the box or covering the text entry. Defaulting to "top" keeps the recent messages (at the bottom) visible. The chatbox reserves its bottom edge for the entry via the scroll's 44px bottom dock margin, mirrored here as `entryReserve`.
function PANEL:Reposition()
    local box = marauth.ui.chatbox
    if ( !IsValid(box) ) then return end

    local bx, by = box:GetPos()
    local bw, bh = box:GetSize()

    local margin = 8
    local entryReserve = 44
    local innerX = bx + margin
    local innerY = by + margin
    local innerW = bw - margin * 2
    local areaTall = math.max(bh - margin - entryReserve, self.headerTall + 8)

    if ( self.dock == "right" ) then
        local w = math.min(ScreenScale(150), innerW * 0.45)
        self:SetSize(w, areaTall)
        self:SetPos(innerX + innerW - w, innerY)
        return
    end

    local footerTall = self.footer:IsVisible() and 24 or 0
    local bodyTall = math.min(self.contentTall + footerTall + 2, areaTall * 0.85 - self.headerTall)
    local h = self.headerTall + math.max(bodyTall, 0) + 4

    self:SetSize(innerW, h)

    if ( self.dock == "top" ) then
        self:SetPos(innerX, innerY)
    else
        self:SetPos(innerX, innerY + areaTall - h)
    end
end

function PANEL:Think()
    local box = marauth.ui.chatbox
    if ( !IsValid(box) or !box.bActive ) then
        self:SetVisible(false)
        return
    end

    self.contentTall = 0
    for _, row in ipairs(self.rows) do self.contentTall = self.contentTall + row:GetTall() + 1 end
    self:Reposition()
end

-- The header hosts a left-aligned hint and a right-aligned dock cycle button; the button click is detected against its hit-rect in OnMousePressed.
function PANEL:DockButtonRect()
    return self:GetWide() - self.headerTall, 0, self.headerTall, self.headerTall
end

function PANEL:OnMousePressed(key)
    local bx, _, bw = self:DockButtonRect()
    local mx = self:ScreenToLocal(gui.MousePos())

    if ( mx >= bx and mx <= bx + bw ) then
        if ( key == MOUSE_RIGHT ) then
            self:OpenDockMenu()
        else
            self:CycleDock()
        end
    end
end

function PANEL:OpenDockMenu()
    local menu = DermaMenu()
    menu:AddOption(marauth.language:Get("chat.preview.dock.top"), function() self:SetDock("top") end):SetIcon("icon16/arrow_up.png")
    menu:AddOption(marauth.language:Get("chat.preview.dock.right"), function() self:SetDock("right") end):SetIcon("icon16/arrow_right.png")
    menu:AddOption(marauth.language:Get("chat.preview.dock.bottom"), function() self:SetDock("bottom") end):SetIcon("icon16/arrow_down.png")
    menu:Open()
end

function PANEL:Paint(width, height)
    marauth.render.Draw(4, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_GRAY_DARKER, 240))
    marauth.render.DrawOutlined(4, 0, 0, width, height, MARAUTH_COLOR_WHITE_10, 1)

    local headerTall = self.headerTall
    marauth.render.Draw(4, 0, 0, width, headerTall, MARAUTH_COLOR_WHITE_10)

    local label = marauth.language:Get("chat.preview.title")
    if ( #self.rows > 0 ) then
        local count = #self.result.suggestions
        local noun = self.result.label

        label = isstring(noun) and marauth.language:Get("chat.preview.header", count, marauth.language:Translate(noun)) or marauth.language:GetPlural("chat.preview.commands", count)
    end

    draw.SimpleText(label, "marauth.chat.command.meta", 8, headerTall * 0.5, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( width > ScreenScale(170) ) then
        draw.SimpleText(marauth.language:Get("chat.preview.hint"), "marauth.chat.command.meta", width - headerTall - 8, headerTall * 0.5, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local bx = self:DockButtonRect()
    draw.SimpleText(DOCK_GLYPH[self.dock] or "▼", "marauth.chat.command.meta", bx + headerTall * 0.5, headerTall * 0.5, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.chatbox.preview", PANEL, "EditablePanel")

-- ---------------------------------------------------------------------------
-- Preview API on marauth.chatbox: the entry panel (cl_ui_box.lua) talks to the
-- preview only through these so the two panels stay decoupled.
-- ---------------------------------------------------------------------------

--- Returns the preview singleton, lazily creating it on first use.
---@realm client
---@return Panel preview The command-preview panel.
function marauth.chatbox:GetPreview()
    if ( !IsValid(marauth.ui.chatboxPreview) ) then
        marauth.ui.chatboxPreview = vgui.Create("marauth.chatbox.preview")
        marauth.ui.chatboxPreview:SetVisible(false)
    end

    return marauth.ui.chatboxPreview
end

--- Refreshes the preview from the current entry `text`: shows fuzzy command suggestions when the line starts with a command prefix, hides otherwise.
---@realm client
---@param text string The current text-entry contents.
function marauth.chatbox:UpdatePreview(text)
    local result = hook.Run("GetChatPreview", text) or marauth.command:GetSuggestions(text, marauth.client, 8)

    if ( #result.suggestions == 0 ) then
        self:HidePreview()
        return
    end

    local preview = self:GetPreview()
    preview:SetResult(result)
    preview:SetVisible(true)
end

--- Whether the preview is currently visible with at least one suggestion (so the entry should route arrow/Tab keys to it).
---@realm client
---@return boolean bActive True when the preview is steering input.
function marauth.chatbox:IsPreviewActive()
    local preview = marauth.ui.chatboxPreview
    return IsValid(preview) and preview:IsVisible() and preview:HasRows()
end

--- Moves the preview's highlighted suggestion (arrow-key navigation).
---@realm client
---@param delta number Negative to move up, positive to move down.
function marauth.chatbox:MovePreviewSelection(delta)
    if ( !self:IsPreviewActive() ) then return end

    marauth.ui.chatboxPreview:MoveSelection(delta)
end

--- Accepts the highlighted suggestion (Tab), filling the entry with the command word so the player can type its arguments.
---@realm client
function marauth.chatbox:AcceptPreview()
    if ( !self:IsPreviewActive() ) then return end

    local def = marauth.ui.chatboxPreview:GetSelectedCommand()
    if ( !istable(def) ) then return end

    marauth.ui.chatboxPreview:Complete(def)
end

--- Fills the text entry with `/<command> ` and refocuses it. Shared by Tab-accept and clicking a row.
---@realm client
---@param def table The command definition to complete to.
function marauth.chatbox:CompleteWith(def)
    if ( !istable(def) ) then return end

    local box = marauth.ui.chatbox
    if ( !IsValid(box) or !IsValid(box.entry) ) then return end

    local filled = "/" .. def.name .. " "
    box.entry:SetText(filled)
    box.entry:SetCaretPos(#filled)
    box.entry:RequestFocus()

    self:UpdatePreview(filled)
end

--- Hides the preview (chat closed, message sent, or no longer a command line).
---@realm client
function marauth.chatbox:HidePreview()
    if ( IsValid(marauth.ui.chatboxPreview) ) then
        marauth.ui.chatboxPreview:SetVisible(false)
    end
end
