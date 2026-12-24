marauth.crafting.ecosystem.pending = marauth.crafting.ecosystem.pending or {}

--- Resolves an alive player's loaded inventory for a related crafting operation.
---@param client Player
---@return table|nil character
---@return table|nil inventory
function marauth.crafting.ecosystem:GetInventory(client)
    if ( !marauth.inventory:CanInteract(client) ) then
        return
    end

    local character = client:GetCharacter()
    local inventory = character and character:GetInventory()
    if ( !istable(inventory) or !isfunction(inventory.Exchange) ) then
        return
    end

    return character, inventory
end

--- Resolves a backpack row and refuses issued or unavailable items.
---@param inventory table
---@param rowID number
---@return table|nil definition
---@return table|nil data
function marauth.crafting.ecosystem:GetRow(inventory, rowID)
    if ( !isnumber(rowID) or rowID <= 0 or rowID != math.floor(rowID) ) then
        return
    end

    local entry = inventory.items[rowID]
    local cached = marauth.item.row:Get(rowID)
    if ( !entry or !cached or cached.invID != inventory.id or cached.data.bIssued ) then
        return
    end

    return marauth.item:Get(entry.class), table.Copy(cached.data)
end

--- Selects exact backpack rows for an ingredient map without selecting protected rows.
---@param inventory table
---@param materials table
---@param excluded? table
---@return table|nil rowIDs
function marauth.crafting.ecosystem:SelectRows(inventory, materials, excluded)
    local result = {}
    for class, count in pairs(materials) do
        count = tonumber(count)
        if ( !count or count <= 0 or count != math.floor(count) or !marauth.item:Get(class) ) then
            return
        end

        local found = 0
        for rowID, entry in pairs(inventory.items) do
            if ( entry.class != class or (excluded and excluded[rowID]) ) then
                continue
            end

            local definition = self:GetRow(inventory, rowID)
            if ( !definition ) then
                continue
            end

            result[#result + 1] = rowID
            found = found + 1
            if ( found == count ) then
                break
            end
        end

        if ( found < count ) then
            return
        end
    end

    return result
end

--- Checks station capability and proximity through the ordinary crafting station service.
---@param client Player
---@param station Entity
---@param stationID string
---@return boolean
function marauth.crafting.ecosystem:CanUseStation(client, station, stationID)
    if ( !IsValid(station) or !marauth.inventory:CanInteract(client) ) then
        return false
    end

    if ( marauth.crafting:ResolveWorkbenchID(station:GetSyncVar("crafting.stationID", station.stationID)) != stationID ) then
        return false
    end

    if ( client:GetShootPos():DistToSqr(station:NearestPoint(client:GetShootPos())) > 128 ^ 2 ) then
        return false
    end

    if ( isfunction(marauth.crafting.CanUseStation) ) then
        return marauth.crafting:CanUseStation(client, station)
    end

    return station.CanPlayerUse == nil or station:CanPlayerUse(client) != false
end

--- Checks that a station's workbench offers repair (`bRepair`) and that the player can use it.
---@param client Player
---@param station Entity
---@return boolean
function marauth.crafting.ecosystem:CanRepairAt(client, station)
    if ( !IsValid(station) ) then
        return false
    end

    local stationID = marauth.crafting:ResolveWorkbenchID(station:GetSyncVar("crafting.stationID", station.stationID))
    local definition = marauth.crafting:GetWorkbench(stationID)
    if ( !definition or !definition.bRepair ) then
        return false
    end

    return self:CanUseStation(client, station, stationID)
end

--- Reports a related-operation result using the existing inventory action result channel.
---@param client Player
---@param bSuccess boolean
---@param reason? string
function marauth.crafting.ecosystem:Reply(client, bSuccess, reason)
    if ( !IsValid(client) ) then
        return
    end

    local payload = { ok = bSuccess, reason = reason }

    net.Start("marauth.inventory.actionResult")
        net.WriteTable(payload)
    net.Send(client)
end

--- Starts a revalidated timed operation without changing inventory until completion.
---@param client Player
---@param duration number
---@param label string
---@param check function
---@param complete function
---@return boolean
function marauth.crafting.ecosystem:Begin(client, duration, label, check, complete)
    local character, inventory = self:GetInventory(client)
    if ( !character or !check(client, character, inventory) ) then
        return false
    end

    local context = { character = character, inventory = inventory }

    return marauth.interaction:Begin(client, {
        duration = duration,
        label = label,
        cancelOnMovement = true,
        ctx = context,
        onCheck = function(actor, current)
            return actor:GetCharacter() == current.character and marauth.inventory:CanInteract(actor)
                and check(actor, current.character, current.inventory)
        end,
        onComplete = function(actor, current)
            if ( actor:GetCharacter() != current.character or !marauth.inventory:CanInteract(actor) ) then
                return
            end

            if ( check(actor, current.character, current.inventory) ) then
                complete(actor, current.character, current.inventory)
            end
        end,
    }) != nil
end

--- Stages skill progression with the same database exchange as the operation.
---@param spec table
---@param character table
---@param skillID? string
---@param amount? number
---@param publish? function
function marauth.crafting.ecosystem:StageAward(spec, character, skillID, amount, publish)
    local award = marauth.progression:StageSkillAward(character, skillID, tonumber(amount) or 0)
    spec.statements = award.statements

    spec.publish = function(result)
        award.publish()

        if ( publish ) then
            publish(result)
        end
    end
end

--- Converts a declared yield into exchange output entries.
---@param outputs table
---@return table|nil
function marauth.crafting.ecosystem:BuildOutputs(outputs)
    if ( !istable(outputs) or next(outputs) == nil ) then
        return
    end

    local result = {}
    for class, count in pairs(outputs) do
        if ( !marauth.item:Get(class) or !isnumber(count) or count <= 0 or count != math.floor(count) ) then
            return
        end

        result[#result + 1] = { class = class, count = count }
    end

    return result
end
