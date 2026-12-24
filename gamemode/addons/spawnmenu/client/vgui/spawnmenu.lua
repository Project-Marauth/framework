--- SpawnMenu VGUI shell and the global hooks that drive its lifecycle. Ported from `sandbox/spawnmenu/spawnmenu.lua`. Admin gating is handled by `SpawnMenuEnabled` / `SpawnMenuOpen` in `shared/hooks.lua`.
---@realm client

local spawnmenu_border = GetConVar("spawnmenu_border")  or CreateConVar("spawnmenu_border", "0.1", { FCVAR_ARCHIVE }, "Amount of empty space around the Sandbox spawn menu.")
local spawnmenu_toggle = GetConVar("spawnmenu_toggle") or CreateConVar("spawnmenu_toggle", "0", { FCVAR_ARCHIVE }, "Tapping Q or C will toggle spawnmenu or contextmenu on and off, without having to hold the button.")

local PANEL = {}

AccessorFunc(PANEL, "m_bHangOpen", "HangOpen")

-- Sandbox backwards-compat aliases. Some addons call these.
PANEL.HangOpen     = PANEL.SetHangOpen
PANEL.HangingOpen  = PANEL.GetHangOpen

--- Builds the spawn menu layout: the horizontal divider, tool menu, creation menu, and tool toggle button.
---@realm client
function PANEL:Init()
    self:Dock(FILL)

    self.HorizontalDivider = vgui.Create("DHorizontalDivider", self)
    self.HorizontalDivider:Dock(FILL)
    self.HorizontalDivider:SetLeftWidth(ScrW())
    self.HorizontalDivider:SetDividerWidth(6)
    self.HorizontalDivider:SetCookieName("SpawnMenuDiv")
    self.HorizontalDivider:SetRightMin(300)
    if ( ScrW() >= 1024 ) then self.HorizontalDivider:SetRightMin(460) end

    self.ToolMenu = vgui.Create("ToolMenu", self.HorizontalDivider)
    self.HorizontalDivider:SetRight(self.ToolMenu)

    self.CreateMenu = vgui.Create("CreationMenu", self.HorizontalDivider)
    self.HorizontalDivider:SetLeft(self.CreateMenu)

    self:SetHangOpen(false)

    self:SetMouseInputEnabled(true)

    self.ToolToggle = vgui.Create("DImageButton", self)
    self.ToolToggle:SetImage("gui/spawnmenu_toggle")
    self.ToolToggle:SetSize(16, 16)

    self.ToolToggle.DoClick = function()
        self.ToolMenu:SetVisible(!self.ToolMenu:IsVisible())
        self:InvalidateLayout()

        if ( self.ToolMenu:IsVisible() ) then
            self.ToolToggle:SetImage("gui/spawnmenu_toggle")
            self.CreateMenu:Dock(NODOCK)
            self.HorizontalDivider:SetRight(self.ToolMenu)
            self.HorizontalDivider:SetLeft(self.CreateMenu)
        else
            self.ToolToggle:SetImage("gui/spawnmenu_toggle_back")
            self.HorizontalDivider:SetRight(nil)
            self.HorizontalDivider:SetLeft(nil)
            self.CreateMenu:SetParent(self.HorizontalDivider)
            self.CreateMenu:Dock(FILL)
        end
    end
end

--- Switches the creation menu to the tab with the given name.
---@realm client
---@param name string Name of the creation menu tab to open.
function PANEL:OpenCreationMenuTab(name)
    self.CreateMenu:SwitchToName(name)
end

--- Returns the tool menu panel.
---@realm client
---@return Panel toolMenu The ToolMenu VGUI panel.
function PANEL:GetToolMenu()
    return self.ToolMenu
end

--- Returns the creation menu panel.
---@realm client
---@return Panel creationMenu The CreationMenu VGUI panel.
function PANEL:GetCreationMenu()
    return self.CreateMenu
end

--- Closes the spawn menu when the panel itself is clicked.
---@realm client
function PANEL:OnMousePressed()
    self:Close()
end

--- Shows the spawn menu, restoring the cursor and activating any pending startup tool.
---@realm client
function PANEL:Open()
    RestoreCursorPosition()

    self:SetHangOpen(false)

    if ( IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() ) then
        g_ContextMenu:Close()
    end

    if ( self:IsVisible() ) then return end

    CloseDermaMenus()

    self:MakePopup()
    self:SetVisible(true)
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(true)
    self:SetAlpha(255)

    achievements.SpawnMenuOpen()

    if ( IsValid(self.StartupTool) and self.StartupTool.Name ) then
        self.StartupTool:SetSelected(true)
        spawnmenu.ActivateTool(self.StartupTool.Name, true)
        self.StartupTool = nil
    end
end

--- Hides the spawn menu, or clears the hang-open flag if the menu was pinned open.
---@realm client
function PANEL:Close()
    if ( self:GetHangOpen() ) then
        self:SetHangOpen(false)
        return
    end

    if ( self:IsVisible() ) then RememberCursorPosition() end

    CloseDermaMenus()

    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    self:SetVisible(false)
end

--- Lays out the divider margins and positions the tool toggle button.
---@realm client
function PANEL:PerformLayout()
    local marginX = math.Clamp((ScrW() - 1024) * spawnmenu_border:GetFloat(), 25, 256)
    local marginY = math.Clamp((ScrH() - 768) * spawnmenu_border:GetFloat(), 25, 256)

    if ( ScrW() < 1024 or ScrH() < 768 ) then
        marginX = 0
        marginY = 0
    end

    self:DockPadding(0, 0, 0, 0)
    self.HorizontalDivider:DockMargin(marginX, marginY, marginX, marginY)
    self.HorizontalDivider:SetLeftMin(self.HorizontalDivider:GetWide() / 3)

    self.ToolToggle:AlignRight(6)
    self.ToolToggle:AlignTop(6)
end

--- Enables keyboard input and pins the menu open while a text entry has focus.
---@realm client
---@param pPanel Panel The panel that gained keyboard focus.
function PANEL:StartKeyFocus(pPanel)
    self.m_pKeyFocus = pPanel
    self:SetKeyboardInputEnabled(true)
    self:SetHangOpen(true)
end

--- Disables keyboard input when the previously focused text entry loses focus.
---@realm client
---@param pPanel Panel The panel that lost keyboard focus.
function PANEL:EndKeyFocus(pPanel)
    if ( self.m_pKeyFocus != pPanel ) then return end

    self:SetKeyboardInputEnabled(false)
end

--- Preserves the divider's left/right ratio when the panel is resized.
---@realm client
---@param newW number New panel width in pixels.
---@param newH number New panel height in pixels.
function PANEL:OnSizeChanged(newW, newH)
    local divW = self.HorizontalDivider:GetWide()
    local divL = self.HorizontalDivider:GetLeftWidth()
    self:InvalidateLayout(true)
    local divWnew = self.HorizontalDivider:GetWide()

    if ( divW > divL and divW < divWnew ) then
        local ratio = divL / divW
        self.HorizontalDivider:SetLeftWidth(ratio * divWnew)
    end
end

vgui.Register("SpawnMenu", PANEL, "EditablePanel")

--- Rebuilds the spawn and context menus from scratch, re-running the tool menu population hooks.
---@realm client
local function CreateSpawnMenu()
    if ( !hook.Run("SpawnMenuEnabled") ) then return end

    if ( IsValid(g_SpawnMenu) ) then
        g_SpawnMenu:Remove()
    end

    g_SpawnMenu = nil

    if ( IsValid(g_ContextMenu) ) then
        g_ContextMenu:Remove()
    end

    g_ContextMenu = nil

    hook.Run("PreReloadToolsMenu")

    spawnmenu.ClearToolMenus()

    hook.Run("AddGamemodeToolMenuTabs")
    hook.Run("AddToolMenuTabs")
    hook.Run("AddGamemodeToolMenuCategories")
    hook.Run("AddToolMenuCategories")

    hook.Run("PopulateToolMenu")

    g_SpawnMenu = vgui.Create("SpawnMenu")

    if ( IsValid(g_SpawnMenu) ) then
        g_SpawnMenu:SetVisible(false)
        hook.Run("SpawnMenuCreated", g_SpawnMenu)
    end

    if ( isfunction(CreateContextMenu) ) then
        CreateContextMenu()
    end

    hook.Run("PostReloadToolsMenu")
end

hook.Add("OnGamemodeLoaded", "marauth.spawnmenu.CreateSpawnMenu", CreateSpawnMenu)
concommand.Add("spawnmenu_reload", CreateSpawnMenu)

local spawnMenuLastOpen = 0
local tabOpenedFromSpawnMenu = false

-- Hold-vs-tap window for the framework tab. A press released within this window anchors the tab open (tap toggles it on, a second tap toggles it off); holding the key longer makes the tab momentary so it closes the moment the key is released.
local TAB_HOLD_THRESHOLD = 0.2
local tabPressTime       = 0
local tabAnchored        = false
local tabClosedByTap     = false

local function getMenuClient()
    if ( IsValid(marauth.client) ) then return marauth.client end

    return LocalPlayer()
end

local function shouldOpenSpawnMenu()
    if ( !marauth.spawnmenu or !isfunction(marauth.spawnmenu.HasBuildingToolActive) ) then return false end

    return marauth.spawnmenu.HasBuildingToolActive(getMenuClient())
end

--- Handles a spawn-menu key PRESS routed to the framework tab: toggles a closed tab open, or toggles an already-anchored tab shut.
---@realm client
local function pressTabFromSpawnMenu()
    if ( tabAnchored and IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Close()
        tabAnchored            = false
        tabOpenedFromSpawnMenu = false
        tabClosedByTap         = true
        return
    end

    if ( IsValid(marauth.ui.tab) ) then return end

    local client = getMenuClient()
    local state = marauth.posing and marauth.posing:GetState(client)
    if ( MARAUTH_BED_POSE_CATEGORY and state != nil and state.category == MARAUTH_BED_POSE_CATEGORY ) then return end

    local tab = vgui.Create("marauth.tab")
    tabOpenedFromSpawnMenu = IsValid(tab)
    tabPressTime           = SysTime()
    tabAnchored            = false
end

--- Handles a spawn-menu key RELEASE routed to the framework tab. A quick tap anchors the tab open (it stays up until a second tap); a longer hold makes it momentary and closes it on release.
---@realm client
---@return boolean handled True when the release belonged to the tab and the spawn-menu close path should stop.
local function closeTabFromSpawnMenu()
    if ( tabClosedByTap ) then
        tabClosedByTap = false
        return true
    end

    if ( !tabOpenedFromSpawnMenu ) then return false end

    if ( !IsValid(marauth.ui.tab) ) then
        tabOpenedFromSpawnMenu = false
        return false
    end

    if ( SysTime() - tabPressTime < TAB_HOLD_THRESHOLD ) then
        tabAnchored = true
        return true
    end

    tabAnchored            = false
    tabOpenedFromSpawnMenu = false
    marauth.ui.tab:Close()

    return true
end

-- `SpawnMenuKeyPressed` / `SpawnMenuKeyReleased` are the framework's own events, fired by `GM:OnSpawnMenuOpen` / `GM:OnSpawnMenuClose` in `src/hooks/cl_hooks.lua`. The engine reaches those through `gamemode.Call`, which only invokes the method on the live GAMEMODE table, so the forwarder has to live in `src/` (re-included in full whenever autorefresh rebuilds that table) while the handlers below stay ordinary listeners that survive a reload pass skipping this addon.
--- Opens the spawn menu on the spawn-menu key press, rebuilding it first if needed, or routes the key to the framework tab when no building tool is held.
---@realm client
local function HandleSpawnMenuOpen()
    if ( !shouldOpenSpawnMenu() ) then
        pressTabFromSpawnMenu()
        return
    end

    if ( spawnmenu_toggle:GetBool() and g_SpawnMenu and g_SpawnMenu:IsVisible() ) then return end

    spawnMenuLastOpen = SysTime()

    if ( !hook.Run("SpawnMenuOpen") ) then return end

    local bNeedsRebuild = !IsValid(g_SpawnMenu) or !IsValid(g_SpawnMenu:GetParent())
    if ( bNeedsRebuild ) then
        CreateSpawnMenu()
    end

    if ( IsValid(g_SpawnMenu) ) then
        g_SpawnMenu:Open()
        menubar.ParentTo(g_SpawnMenu)
    end

    hook.Run("SpawnMenuOpened")
end

--- Closes the spawn menu on the spawn-menu key release, respecting the toggle debounce window.
---@realm client
local function HandleSpawnMenuClose()
    if ( closeTabFromSpawnMenu() ) then return end

    if ( spawnmenu_toggle:GetBool() and SysTime() - spawnMenuLastOpen < 0.180 ) then return end

    if ( IsValid(g_SpawnMenu) ) then g_SpawnMenu:Close() end
    hook.Run("SpawnMenuClosed")
end

hook.Add("SpawnMenuKeyPressed",  "marauth.spawnmenu.Open",  HandleSpawnMenuOpen)
hook.Add("SpawnMenuKeyReleased", "marauth.spawnmenu.Close", HandleSpawnMenuClose)

hook.Add("OnPauseMenuShow", "marauth.spawnmenu.CloseInMainMenu", function()
    if ( IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() ) then
        g_SpawnMenu:SetHangOpen(false)
        g_SpawnMenu:Close()
    end

    if ( IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() ) then
        g_ContextMenu:SetHangOpen(false)
        g_ContextMenu:Close()
    end
end)

local function SpawnMenuKeyboardFocusOn(pnl)
    if ( IsValid(g_SpawnMenu) and IsValid(pnl) and pnl:HasParent(g_SpawnMenu) ) then
        g_SpawnMenu:StartKeyFocus(pnl)
    end

    if ( IsValid(g_ContextMenu) and IsValid(pnl) and pnl:HasParent(g_ContextMenu) ) then
        g_ContextMenu:StartKeyFocus(pnl)
    end
end

hook.Add("OnTextEntryGetFocus", "marauth.spawnmenu.KeyboardFocusOn", SpawnMenuKeyboardFocusOn)

local function SpawnMenuKeyboardFocusOff(pnl)
    if ( IsValid(g_SpawnMenu) and IsValid(pnl) and pnl:HasParent(g_SpawnMenu) ) then
        g_SpawnMenu:EndKeyFocus(pnl)
    end

    if ( IsValid(g_ContextMenu) and IsValid(pnl) and pnl:HasParent(g_ContextMenu) ) then
        g_ContextMenu:EndKeyFocus(pnl)
    end
end

hook.Add("OnTextEntryLoseFocus", "marauth.spawnmenu.KeyboardFocusOff", SpawnMenuKeyboardFocusOff)

hook.Add("GUIMousePressed", "marauth.spawnmenu.OpenGUIMousePressed", function()
    if ( !IsValid(g_SpawnMenu) ) then return end
    if ( !g_SpawnMenu:IsVisible() ) then return end

    return true
end)

hook.Add("GUIMouseReleased", "marauth.spawnmenu.OpenGUIMouseReleased", function()
    if ( !IsValid(g_SpawnMenu) ) then return end
    if ( !g_SpawnMenu:IsVisible() ) then return end

    g_SpawnMenu:Close()

    return true
end)

local function SpawnMenuLanguageChanged()
    if ( !IsValid(g_SpawnMenu) ) then return end

    if ( g_SpawnMenu.m_UnsavedModifications or g_SpawnMenu:IsVisible() ) then
        g_SpawnMenu.m_NeedsLanguageRefresh = true
    else
        CreateSpawnMenu()
    end
end

cvars.AddChangeCallback("gmod_language", SpawnMenuLanguageChanged, "marauth.spawnmenu.reload")

hook.Add("SpawnlistContentChanged", "marauth.spawnmenu.ProtectChanges", function()
    if ( !IsValid(g_SpawnMenu) ) then return end

    g_SpawnMenu.m_UnsavedModifications = true
end)

local function SpawnMenuChangesFinished()
    if ( !IsValid(g_SpawnMenu) ) then return end

    g_SpawnMenu.m_UnsavedModifications = nil
end

hook.Add("OnRevertSpawnlist", "marauth.spawnmenu.ChangesFinished", SpawnMenuChangesFinished)
hook.Add("OnSaveSpawnlist",   "marauth.spawnmenu.ChangesFinished", SpawnMenuChangesFinished)

hook.Add("SpawnMenuClosed", "marauth.spawnmenu.LanguageRefresh", function()
    if ( !IsValid(g_SpawnMenu) ) then return end

    if ( !g_SpawnMenu.m_UnsavedModifications and g_SpawnMenu.m_NeedsLanguageRefresh ) then
        g_SpawnMenu.m_NeedsLanguageRefresh = nil
        CreateSpawnMenu()
    end
end)
