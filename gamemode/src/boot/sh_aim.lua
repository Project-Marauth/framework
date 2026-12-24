--- Aim tests that forgive small entities. A thin or tiny prop such as a pencil is hard to keep a crosshair on, so its aim bounds reach past its collision box, and the smaller the box, the further they reach. The plain trace always decides first; the padded bounds only settle what the player meant when that trace found nothing usable and nothing but scenery under the crosshair.
---@realm shared

marauth.util = marauth.util or {}

--- Units the aim bounds of an entity with no size at all reach past its collision box on every side.
MARAUTH_AIM_PADDING_MAX = 8

--- Diagonal of a collision box, in units, from which an entity's aim bounds no longer reach past it. Between no size and this one the padding shrinks in a straight line, so a pencil gains about seven units on every side and a crate none.
MARAUTH_AIM_PADDING_SIZE = 48

-- Each entity's padded box in its own orientation, measured again only when its model changes. Weak keys, so a removed entity takes its box with it.
local paddedBounds = setmetatable({}, { __mode = "k" })

-- The aim search runs every frame on the client, so its trace, its ray, its sweep box and its candidate lists are written over each time instead of allocated.
local aimTraceResult = {}
local aimTrace = { output = aimTraceResult, mask = MASK_SOLID }
local aimEnd = Vector()
local aimDelta = Vector()
local sweepMins = Vector()
local sweepMaxs = Vector()
local candidates = {}
local candidateScores = {}

--- Returns an entity's padded aim box, measured again when the entity's model has changed, or nil for an entity with no size.
---@param entity Entity
---@return table|nil bounds Fields `model`, `padding`, `mins` and `maxs`, in the entity's own orientation.
local function getPaddedBounds(entity)
    local model = entity:GetModel()
    local bounds = paddedBounds[entity]
    if ( bounds and bounds.model == model ) then return bounds end

    local mins, maxs = entity:OBBMins(), entity:OBBMaxs()
    local size = mins:Distance(maxs)
    if ( size <= 0 ) then return end

    local padding = MARAUTH_AIM_PADDING_MAX * math.max(1 - size / MARAUTH_AIM_PADDING_SIZE, 0)
    local offset = Vector(padding, padding, padding)

    bounds = { model = model, padding = padding, mins = mins - offset, maxs = maxs + offset }
    paddedBounds[entity] = bounds

    return bounds
end

--- Whether an entity can be caught by padded aim bounds at all: something solid and drawn that stands on its own, never a player or anything carried.
---@param client Player
---@param entity Entity
---@return boolean
local function isPaddable(client, entity)
    return entity != client and !entity:IsPlayer() and entity:GetSolid() != SOLID_NONE and !entity:GetNoDraw() and !IsValid(entity:GetParent())
end

--- Fills the candidate lists with every entity whose padded aim bounds the aim ray crosses, ordered so the one whose centre lies nearest the line of aim comes first. Only entities a box of `MARAUTH_AIM_PADDING_MAX` swept along the ray touches are looked at, which is far cheaper than searching a sphere around the eyes. Reads the ray from `aimDelta` and `aimEnd`.
---@param client Player
---@param origin Vector Start of the aim ray.
---@param aim Vector Normalised aim direction.
---@param skip Entity|nil Entity the plain trace already turned down.
---@return number count
local function findCandidates(client, origin, aim, skip)
    local count = 0
    local padding = MARAUTH_AIM_PADDING_MAX

    sweepMins:SetUnpacked(-padding, -padding, -padding)
    sweepMaxs:SetUnpacked(padding, padding, padding)

    local nearby = ents.FindAlongRay(origin, aimEnd, sweepMins, sweepMaxs)

    for i = 1, #nearby do
        local entity = nearby[i]
        if ( entity == skip or !isPaddable(client, entity) ) then continue end

        local bounds = getPaddedBounds(entity)
        if ( !bounds or bounds.padding <= 0 ) then continue end
        if ( !util.IntersectRayWithOBB(origin, aimDelta, entity:GetPos(), entity:GetAngles(), bounds.mins, bounds.maxs) ) then continue end

        local direction = entity:WorldSpaceCenter()
        direction:Sub(origin)
        direction:Normalize()

        local score = direction:Dot(aim)
        local slot = count + 1

        while ( slot > 1 and candidateScores[slot - 1] < score ) do
            candidates[slot], candidateScores[slot] = candidates[slot - 1], candidateScores[slot - 1]
            slot = slot - 1
        end

        candidates[slot], candidateScores[slot] = entity, score
        count = count + 1
    end

    return count
end

--- Whether nothing solid stands between the eyes and an entity's centre.
---@param client Player
---@param origin Vector Eye position.
---@param entity Entity
---@return boolean
local function isInSight(client, origin, entity)
    aimTrace.start = origin
    aimTrace.endpos = entity:WorldSpaceCenter()
    aimTrace.filter = client

    util.TraceLine(aimTrace)

    return !aimTraceResult.Hit or aimTraceResult.Entity == entity
end

--- Returns how far an entity's aim bounds reach past its collision box on every side: `MARAUTH_AIM_PADDING_MAX` for a box of no size, falling in a straight line to nothing at `MARAUTH_AIM_PADDING_SIZE`.
---@realm shared
---@param entity Entity
---@return number padding Units.
function marauth.util:GetAimPadding(entity)
    local bounds = IsValid(entity) and getPaddedBounds(entity)

    return bounds and bounds.padding or 0
end

--- Returns the entity a player means to aim at, as judged by `accept`. The plain aim trace wins whenever `accept` takes what it hit. When it hit only scenery (`marauth.util:IsVolumeScenery`), the small entities nearby whose padded aim bounds the ray crosses are tried, the one nearest the line of aim first, and the first that `accept` takes and the eyes can see is returned. A `ShouldPadAim(client)` listener answers false to keep padded bounds out of it, as a volume the player is aiming into does. Whatever `accept` returned for the entity comes back with it.
---@realm shared
---@param client Player
---@param reach number Length of the aim ray.
---@param accept fun(entity: Entity): any Returns a truthy value for an entity the caller can use.
---@return Entity|nil entity
---@return any accepted What `accept` returned for the entity.
function marauth.util:GetAimedEntity(client, reach, accept)
    if ( !IsValid(client) ) then return end

    local origin = client:GetShootPos()
    local aim = client:GetAimVector()

    aimDelta:Set(aim)
    aimDelta:Mul(reach)
    aimEnd:Set(origin)
    aimEnd:Add(aimDelta)

    aimTrace.start = origin
    aimTrace.endpos = aimEnd
    aimTrace.filter = client

    util.TraceLine(aimTrace)

    local hit = aimTraceResult.Entity
    local accepted = IsValid(hit) and accept(hit)
    if ( accepted ) then return hit, accepted end
    if ( !self:IsVolumeScenery(hit) ) then return end

    local count = findCandidates(client, origin, aim, hit)
    local entity

    if ( count > 0 and hook.Run("ShouldPadAim", client) != false ) then
        for i = 1, count do
            local candidate = candidates[i]
            accepted = accept(candidate)

            if ( accepted and isInSight(client, origin, candidate) ) then
                entity = candidate
                break
            end
        end
    end

    for i = 1, count do
        candidates[i] = nil
    end

    if ( entity ) then return entity, accepted end
end
