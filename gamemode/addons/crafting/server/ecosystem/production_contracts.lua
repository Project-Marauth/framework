--- Validates free cargo, schema ownership, capacity and contact before fuel, material or product intake.
---@param station Entity
---@param cargo Entity
---@param policy table
---@return boolean
function marauth.production:CanAcceptInput(station, cargo, policy)
    if ( !IsValid(station) or !IsValid(cargo) or !istable(policy) ) then
        return false
    end

    if ( IsValid(cargo:GetParent()) or (policy.IsConsumed and policy.IsConsumed(cargo)) ) then
        return false
    end

    if ( policy.classes and !policy.classes[cargo:GetClass()] ) then
        return false
    end

    if ( policy.IsReserved and policy.IsReserved(station) ) then
        return false
    end

    if ( policy.HasConstraints and policy.HasConstraints(cargo) ) then
        return false
    end

    if ( policy.CanHandle and !policy.CanHandle(cargo) ) then
        return false
    end

    if ( policy.HasCapacity and !policy.HasCapacity(station) ) then
        return false
    end

    return self:BoundsOverlap(station, cargo, policy.margin)
end

--- Creates a physical output and rejects obstructed space before the schema consumes batch inputs.
---@param station Entity
---@param className string
---@param policy? table
---@return Entity|nil
---@return table|nil details
function marauth.production:SpawnOutput(station, className, policy)
    if ( !IsValid(station) or !isstring(className) ) then
        return
    end

    policy = policy or {}
    local output = ents.Create(className)
    if ( !IsValid(output) ) then
        return nil, {reason = "Unavailable", bBlocked = true}
    end

    output:SetPos(station:GetPos())
    output:SetAngles(station:GetAngles())
    output:Spawn()

    if ( !IsValid(output) ) then
        return nil, {reason = "Unavailable", bBlocked = true}
    end

    local minimum = output:OBBMins()
    local stationMaximum = station:OBBMaxs()
    local position = station:LocalToWorld(Vector(0, stationMaximum.y / 4 - minimum.y + 16, stationMaximum.z - minimum.z + 18))
    if ( policy.GetPosition ) then
        position = policy.GetPosition(station, output)
    end

    output:SetPos(position)
    local worldMinimum, worldMaximum = output:WorldSpaceAABB()
    local trace = util.TraceHull({
        start = position,
        endpos = position,
        mins = worldMinimum - position,
        maxs = worldMaximum - position,
        filter = output,
        mask = MASK_SOLID,
    })
    local bInWorld = util.IsInWorld(position)
    local bBlocked = trace.Hit or trace.StartSolid or !bInWorld
    local reason = !bInWorld and "Outside world" or (bBlocked and "Blocked" or "Clear")
    if ( bBlocked and IsValid(trace.Entity) ) then
        reason = reason .. ": " .. trace.Entity:GetClass()
    end

    local details = {
        position = position,
        minimum = worldMinimum - position,
        maximum = worldMaximum - position,
        bBlocked = bBlocked,
        reason = reason,
        time = CurTime(),
    }

    if ( bBlocked ) then
        output:Remove()
        return nil, details
    end

    output:Activate()

    return output, details
end

--- Validates a provenance record and physical cargo before delivery policy changes destination stock.
---@param cargo Entity
---@param destination Entity
---@param policy table
---@return boolean
function marauth.production:CanDeliver(cargo, destination, policy)
    if ( !istable(policy) or !istable(policy.record) or policy.record.bDelivered ) then
        return false
    end

    return self:CanAcceptInput(destination, cargo, policy)
end

--- Runs a combined row transaction for industrial disassembly or inventory-facing production.
---@param client Player
---@param spec table
---@param validate function
---@param callback function
---@return boolean
function marauth.production:Exchange(client, spec, validate, callback)
    local character, inventory = marauth.crafting.ecosystem:GetInventory(client)
    if ( !character or !validate(client, character, inventory) ) then
        return false
    end

    inventory:Exchange(spec, callback)

    return true
end
