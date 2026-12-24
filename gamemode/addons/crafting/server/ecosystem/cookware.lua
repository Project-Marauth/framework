marauth.crafting.cooking.deployed = marauth.crafting.cooking.deployed or {}

--- Places an owner-bound station while retaining the same cookware instance for recipe escrow and returns.
---@param client Player
---@param rowID number
---@return boolean
function marauth.crafting.cooking:DeployCookware(client, rowID)
    local character, inventory = marauth.crafting.ecosystem:GetInventory(client)
    if ( !inventory ) then
        return false
    end

    local definition = marauth.crafting.ecosystem:GetRow(inventory, rowID)
    if ( !definition or marauth.durability:IsBroken(rowID, definition) ) then
        return false
    end

    local stationID

    for id, cookware in pairs(self.cookware) do
        if ( cookware.item == definition.id ) then
            stationID = id
            break
        end
    end

    if ( !stationID or !marauth.crafting:GetWorkbench(stationID) ) then
        return false
    end

    local existing = self.deployed[rowID]
    if ( IsValid(existing) ) then
        marauth.crafting:Open(client, existing)
        return true
    end

    local trace = util.TraceLine({
        start = client:EyePos(),
        endpos = client:EyePos() + client:GetAimVector() * 96,
        filter = client,
    })

    if ( !trace.Hit or trace.HitSky or client:GetPos():DistToSqr(trace.HitPos) > 128 ^ 2 ) then
        return false
    end

    local clearance = util.TraceHull({
        start = trace.HitPos + trace.HitNormal * 8,
        endpos = trace.HitPos + trace.HitNormal * 8,
        mins = Vector(-8, -8, 0),
        maxs = Vector(8, 8, 12),
        filter = client,
    })

    if ( clearance.StartSolid ) then
        return false
    end

    local station = ents.Create("marauth_portable_cookware")
    if ( !IsValid(station) ) then
        return false
    end

    station.stationID = stationID
    station.cookwareRowID = rowID
    station.cookwareCharacter = character
    station.cookwareInventoryID = inventory.id
    station:SetPos(trace.HitPos + trace.HitNormal * 2)
    station:SetAngles(Angle(0, client:EyeAngles().y, 0))
    station:Spawn()
    self.deployed[rowID] = station
    marauth.crafting:Open(client, station)

    return true
end

--- Validates both ordinary backpack ownership and the exact same-row private queue escrow.
---@param station Entity
---@return boolean
function marauth.crafting.cooking:IsCookwareAvailable(station)
    local character = station.cookwareCharacter
    local client = character and character:GetPlayer()
    local row = marauth.item.row:Get(station.cookwareRowID)
    if ( !IsValid(client) or client:GetCharacter() != character or !row ) then
        return false
    end

    if ( row.invID != station.cookwareInventoryID and row.data["transaction.inventory"] != station.cookwareInventoryID ) then
        return false
    end

    local definition = marauth.item:Get(row.class)
    local cookware = self.cookware[station.stationID]

    return definition and cookware and cookware.item == row.class and !marauth.durability:IsBroken(station.cookwareRowID, definition)
end
