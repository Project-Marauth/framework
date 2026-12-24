--- ContextMenu VGUI: the C-key radial / desktop-widget context overlay. Ported from `sandbox/spawnmenu/contextmenu.lua` and gated through the shared admin-checked SpawnMenu hooks.
---@realm client

local PANEL = {}

AccessorFunc(PANEL, "m_bHangOpen", "HangOpen")

function PANEL:Init()
    self:SetWorldClicker(true)

    self.Canvas = vgui.Create("DCategoryList", self)
    self:SetHangOpen(false)

    self:Dock(FILL)
end

--- Opens the context menu overlay, closing the spawn menu and hosting the active tool control panel if one is shown.
---@realm client
function PANEL:Open()
    self:SetHangOpen(false)

    if ( IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() ) then
        g_SpawnMenu:Close()
    end

    if ( self:IsVisible() ) then return end

    CloseDermaMenus()

    self:MakePopup()
    self:SetVisible(true)
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(true)

    RestoreCursorPosition()

    local bFull = marauth.spawnmenu.HasFullContextMenu(marauth.client)
    if ( IsValid(self.DesktopWidgets) ) then
        self.DesktopWidgets:SetVisible(bFull)
    end

    local shouldShow = hook.Run("ContextMenuShowTool")
    local bShow = bFull and ( shouldShow == nil or shouldShow )

    if ( bShow and IsValid(spawnmenu.ActiveControlPanel()) ) then
        self.OldParent = spawnmenu.ActiveControlPanel():GetParent()
        self.OldPosX, self.OldPosY = spawnmenu.ActiveControlPanel():GetPos()

        spawnmenu.ActiveControlPanel():SetParent(self)

        self.Canvas:Clear()
        self.Canvas:AddItem(spawnmenu.ActiveControlPanel())
        self.Canvas:Rebuild()
        self.Canvas:SetVisible(true)
    else
        self.Canvas:SetVisible(false)
    end

    self:InvalidateLayout(true)
end

--- Closes the context menu overlay, restoring the cursor position and the active control panel's parent. Stays open once if the menu is hang-open.
---@realm client
function PANEL:Close()
    if ( self:GetHangOpen() ) then
        self:SetHangOpen(false)
        return
    end

    RememberCursorPosition()

    CloseDermaMenus()

    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)

    self:SetAlpha(255)
    self:SetVisible(false)
    self:RestoreControlPanel()
end

function PANEL:PerformLayout()
    if ( !IsValid(spawnmenu.ActiveControlPanel()) ) then return end

    spawnmenu.ActiveControlPanel():InvalidateLayout(true)

    local tall = math.min(spawnmenu.ActiveControlPanel():GetTall() + 10, ScrH() * 0.8)
    if ( self.Canvas:GetTall() != tall ) then self.Canvas:SetTall(tall) end
    if ( self.Canvas:GetWide() != 320 ) then self.Canvas:SetWide(320) end

    self.Canvas:SetPos(ScrW() - self.Canvas:GetWide() - 50, ScrH() - 50 - tall)
    self.Canvas:InvalidateLayout(true)
end

--- Enables keyboard input and keeps the menu hang-open so a focused child panel can receive typing.
---@realm client
---@param pPanel Panel The panel requesting key focus.
function PANEL:StartKeyFocus(pPanel)
    self:SetKeyboardInputEnabled(true)
    self:SetHangOpen(true)
end

--- Disables keyboard input again once a child panel releases key focus.
---@realm client
---@param pPanel Panel The panel releasing key focus.
function PANEL:EndKeyFocus(pPanel)
    self:SetKeyboardInputEnabled(false)
end

--- Returns the active tool control panel to its original parent and position after the menu hosted it.
---@realm client
function PANEL:RestoreControlPanel()
    if ( !spawnmenu.ActiveControlPanel() ) then return end
    if ( !self.OldParent ) then return end

    spawnmenu.ActiveControlPanel():SetParent(self.OldParent)
    spawnmenu.ActiveControlPanel():SetPos(self.OldPosX, self.OldPosY)

    self.OldParent = nil
end

vgui.Register("ContextMenu", PANEL, "EditablePanel")

--- Builds the global context menu panel (`g_ContextMenu`) and populates its desktop-widget launcher icons from the DesktopWindows list.
---@realm client
function CreateContextMenu()
    if ( !hook.Run("ContextMenuEnabled") ) then return end

    if ( IsValid(g_ContextMenu) ) then
        g_ContextMenu:Remove()
        g_ContextMenu = nil
    end

    g_ContextMenu = vgui.Create("ContextMenu")
    if ( !IsValid(g_ContextMenu) ) then return end

    g_ContextMenu:SetVisible(false)

    g_ContextMenu.OnMousePressed = function(p, code)
        hook.Run("GUIMousePressed", code, gui.ScreenToVector(input.GetCursorPos()))
    end

    g_ContextMenu.OnMouseReleased = function(p, code)
        hook.Run("GUIMouseReleased", code, gui.ScreenToVector(input.GetCursorPos()))
    end

    hook.Run("ContextMenuCreated", g_ContextMenu)

    local IconLayout = g_ContextMenu:Add("DIconLayout")
    IconLayout:SetBorder(8)
    IconLayout:SetSpaceX(8)
    IconLayout:SetSpaceY(8)
    IconLayout:SetLayoutDir(LEFT)
    IconLayout:SetWorldClicker(true)
    IconLayout:SetStretchWidth(true)
    IconLayout:SetStretchHeight(false)
    IconLayout:Dock(LEFT)

    g_ContextMenu.DesktopWidgets = IconLayout

    IconLayout.OnMousePressed = function(s, ...) s:GetParent():OnMousePressed(...) end

    for k, wdgt in pairs(list.Get("DesktopWindows")) do
        local icon = IconLayout:Add("DButton")
        icon:SetText("")
        icon:SetSize(80, 82)
        icon.Paint = nil
        icon.WidgetClass = k

        local image = icon:Add("DImage")
        image:SetImage(wdgt.icon)
        image:SetSize(64, 64)
        image:Dock(TOP)
        image:DockMargin(8, 0, 8, 0)

        local label = icon:Add("DLabel")
        label:Dock(BOTTOM)
        label:SetText(marauth.language:Translate(wdgt.title))
        label:SetContentAlignment(5)
        label:SetTextColor(color_white)
        label:SetExpensiveShadow(1, Color(0, 0, 0, 200))

        icon.DoClick = function()
            if ( IsValid(icon.Window) and icon.Window:GetParent() != g_ContextMenu ) then
                icon.Window:Remove()
            end

            local newWdgt = list.GetEntry("DesktopWindows", k)

            if ( newWdgt.onewindow and IsValid(icon.Window) ) then
                icon.Window:Center()
                return
            end

            icon.Window = g_ContextMenu:Add("DFrame")
            icon.Window:SetSize(newWdgt.width, newWdgt.height)
            icon.Window:SetTitle(marauth.language:Translate(newWdgt.title))
            icon.Window:Center()

            newWdgt.init(icon, icon.Window)
        end
    end
end

local spawnmenu_toggle = GetConVar("spawnmenu_toggle") or CreateClientConVar("spawnmenu_toggle", "0", true, false)
local contextMenuLastOpen = 0

-- `ContextMenuKeyPressed` / `ContextMenuKeyReleased` are the framework's own events, fired by `GM:OnContextMenuOpen` / `GM:OnContextMenuClose` in `src/hooks/cl_hooks.lua`. See the matching note in `client/vgui/spawnmenu.lua` for why the forwarder lives there rather than here.
--- Opens the context menu on the context-menu key press.
---@realm client
local function HandleContextMenuOpen()
    if ( spawnmenu_toggle:GetBool() and g_ContextMenu and g_ContextMenu:IsVisible() ) then return end

    contextMenuLastOpen = SysTime()

    if ( !hook.Run("ContextMenuOpen") ) then return end

    if ( IsValid(g_ContextMenu) and !g_ContextMenu:IsVisible() ) then
        g_ContextMenu:Open()

        if ( marauth.spawnmenu.HasFullContextMenu(marauth.client) ) then
            menubar.ParentTo(g_ContextMenu)
        end
    end

    hook.Run("ContextMenuOpened")
end

--- Closes the context menu on the context-menu key release, debouncing rapid toggles when toggle mode is enabled.
---@realm client
local function HandleContextMenuClose()
    if ( spawnmenu_toggle:GetBool() and SysTime() - contextMenuLastOpen < 0.180 ) then return end

    if ( IsValid(g_ContextMenu) ) then g_ContextMenu:Close() end
    hook.Run("ContextMenuClosed")
end

hook.Add("ContextMenuKeyPressed",  "marauth.spawnmenu.ContextOpen",  HandleContextMenuOpen)
hook.Add("ContextMenuKeyReleased", "marauth.spawnmenu.ContextClose", HandleContextMenuClose)
