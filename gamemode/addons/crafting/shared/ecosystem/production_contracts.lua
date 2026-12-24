--- Validates a complete batch and optional fuel budget without changing stock.
---@param count number
---@param required number
---@param fuel? number
---@param fuelCost? number
---@param bOutputAllowed? boolean
---@return boolean
---@return string|nil
function marauth.production:CanProcessBatch(count, required, fuel, fuelCost, bOutputAllowed)
    if ( !isnumber(count) or !isnumber(required) or required <= 0 or count < required ) then
        return false, "INCOMPLETE_BATCH"
    end

    if ( fuel != nil and (!isnumber(fuel) or fuel < (fuelCost or 1)) ) then
        return false, "NO_FUEL"
    end

    if ( bOutputAllowed == false ) then
        return false, "INVALID_OUTPUT"
    end

    return true
end

--- Checks contact between world bounds with a configured intake or delivery margin.
---@param first Entity
---@param second Entity
---@param margin? number
---@return boolean
function marauth.production:BoundsOverlap(first, second, margin)
    if ( !IsValid(first) or !IsValid(second) ) then
        return false
    end

    margin = tonumber(margin) or 0
    local minimum, maximum = first:WorldSpaceAABB()
    local low, high = second:WorldSpaceAABB()

    return low.x <= maximum.x + margin and high.x >= minimum.x - margin
        and low.y <= maximum.y + margin and high.y >= minimum.y - margin
        and low.z <= maximum.z + margin and high.z >= minimum.z - margin
end
