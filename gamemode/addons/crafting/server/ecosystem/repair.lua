--- Repairs a worn backpack row at a repair-capable bench without reviving permanent breakage.
---@param client Player
---@param rowID number
---@param station Entity
---@return boolean
function marauth.crafting.repair:Begin(client, rowID, station)
    local ecosystem = marauth.crafting.ecosystem
    local function Check(actor, character, inventory)
        if ( !ecosystem:CanRepairAt(actor, station) ) then
            return false
        end

        local definition = ecosystem:GetRow(inventory, rowID)
        if ( !definition ) then
            return false
        end

        local value, maximum = marauth.durability:Resolve(rowID, definition)

        return value != nil and value > 0 and value < maximum
    end

    return ecosystem:Begin(client, 5, "@crafting.progress.repair", Check, function(actor, character, inventory)
        local definition, data = ecosystem:GetRow(inventory, rowID)
        local value, maximum = marauth.durability:Resolve(rowID, definition)
        local costs = self:CalculateCost(definition, value, maximum)
        local remove = ecosystem:SelectRows(inventory, costs, {[rowID] = true})
        if ( !remove ) then
            ecosystem:Reply(actor, false, "@crafting.repair.materials")
            return
        end

        data[MARAUTH_DATA_DURABILITY] = maximum

        inventory:Exchange({
            remove = remove,
            updates = {{id = rowID, data = data}},
            publish = function()
                marauth.durability:Push(actor, rowID, maximum)
                hook.Run("OnItemDurabilityChanged", actor, definition, rowID, maximum, value, "repair")
            end,
        }, function(bSuccess, result, code)
            ecosystem:Reply(actor, bSuccess, bSuccess and "@crafting.repair.done" or code)
        end)
    end)
end

--- Quotes exact-row repair condition and ordinary material costs at a nearby repair-capable station.
---@param client Player
---@param rowID number
---@param station Entity
---@return boolean
---@return table|nil
---@return string|nil
function marauth.crafting.repair:Quote(client, rowID, station)
    local ecosystem = marauth.crafting.ecosystem
    local character, inventory = ecosystem:GetInventory(client)
    if ( !character or !ecosystem:CanRepairAt(client, station) ) then
        return false, nil, "INVALID_STATION"
    end

    local definition = ecosystem:GetRow(inventory, rowID)
    if ( !definition ) then
        return false, nil, "INVALID_ROW"
    end

    local value, maximum = marauth.durability:Resolve(rowID, definition)
    if ( value == nil or value <= 0 or value >= maximum ) then
        return false, nil, "NOT_REPAIRABLE"
    end

    local materials = self:CalculateCost(definition, value, maximum)
    local quote = {rowID = rowID, value = value, maximum = maximum, materials = materials}
    if ( !ecosystem:SelectRows(inventory, materials, {[rowID] = true}) ) then
        return false, quote, "MISSING_MATERIALS"
    end

    return true, quote
end
