--- ToolPanel VGUI: one tab in the spawn menu's tool drawer. Hosts the category list on the left and the active tool's ControlPanel on the right.
---@realm client

local cvar_hide_disabled = CreateClientConVar("spawnmenu_hide_disabled_tools", "0", true, false, "Whether to hide disabled tools in the spawn menu or not.")

local PANEL = {}

AccessorFunc(PANEL, "m_TabID", "TabID")

function PANEL:Init()
    self.HorizontalDivider = vgui.Create("DHorizontalDivider", self)
    self.HorizontalDivider:Dock(FILL)
    self.HorizontalDivider:SetLeftWidth(130)
    self.HorizontalDivider:SetLeftMin(130)
    self.HorizontalDivider:SetRightMin(200)
    if (ScrW() >= 1024) then self.HorizontalDivider:SetRightMin(256) end
    self.HorizontalDivider:SetDividerWidth(6)
    self.HorizontalDivider:SetCookieName("SpawnMenuToolMenuDiv")

    local leftContainer = vgui.Create("Panel", self.HorizontalDivider)

    local searchContainer = vgui.Create("Panel", leftContainer)
	searchContainer:Dock(TOP)
	searchContainer:SetTall(21)
	searchContainer:DockMargin(0, 0, 0, 5)

    self.SearchBar = vgui.Create("DTextEntry", searchContainer)
    self.SearchBar:SetPlaceholderText("#spawnmenu.quick_filter")
    self.SearchBar:DockMargin(0, 0, 0, 0)
	self.SearchBar:Dock(FILL)
    self.SearchBar:SetUpdateOnType(true)
    self.SearchBar.OnValueChange = function(s, text)
        self:PerformToolFiltering(text:Trim():lower())
    end

    self.HideDeactivated = vgui.Create("DCheckBox", searchContainer)
    self.HideDeactivated:SetTooltip("#spawnmenu.tools.hide_disabled")
    self.HideDeactivated:Dock(RIGHT)
    self.HideDeactivated:DockMargin(3, 3, 0, 3)
    self.HideDeactivated:SetConVar(cvar_hide_disabled:GetName())

    self.HideDeactivated.OnChange = function(s)
        self.LastUpdate = 0
    end

    self.List = vgui.Create("DCategoryList", leftContainer)
    self.List:SetWidth(130)
    self.List:Dock(FILL)

    self.HorizontalDivider:SetLeft(leftContainer)

    self.Content = vgui.Create("DCategoryList", self.HorizontalDivider)
    self.HorizontalDivider:SetRight(self.Content)

    self.LastUpdate = 0
    self.IsToolTab = false

    local label = vgui.Create("Panel", self)
    label:Dock(BOTTOM)
    label:SetVisible(false)
    label:SetTall(72)
    label.Text = ""
    label.Paint = function(s, w, h)
        local parsed = markup.Parse("<font=DermaLarge>" .. s.Text .. "</font>", w)
        parsed:Draw(w/2, h/2, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 255, TEXT_ALIGN_CENTER)
    end

    self.WarningLabel = label
end

function PANEL:Think()
    if (!self.IsToolTab) then return end

    if (self.LastUpdate + 1.5 < SysTime()) then
        self.LastUpdate = SysTime()

        self:UpdateToolDisabledStatus()

        local disabled = false
        local noToolgun = IsValid(LocalPlayer()) and !LocalPlayer():HasWeapon("gmod_tool")
        if (self.ActiveCPName) then
            local cvar = GetConVar("toolmode_allow_" .. self.ActiveCPName)
            if (cvar) then disabled = !cvar:GetBool() end
        end

        self.WarningLabel.Text = noToolgun and language.GetPhrase("#spawnmenu.tools.no_toolgun") or language.GetPhrase("#spawnmenu.tools.disabled_selected")
        if ((disabled or noToolgun) != self.WarningLabel:IsVisible()) then
            self.WarningLabel:SetVisible(disabled or noToolgun)
            self:InvalidateLayout()
        end
    end
end

--- Filters the category list by a search string, showing matching items and auto-expanding matched categories.
---@realm client
---@param text string Lowercased, trimmed filter text; empty string restores the pre-search expansion state.
function PANEL:PerformToolFiltering(text)
    for cid, category in ipairs(self.List.pnlCanvas:GetChildren()) do
        local numInCat = 0
        local category_matched = false

        if (text == "" or string.find(category.Header:GetText():lower(), text, nil, true)) then
            category_matched = true
        end

        for id, item in ipairs(category:GetChildren()) do
            if (item == category.Header) then continue end

            local str = language.GetPhrase(item.Text)
            if ((not category_matched and not string.find(str:lower(), text, nil, true)) or item._disabledHidden) then
                item:SetVisible(false)
            else
                item:SetVisible(true)
                numInCat = numInCat + 1
            end
        end

        if (numInCat < 1 and not category_matched) then
            category:SetVisible(false)
        else
            category:SetVisible(true)

            if (text == "") then
                    if (category._preSearchState != nil) then
                        category:SetExpanded(category._preSearchState)
                    category._preSearchState = nil
                end
            else
                if (category._preSearchState == nil) then category._preSearchState = category:GetExpanded() end
                category:SetExpanded(true)
            end
        end
        category:InvalidateLayout()
    end

    self.List.pnlCanvas:InvalidateLayout()
    self.List:InvalidateLayout()
end

--- Updates the enabled state and tooltip of each tool item based on its `toolmode_allow_*` convar and the CanTool hook.
---@realm client
function PANEL:UpdateToolDisabledStatus()
    local shouldHide = cvar_hide_disabled:GetBool()
    local searchText = self.SearchBar:GetText():Trim():lower()
    local fakeTrace = {Entity = game.GetWorld(), Hit = false}
    local anyChanged = false

    for cid, category in ipairs(self.List.pnlCanvas:GetChildren()) do
        local numInCat = 0

        for id, item in ipairs(category:GetChildren()) do
            if (item == category.Header) then continue end

			local enabled = !item.ConVar || item.ConVar:GetBool()
			if ( item.ConVar && enabled and !hook.Run( "CanTool", LocalPlayer(), fakeTrace, item.Name, LocalPlayer():GetTool( item.Name ), 4 ) ) then
				enabled = false
			end

            if (enabled != item:IsEnabled()) then
                item:SetEnabled(enabled)
                item:SetTooltip(not enabled and "#spawnmenu.tools.disabled" or nil)
                anyChanged = true
            end

            local visible = not shouldHide or enabled

            if (searchText == "") then
                if (item:IsVisible() != visible) then
                    item:SetVisible(visible)
                    anyChanged = true
                end

                if (visible) then numInCat = numInCat + 1 end
            end

            item._disabledHidden = not visible
        end

        if (searchText == "") then
            category:SetVisible(numInCat > 0)
        end

        if (anyChanged) then category:InvalidateLayout() end

    end

    if (anyChanged) then
        self.List.pnlCanvas:InvalidateLayout()
        self.List:InvalidateLayout()
    end

    if (searchText != "") then
        self:PerformToolFiltering(searchText)
    end
end

--- Builds the panel's categories from a tool definition table, flagging the panel as a tool tab if it contains gmod_tool commands.
---@realm client
---@param inTable table Map of category definitions, each carrying ItemName, Text, and its tool items.
function PANEL:LoadToolsFromTable(inTable)
    for k, v in pairs(table.Copy(inTable)) do
        if (istable(v)) then
            local Name = v.ItemName
            local Label = v.Text
            v.ItemName = nil
            v.Text = nil

            if (v[1] and v[1].Command and v[1].Command:StartsWith("gmod_tool ")) then
                self.IsToolTab = true
            end

            self:AddCategory(Name, Label, v)
        end
    end

    self.HideDeactivated:SetVisible(self.IsToolTab)
end

--- Adds a collapsible category of tool items to the category list, wiring up click, right-click, and startup-tool selection.
---@realm client
---@param name string Internal category name used for the cookie key.
---@param catName string Display label for the category header.
---@param tItems table Map of tool item definitions belonging to this category.
function PANEL:AddCategory(name, catName, tItems)
    local Category = self.List:Add(marauth.language:Translate(catName))

    Category:SetCookieName("ToolMenu." .. tostring(self:GetTabID()) .. "." .. tostring(name))

    local tools = {}
    for k, v in ipairs(tItems) do
        local toolName = v.Text or v.ItemName or v.Controls or v.Command or tostring(k)
        if (toolName:StartsWith("#")) then toolName = toolName:sub(2) end
        tools[language.GetPhrase(toolName)] = v
    end

    local currentMode = GetConVar("gmod_toolmode"):GetString()
    for k, v in SortedPairs(tools) do

        local item = Category:Add(marauth.language:Translate(v.Text or k))

        item.DoClick = function(button)

            spawnmenu.ActivateTool(button.Name)

        end
        item.DoRightClick = function(button)
            local menu = DermaMenu()
            menu:AddOption("#spawnmenu.menu.copy", function() SetClipboardText(button.Name) end):SetIcon("icon16/page_copy.png")
            menu:Open()
        end

        item.ControlPanelBuildFunction = v.CPanelFunction
        item.Command = v.Command
        item.Name = v.ItemName
        item.Controls = v.Controls
        item.Text = v.Text
        item.ConVar = GetConVar("toolmode_allow_" .. v.ItemName)

        if (currentMode == v.ItemName) then
            timer.Simple(0, function()
                g_SpawnMenu.StartupTool = item
            end)
        end

    end

    self:InvalidateLayout()
end

--- Selects the category list item whose tool name matches, clearing any prior selection.
---@realm client
---@param str string Tool name (item Name) to mark as selected.
function PANEL:SetActiveToolText(str)
    for cid, category in ipairs(self.List.pnlCanvas:GetChildren()) do
        for id, item in ipairs(category:GetChildren()) do
            if (item == category.Header) then continue end

            if (item.Name == str) then
                self.List:UnselectAll()
                item:SetSelected(true)
                return
            end
        end
    end
end

--- Shows the given control panel in the content area, hiding any previously active panel.
---@realm client
---@param cp Panel The tool ControlPanel to display.
function PANEL:SetActive(cp)
    local kids = self.Content:GetCanvas():GetChildren()
    for k, v in pairs(kids) do
        v:SetVisible(false)
    end

    self.Content:AddItem(cp)
    self.ActiveCPName = cp.Name
    cp:SetVisible(true)
    cp:Dock(TOP)
end

vgui.Register("ToolPanel", PANEL, "Panel")
