--- Shared loot volume logic: finding the volume a player is aiming at and the World Editor record helpers.
---@realm shared

local VOLUMES = marauth.lootVolumes

--- Returns the volume under the player's crosshair, or nil. Volumes are not solid, so the box is tested against the aim ray through `marauth.util:GetAimedVolume`.
---@realm shared
---@param client Player
---@return Entity|nil volume
function VOLUMES:GetAimedVolume(client)
    if ( !IsValid(client) or !client:Alive() ) then return end

    return marauth.util:GetAimedVolume(client, self.entities, MARAUTH_LOOT_VOLUME_REACH, MARAUTH_LOOT_VOLUME_SIGHT_SLACK)
end

--- Returns a record's hitbox, falling back to the default size for a volume that was never resized.
---@realm shared
---@param record table Authored layout record.
---@return Vector mins
---@return Vector maxs
function VOLUMES:GetRecordHitbox(record)
    local values = record.dupe and record.dupe.DT or {}

    return values.HitboxMins or MARAUTH_LOOT_VOLUME_HITBOX_MINS, values.HitboxMaxs or MARAUTH_LOOT_VOLUME_HITBOX_MAXS
end

--- Returns a record's World Editor geometry: the hitbox as its bounds.
---@realm shared
---@param record table Authored layout record.
---@return table geometry
function VOLUMES:GetPreviewGeometry(record)
    local mins, maxs = self:GetRecordHitbox(record)

    return { mins = mins, maxs = maxs, parts = {} }
end

--- Writes a resized hitbox onto a record and returns the inspector values that save it.
---@realm shared
---@param record table Authored layout record.
---@param mins Vector
---@param maxs Vector
---@return table values
function VOLUMES:ResizeRecord(record, mins, maxs)
    record.dupe = record.dupe or {}
    record.dupe.DT = record.dupe.DT or {}
    record.dupe.DT.HitboxMins = mins
    record.dupe.DT.HitboxMaxs = maxs

    return { lootVolumeHitboxMins = mins, lootVolumeHitboxMaxs = maxs }
end

--- Whether a value is a whole hitbox corner within the limit.
---@param corner any
---@return boolean
local function isWithinLimit(corner)
    return isvector(corner) and math.max(math.abs(corner.x), math.abs(corner.y), math.abs(corner.z)) <= MARAUTH_LOOT_VOLUME_HITBOX_LIMIT
end

--- Refuses edits a volume cannot honour: it has no model to scale, and its box must stay a box. A volume without a loot profile is allowed, and stays inert until one is picked, because the editor runs this on every move and delete as well.
---@realm shared
---@param record table Proposed authored record.
---@return boolean bAllowed
---@return string|nil reason
function VOLUMES:ValidateRecord(record)
    if ( ( record.appearance and record.appearance.scale or 1 ) != 1 ) then
        return false, "@lootvolumes.validate.scale"
    end

    local mins, maxs = self:GetRecordHitbox(record)
    if ( !isWithinLimit(mins) or !isWithinLimit(maxs) ) then
        return false, marauth.language:Pack("lootvolumes.validate.limit", MARAUTH_LOOT_VOLUME_HITBOX_LIMIT)
    end

    if ( mins.x >= maxs.x or mins.y >= maxs.y or mins.z >= maxs.z ) then
        return false, "@lootvolumes.validate.order"
    end

    return true
end
