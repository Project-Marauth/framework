marauth.crafting.workbenches.test_workbench = nil
marauth.crafting.workbenchAliases = marauth.crafting.workbenchAliases or {}

--- Registers a reusable crafting station capability group. A definition with `bRepair` offers the item repair service.
---@realm shared
---@param id string
---@param definition table
---@return boolean success
function marauth.crafting:RegisterWorkbench(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        return false
    end

    local station = table.Copy(definition)
    station.id = id
    station.uniqueID = id
    station.name = station.name or id
    self.workbenches[id] = station

    return true
end

--- Points a retired station ID at the workbench that replaced it, so stations placed under the old ID resolve to the new one.
---@realm shared
---@param id string
---@param target string
---@return boolean success
function marauth.crafting:RegisterWorkbenchAlias(id, target)
    if ( !isstring(id) or id == "" or !isstring(target) or target == "" or id == target ) then
        return false
    end

    self.workbenchAliases[id] = target
    self.workbenches[id] = nil

    return true
end

--- Resolves a station ID through any retirement alias.
---@realm shared
---@param id string
---@return string
function marauth.crafting:ResolveWorkbenchID(id)
    return self.workbenchAliases[id] or id
end

--- Resolves a station capability group.
---@realm shared
---@param id string
---@return table|nil
function marauth.crafting:GetWorkbench(id)
    return self.workbenches[self:ResolveWorkbenchID(id)]
end
