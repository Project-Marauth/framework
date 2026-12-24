--- Aim tests against invisible, non-solid boxes. Beds, water sources and loot volumes are all `SOLID_NONE` so the world underneath keeps every bullet, tool and use; the box is tested against the player's aim ray directly, and one real trace then decides whether something with its own use stands in the way.
---@realm shared

marauth.util = marauth.util or {}

--- Classes a player's aim may pass through to reach a volume: the world and plain props. A person, an item, a door or anything else with its own use keeps the press.
MARAUTH_VOLUME_SCENERY_CLASSES = {
    prop_physics = true,
    prop_physics_multiplayer = true,
    prop_dynamic = true,
    prop_dynamic_override = true,
}

--- Whether an entity is scenery a volume may be aimed through.
---@realm shared
---@param entity Entity|nil
---@return boolean
function marauth.util:IsVolumeScenery(entity)
    return !IsValid(entity) or entity:IsWorld() or MARAUTH_VOLUME_SCENERY_CLASSES[entity:GetClass()] == true
end

-- Seconds a set's list of volume positions is trusted before it is read from the entities again. Volumes only move when a builder edits one, so a second of lag there costs nothing, while the list is what lets an aim test skip every volume the player is nowhere near.
local VOLUME_LIST_LIFETIME = 1

-- Where each set's volumes stand and how far their boxes reach, keyed by the set. Weak keys, so a set that is thrown away takes its list with it.
local volumeLists = setmetatable({}, { __mode = "k" })

--- Returns where every volume of a set stands and the radius its box fits inside, read from the entities at most once per `VOLUME_LIST_LIFETIME`. Invalid entries are pruned from the set as the list is rebuilt.
---@param entities table<Entity, boolean> Set of candidate volumes.
---@return table list Array of `{ entity, x, y, z, radius }`.
local function getVolumeList(entities)
    local cache = volumeLists[entities]
    local now = CurTime()

    if ( cache and cache.expires > now ) then return cache.list end

    local list = {}

    for entity in pairs(entities) do
        if ( !IsValid(entity) ) then
            entities[entity] = nil
            continue
        end

        local mins, maxs = entity:GetHitboxMins(), entity:GetHitboxMaxs()
        local x, y, z = entity:GetPos():Unpack()

        list[#list + 1] = {
            entity = entity,
            x = x,
            y = y,
            z = z,
            radius = math.sqrt(math.max(mins.x ^ 2, maxs.x ^ 2) + math.max(mins.y ^ 2, maxs.y ^ 2) + math.max(mins.z ^ 2, maxs.z ^ 2)),
        }
    end

    volumeLists[entities] = { list = list, expires = now + VOLUME_LIST_LIFETIME }

    return list
end

--- Returns the volume under a player's crosshair, or nil. Every entity in the set must answer `GetHitboxMins` and `GetHitboxMaxs` in its own orientation. `slack` is how far in front of a box the aim may stop and still count, so a box sunk into its own prop keeps working while a wall in front of it does not.
---
--- The use prompt asks this for every set on every frame, so a volume is first measured against the player's eyes from a remembered position and only the ones within reach are read from the entity and tested against the aim ray. A volume a builder has just moved or placed can therefore take up to `VOLUME_LIST_LIFETIME` to answer from its new spot.
---@realm shared
---@param client Player
---@param entities table<Entity, boolean> Set of candidate volumes.
---@param reach number Furthest distance from the eyes a volume can be used from.
---@param slack number Units of overlap allowed in front of the box.
---@param filter? fun(entity: Entity): boolean Returns false to skip a volume.
---@return Entity|nil volume
---@return number|nil fraction Fraction of the aim ray at which the volume was entered.
function marauth.util:GetAimedVolume(client, entities, reach, slack, filter)
    if ( !IsValid(client) or !client:Alive() ) then return end

    local origin = client:GetShootPos()
    local originX, originY, originZ = origin:Unpack()
    local list = getVolumeList(entities)
    local ray, nearest, nearestFraction

    for i = 1, #list do
        local entry = list[i]
        local limit = reach + entry.radius
        local dx, dy, dz = entry.x - originX, entry.y - originY, entry.z - originZ
        if ( dx * dx + dy * dy + dz * dz > limit * limit ) then continue end

        local entity = entry.entity
        if ( !IsValid(entity) ) then continue end
        if ( filter and filter(entity) == false ) then continue end

        ray = ray or client:GetAimVector() * reach

        local hitPos, _, fraction = util.IntersectRayWithOBB(origin, ray, entity:GetPos(), entity:GetAngles(), entity:GetHitboxMins(), entity:GetHitboxMaxs())
        if ( hitPos and ( !nearest or fraction < nearestFraction ) ) then
            nearest, nearestFraction = entity, fraction
        end
    end

    if ( !nearest ) then return end

    local trace = util.TraceLine({
        start = origin,
        endpos = origin + ray,
        filter = client,
        mask = MASK_SOLID,
    })

    if ( !self:IsVolumeScenery(trace.Entity) ) then return end
    if ( trace.Fraction + slack / reach < nearestFraction ) then return end

    return nearest, nearestFraction
end
