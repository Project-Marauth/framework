--- ToolMenu VGUI: the right-hand "Main / Utilities" property sheet inside the spawnmenu.
---@realm client

local PANEL = {}

--- Initializes the tool menu, loading all registered tool tabs and disabling the fade animation.
---@realm client
function PANEL:Init()
    self.ToolPanels = {}
    self:LoadTools()
    self:SetFadeTime(0)
end

--- Creates a tool panel tab for every tool tab returned by `spawnmenu.GetTools`.
---@realm client
function PANEL:LoadTools()
    local tools = spawnmenu.GetTools()
    for strName, pTable in pairs(tools) do
        self:AddToolPanel(strName, pTable)
    end
end

--- Adds a single tool panel tab to the property sheet and indexes it by name.
---@realm client
---@param name string Internal tab name used as the lookup key.
---@param ToolTable table Tool tab definition containing Items, Label, and Icon.
function PANEL:AddToolPanel(name, ToolTable)
    local panel = vgui.Create("ToolPanel")
    panel:SetTabID(name)
    panel:LoadToolsFromTable(ToolTable.Items)
    panel.PropertySheet = self
    panel.PropertySheetTab = self:AddSheet(marauth.language:Translate(ToolTable.Label), panel, ToolTable.Icon).Tab

    self.ToolPanels[name] = panel
end

--- Paints the property sheet background.
---@realm client
---@param w number Panel width in pixels.
---@param h number Panel height in pixels.
function PANEL:Paint(w, h)
    DPropertySheet.Paint(self, w, h)
end

--- Returns the tool panel registered under the given tab name.
---@realm client
---@param id string Tab name the tool panel was added under.
---@return Panel|nil toolPanel The ToolPanel for that tab, or nil if not found.
function PANEL:GetToolPanel(id)
    return self.ToolPanels[id]
end

vgui.Register("ToolMenu", PANEL, "DPropertySheet")
