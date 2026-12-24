--- CreationMenu VGUI: the left-hand DPropertySheet that hosts the Browse / NPCs / Weapons / Entities / Vehicles / Postprocess / Saves / Dupes tabs.
---@realm client

local PANEL = {}

function PANEL:Init()
    self.CreationTabs = {}

    self:SetFadeTime(0)
    self:Populate()
end

--- Returns the creation tab registered under the given id.
---@realm client
---@param id string Tab identifier.
---@return Panel|nil tab The tab panel, or nil if not present.
function PANEL:GetCreationTab(id)
    return self.CreationTabs[id]
end

--- Returns the table of all creation tabs keyed by id.
---@realm client
---@return table tabs Map of tab id to tab panel.
function PANEL:GetCreationTabs()
    return self.CreationTabs
end

--- Builds the property-sheet tabs from registered spawnmenu creation tabs. Each tab's content is built on its own frame, one after another in tab order, since building every tab in a single frame stalled the game for a quarter of a second.
---@realm client
function PANEL:Populate()
    local tabs = spawnmenu.GetCreationTabs()
    local pending = {}

    for k, v in SortedPairsByMemberValue(tabs, "Order") do
        local pnl = vgui.Create("Panel")

        local tab = self:AddSheet(k, pnl, v.Icon, nil, nil, marauth.language:Translate(v.Tooltip))
        self.CreationTabs[k] = tab

        pending[#pending + 1] = { id = k, holder = pnl, build = v.Function }
    end

    self.pendingTabs = pending

    hook.Add("Think", self, self.BuildNextPendingTab)
end

--- Builds the content of the next pending creation tab, one per frame, and stops listening once every tab is built. Panel `Think` is not used because it does not run while the spawnmenu is hidden, which is where it is built.
---@realm client
function PANEL:BuildNextPendingTab()
    local entry = table.remove(self.pendingTabs or {}, 1)
    if ( !entry ) then
        hook.Remove("Think", self)
        return
    end

    if ( !IsValid(entry.holder) ) then return end

    local bSuccess, childpnl = xpcall(entry.build, debug.traceback)
    if ( !bSuccess ) then
        marauth.util:PrintError("Failed to build spawnmenu tab '" .. tostring(entry.id) .. "': " .. tostring(childpnl))
        return
    end

    if ( !IsValid(childpnl) ) then return end

    childpnl:SetParent(entry.holder)
    childpnl:Dock(FILL)

    self.CreationTabs[entry.id].ContentPanel = childpnl
end

vgui.Register("CreationMenu", PANEL, "DPropertySheet")
