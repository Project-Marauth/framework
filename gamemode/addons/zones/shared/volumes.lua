---@class marauth.zone
--- Zone subsystem: volume construction and spatial helpers.
marauth.zone = marauth.zone or {}

local boxMeta = {}
boxMeta.__index = boxMeta

--- Test whether a world position lies within this box volume.
---@realm shared
---@param pos Vector World position.
---@return boolean
function boxMeta:Contains(pos)
    return pos.x >= self.mins.x and pos.x <= self.maxs.x
       and pos.y >= self.mins.y and pos.y <= self.maxs.y
       and pos.z >= self.mins.z and pos.z <= self.maxs.z
end

--- Return the axis-aligned bounding box mins and maxs.
---@realm shared
---@return Vector mins
---@return Vector maxs
function boxMeta:AABB()
    return self.mins, self.maxs
end

--- Return the geometric center of the box.
---@realm shared
---@return Vector
function boxMeta:Center()
    return (self.mins + self.maxs) * 0.5
end

--- Build an axis-aligned box volume from two corner vectors.
---@realm shared
---@param a Vector First corner.
---@param b Vector Opposing corner.
---@return table Volume with Contains/AABB/Center methods.
function marauth.zone:MakeBox(a, b)
    if ( !isvector(a) or !isvector(b) ) then
        marauth.util:PrintWarning("[ZONE] MakeBox: non-vector corner")
        return setmetatable({ kind = "box", mins = Vector(0, 0, 0), maxs = Vector(0, 0, 0) }, boxMeta)
    end

    local mins = Vector(math.min(a.x, b.x), math.min(a.y, b.y), math.min(a.z, b.z))
    local maxs = Vector(math.max(a.x, b.x), math.max(a.y, b.y), math.max(a.z, b.z))

    if ( mins == maxs ) then
        marauth.util:PrintWarning("[ZONE] MakeBox: zero-volume")
    end

    return setmetatable({ kind = "box", mins = mins, maxs = maxs }, boxMeta)
end
