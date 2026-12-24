marauth.addon:Require("zone")

--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    You may use, copy, modify, merge, publish, distribute, and sublicense this file
    under the terms of the LICENSE file included with this project.

    Attribution is required. If you use or modify this file, you must retain this notice.
]]

local ZONE = marauth.zone

local function ValidateRadial(spec, bPhysical)
    local origin = bPhysical and spec.center or spec.origin
    if ( !ZONE:IsFiniteVector(origin) ) then
        return false, "@zones.error.finiteOrigin"
    end

    if ( !bPhysical and spec.radius == nil ) then
        return true
    end

    if ( !isnumber(spec.radius) or spec.radius != spec.radius or spec.radius < 0 or spec.radius > 131072 ) then
        return false, "@zones.error.radius"
    end

    if ( bPhysical and spec.radius <= 0 ) then
        return false, "@zones.error.sphereRadius"
    end

    return true
end

local function HasLineOfSight(entity, startPos, endPos, mask)
    local trace = util.TraceLine({
        start = startPos,
        endpos = endPos,
        filter = entity,
        mask = mask,
    })

    return !trace.Hit or trace.HitPos:DistToSqr(endPos) <= 25
end

local function VisibilityWeight(spec, pos, entity, bPVS)
    if ( !IsValid(entity) ) then
        return 0
    end

    local distance = pos:Distance(spec.origin)
    if ( spec.radius and distance >= spec.radius ) then
        return 0
    end

    if ( bPVS ) then
        if ( SERVER and !entity:TestPVS(spec.origin) ) then
            return 0
        end

        if ( CLIENT and bit.band(util.PointContents(spec.origin), CONTENTS_SOLID) == CONTENTS_SOLID ) then
            return 0
        end
    end

    local startPos = bPVS and entity.EyePos and entity:EyePos() or pos
    if ( !HasLineOfSight(entity, startPos, spec.origin, bPVS and MASK_VISIBLE or MASK_VISIBLE_AND_NPCS) ) then
        return 0
    end

    return spec.radius and 1 - distance / spec.radius or 1
end

-- `shape` names a geometry the evaluation may test from the record's own numbers instead of calling `Contains`. A type that replaces one of these without it is still asked through its `Contains`.
ZONE:RegisterType("box", {
    shape = "box",
    Validate = function(spec)
        if ( !ZONE:IsFiniteVector(spec.mins) or !ZONE:IsFiniteVector(spec.maxs) ) then
            return false, "@zones.error.boxVectors"
        end

        if ( spec.mins.x > spec.maxs.x or spec.mins.y > spec.maxs.y or spec.mins.z > spec.maxs.z ) then
            return false, "@zones.error.boxOrder"
        end

        return true
    end,
    AABB = function(spec)
        return spec.mins, spec.maxs
    end,
    Contains = function(spec, pos)
        return pos.x >= spec.mins.x and pos.x <= spec.maxs.x
            and pos.y >= spec.mins.y and pos.y <= spec.maxs.y
            and pos.z >= spec.mins.z and pos.z <= spec.maxs.z
    end,
})

ZONE:RegisterType("sphere", {
    shape = "sphere",
    Validate = function(spec)
        return ValidateRadial(spec, true)
    end,
    AABB = function(spec)
        local extent = Vector(spec.radius, spec.radius, spec.radius)
        return spec.center - extent, spec.center + extent
    end,
    Contains = function(spec, pos)
        return spec.center:DistToSqr(pos) <= spec.radius * spec.radius
    end,
})

ZONE:RegisterType("pvs", {
    Validate = function(spec)
        return ValidateRadial(spec, false)
    end,
    AABB = function(spec)
        return spec.origin, spec.origin
    end,
    Contains = function()
        return false
    end,
    Weight = function(spec, pos, entity)
        return VisibilityWeight(spec, pos, entity, true)
    end,
})

ZONE:RegisterType("trace", {
    Validate = function(spec)
        return ValidateRadial(spec, false)
    end,
    AABB = function(spec)
        return spec.origin, spec.origin
    end,
    Contains = function()
        return false
    end,
    Weight = function(spec, pos, entity)
        return VisibilityWeight(spec, pos, entity, false)
    end,
})
