--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    You may use, copy, modify, merge, publish, distribute, and sublicense this file
    under the terms of the LICENSE file included with this project.

    Attribution is required. If you use or modify this file, you must retain this notice.
]]

marauth.zone = marauth.zone or {}

local function SortPhysical(a, b)
    if ( a.priority == b.priority ) then
        return tostring(a.id) < tostring(b.id)
    end

    return a.priority > b.priority
end

local function SortVisible(a, b)
    if ( a.priority != b.priority ) then
        return a.priority > b.priority
    end

    if ( a._weight != b._weight ) then
        return a._weight > b._weight
    end

    return tostring(a.id) < tostring(b.id)
end

-- How a record is tested against a point in the physical lookup. A stock box or sphere is flattened to plain numbers; any other type that can contain a point keeps its own `Contains`.
local LOOKUP_BOX = 1
local LOOKUP_SPHERE = 2
local LOOKUP_CUSTOM = 3

--- Builds the two lists the evaluation walks: every record that can contain a point, and every record that can be seen from one. A tracked player is tested against all of them twenty times a second, so the lists are flat arrays and the stock shapes are stored as numbers, which keeps a test from reading a vector or calling into a type at all.
---@param zones table The zone library.
local function buildLookups(zones)
    local physical = {}
    local visible = {}

    for _, zone in pairs(zones.stored) do
        local implementation = zones.types[zone.type]
        if ( !implementation ) then continue end

        if ( implementation.Weight ) then
            visible[#visible + 1] = zone
        end

        if ( implementation.shape == "box" and isvector(zone.mins) and isvector(zone.maxs) ) then
            physical[#physical + 1] = {
                zone = zone,
                kind = LOOKUP_BOX,
                minX = zone.mins.x,
                minY = zone.mins.y,
                minZ = zone.mins.z,
                maxX = zone.maxs.x,
                maxY = zone.maxs.y,
                maxZ = zone.maxs.z,
            }
        elseif ( implementation.shape == "sphere" and isvector(zone.center) and isnumber(zone.radius) ) then
            physical[#physical + 1] = {
                zone = zone,
                kind = LOOKUP_SPHERE,
                x = zone.center.x,
                y = zone.center.y,
                z = zone.center.z,
                radiusSqr = zone.radius * zone.radius,
            }
        elseif ( zone.type != "pvs" and zone.type != "trace" and implementation.Contains ) then
            physical[#physical + 1] = {
                zone = zone,
                kind = LOOKUP_CUSTOM,
                Contains = implementation.Contains,
            }
        end
    end

    zones.physicalLookup = physical
    zones.visibleLookup = visible
    zones.lookupSource = zones.stored
end

--- Returns the physical and visibility lookups for the current records. They are rebuilt whenever the record table has been replaced, which is how every layout load and registry sync delivers a change, and whenever `RebuildCaches` clears `lookupSource`.
---@param zones table The zone library.
---@return table physical
---@return table visible
local function getLookups(zones)
    if ( zones.lookupSource != zones.stored or !zones.physicalLookup ) then
        buildLookups(zones)
    end

    return zones.physicalLookup, zones.visibleLookup
end

--- Returns physical zones containing a world point, with Parallax priority ordering.
---@param position Vector
---@return table
function marauth.zone:AtPos(position)
    local result = {}
    if ( !isvector(position) ) then
        return result
    end

    local physical = getLookups(self)
    local x, y, z = position:Unpack()

    for i = 1, #physical do
        local entry = physical[i]
        local kind = entry.kind
        local bInside

        if ( kind == LOOKUP_BOX ) then
            bInside = x >= entry.minX and x <= entry.maxX and y >= entry.minY and y <= entry.maxY and z >= entry.minZ and z <= entry.maxZ
        elseif ( kind == LOOKUP_SPHERE ) then
            local dx, dy, dz = x - entry.x, y - entry.y, z - entry.z
            bInside = dx * dx + dy * dy + dz * dz <= entry.radiusSqr
        else
            bInside = entry.Contains(entry.zone, position)
        end

        if ( bInside and self:IsActive(entry.zone) ) then
            result[#result + 1] = entry.zone
        end
    end

    if ( result[2] != nil ) then
        table.sort(result, SortPhysical)
    end

    return result
end

--- Returns visible PVS and trace zones, ordered by priority, weight, and stable identity.
---@param entity Entity
---@return table
function marauth.zone:VisibleZones(entity)
    local result = {}
    if ( !IsValid(entity) ) then
        return result
    end

    local _, visible = getLookups(self)
    if ( visible[1] == nil ) then
        return result
    end

    local position = entity:WorldSpaceCenter()

    for i = 1, #visible do
        local zone = visible[i]
        local implementation = self.types[zone.type]
        if ( !self:IsActive(zone) or !implementation or !implementation.Weight ) then
            continue
        end

        local weight = implementation.Weight(zone, position, entity)
        if ( weight > 0 ) then
            local entry = table.Copy(zone)
            entry._weight = weight
            result[#result + 1] = entry
        end
    end

    table.sort(result, SortVisible)

    return result
end

--- Gives physical zones precedence over visible zones when resolving dominance.
---@param entity Entity
---@return table
function marauth.zone:BlendFor(entity)
    if ( !IsValid(entity) ) then
        return { physical = {}, visible = {} }
    end

    local physical = self:AtPos(entity:WorldSpaceCenter())
    local visible = self:VisibleZones(entity)

    return {
        physical = physical,
        visible = visible,
        dominant = physical[1] or visible[1],
    }
end

--- Returns current dominance before tracking hysteresis.
---@param entity Entity
---@return table|nil
function marauth.zone:GetDominant(entity)
    return self:BlendFor(entity).dominant
end

--- Returns the highest-priority logical zone at a point for existing gameplay consumers.
---@param position Vector
---@return table|nil
function marauth.zone:GetAtPosition(position)
    return self:GetLogical(self:AtPos(position)[1])
end

--- Returns logical physical memberships without duplicate linked boxes.
---@param position Vector
---@return table
function marauth.zone:GetAllAtPosition(position)
    local result = {}
    local seen = {}

    for _, zone in ipairs(self:AtPos(position)) do
        local logical = self:GetLogical(zone)
        if ( logical and !seen[logical.id] ) then
            seen[logical.id] = true
            result[#result + 1] = logical
        end
    end

    return result
end
