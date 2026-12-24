--- Shared bed logic: finding the bed a player is aiming at, and the bodies the World Editor previews a bed with.
---@realm shared

local BEDS = marauth.beds

--- Model candidates for each preview body. The first one installed is used, so a schema without the Willard citizens still gets a body.
BEDS.bodies = {
    male = { "models/willardnetworks/citizens/male_01.mdl", "models/humans/group01/male_07.mdl" },
    female = { "models/willardnetworks/citizens/female_01.mdl", "models/humans/group01/female_02.mdl" },
}

--- Choices of the World Editor's preview field: which body lies on the bed, and in which `rest` pose variant.
BEDS.previews = {
    { label = "@beds.preview.male.first", body = "male", pose = 1 },
    { label = "@beds.preview.male.second", body = "male", pose = 2 },
    { label = "@beds.preview.male.third", body = "male", pose = 3 },
    { label = "@beds.preview.male.fourth", body = "male", pose = 4 },
    { label = "@beds.preview.female.first", body = "female", pose = 1 },
    { label = "@beds.preview.female.second", body = "female", pose = 3 },
    { label = "@beds.preview.female.third", body = "female", pose = 4 },
}

--- Whether a bed is free to be aimed at.
---@param bed Entity
---@return boolean
local function isFree(bed)
    return !IsValid(bed:GetOccupant())
end

--- Returns the free bed under the player's crosshair, or nil. Beds are not solid, so the box is tested against the aim ray through `marauth.util:GetAimedVolume`.
---@realm shared
---@param client Player
---@return Entity|nil bed
function BEDS:GetAimedBed(client)
    if ( !client:Alive() or marauth.posing:IsPosing(client) ) then return end

    return marauth.util:GetAimedVolume(client, self.entities, MARAUTH_BED_REACH, MARAUTH_BED_SIGHT_SLACK, isFree)
end

--- Returns a record's hitbox, falling back to the default size for a bed that was never resized.
---@realm shared
---@param record table Authored layout record.
---@return Vector mins
---@return Vector maxs
function BEDS:GetRecordHitbox(record)
    local values = record.dupe and record.dupe.DT or {}

    return values.HitboxMins or MARAUTH_BED_HITBOX_MINS, values.HitboxMaxs or MARAUTH_BED_HITBOX_MAXS
end

--- Returns a record's World Editor geometry: the hitbox as its bounds and, on the client, the preview body lying at the origin.
---@realm shared
---@param record table Authored layout record.
---@return table geometry
function BEDS:GetPreviewGeometry(record)
    local mins, maxs = self:GetRecordHitbox(record)
    local geometry = { mins = mins, maxs = maxs, parts = {} }

    if ( CLIENT ) then
        local values = record.dupe and record.dupe.DT or {}
        geometry.parts[1] = self:GetPreviewPart(values.Preview)
    end

    return geometry
end

--- Writes a resized hitbox onto a record and returns the inspector values that save it.
---@realm shared
---@param record table Authored layout record.
---@param mins Vector
---@param maxs Vector
---@return table values
function BEDS:ResizeRecord(record, mins, maxs)
    record.dupe = record.dupe or {}
    record.dupe.DT = record.dupe.DT or {}
    record.dupe.DT.HitboxMins = mins
    record.dupe.DT.HitboxMaxs = maxs

    return { bedHitboxMins = mins, bedHitboxMaxs = maxs }
end

--- Whether a value is a whole hitbox corner within the limit.
---@param corner any
---@return boolean
local function isWithinLimit(corner)
    return isvector(corner) and math.max(math.abs(corner.x), math.abs(corner.y), math.abs(corner.z)) <= MARAUTH_BED_HITBOX_LIMIT
end

--- Refuses edits a bed cannot honour. A body only turns around its vertical axis, and a bed has no model to scale, so both would make the World Editor preview lie about the result.
---@realm shared
---@param record table Proposed authored record.
---@return boolean bAllowed
---@return string|nil reason
function BEDS:ValidateRecord(record)
    local angles = record.ang or angle_zero
    if ( math.abs(math.NormalizeAngle(angles.p)) > 0.5 or math.abs(math.NormalizeAngle(angles.r)) > 0.5 ) then
        return false, "@beds.validate.angles"
    end

    if ( ( record.appearance and record.appearance.scale or 1 ) != 1 ) then
        return false, "@beds.validate.scale"
    end

    local mins, maxs = self:GetRecordHitbox(record)
    if ( !isWithinLimit(mins) or !isWithinLimit(maxs) ) then
        return false, marauth.language:Pack("beds.validate.limit", MARAUTH_BED_HITBOX_LIMIT)
    end

    if ( mins.x >= maxs.x or mins.y >= maxs.y or mins.z >= maxs.z ) then
        return false, "@beds.validate.order"
    end

    return true
end
