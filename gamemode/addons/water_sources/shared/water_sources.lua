--- Shared water source logic: finding the source a player is aiming at, the container they could fill, and the World Editor record helpers.
---@realm shared

local SOURCES = marauth.waterSources

--- Returns the source under the player's crosshair, or nil. Sources are not solid, so the box is tested against the aim ray through `marauth.util:GetAimedVolume`.
---@realm shared
---@param client Player
---@return Entity|nil source
function SOURCES:GetAimedSource(client)
    if ( !IsValid(client) or !client:Alive() ) then return end

    return marauth.util:GetAimedVolume(client, self.entities, MARAUTH_WATER_REACH, MARAUTH_WATER_SIGHT_SLACK)
end

--- Returns the class an empty container becomes at a source: `fillsIntoClean` at a clean source when the item declares one, otherwise `fillsInto`.
---@realm shared
---@param definition table Item definition of the empty container.
---@param bClean boolean Whether the source gives clean water.
---@return string|nil class
function SOURCES:GetFilledClass(definition, bClean)
    if ( !istable(definition) ) then return end

    if ( bClean and isstring(definition.fillsIntoClean) ) then return definition.fillsIntoClean end

    return isstring(definition.fillsInto) and definition.fillsInto or nil
end

--- Returns the first row in the player's backpack that a source could fill, and what it would become.
---@realm shared
---@param client Player
---@param source Entity
---@return number|nil rowID
---@return string|nil filledClass
---@return table|nil definition
function SOURCES:GetFillTarget(client, source)
    local inventory = IsValid(client) and client:GetInventory() or nil
    if ( !istable(inventory) ) then return end

    local bClean = IsValid(source) and source:GetClean() or false
    for rowID, _, definition in inventory:Items_Iter() do
        local filledClass = self:GetFilledClass(definition, bClean)
        if ( filledClass and marauth.item:Get(filledClass) ) then
            return rowID, filledClass, definition
        end
    end
end

--- Returns a record's hitbox, falling back to the default size for a source that was never resized.
---@realm shared
---@param record table Authored layout record.
---@return Vector mins
---@return Vector maxs
function SOURCES:GetRecordHitbox(record)
    local values = record.dupe and record.dupe.DT or {}

    return values.HitboxMins or MARAUTH_WATER_HITBOX_MINS, values.HitboxMaxs or MARAUTH_WATER_HITBOX_MAXS
end

--- Returns a record's World Editor geometry: the hitbox as its bounds.
---@realm shared
---@param record table Authored layout record.
---@return table geometry
function SOURCES:GetPreviewGeometry(record)
    local mins, maxs = self:GetRecordHitbox(record)

    return { mins = mins, maxs = maxs, parts = {} }
end

--- Writes a resized hitbox onto a record and returns the inspector values that save it.
---@realm shared
---@param record table Authored layout record.
---@param mins Vector
---@param maxs Vector
---@return table values
function SOURCES:ResizeRecord(record, mins, maxs)
    record.dupe = record.dupe or {}
    record.dupe.DT = record.dupe.DT or {}
    record.dupe.DT.HitboxMins = mins
    record.dupe.DT.HitboxMaxs = maxs

    return { waterHitboxMins = mins, waterHitboxMaxs = maxs }
end

--- Whether a value is a whole hitbox corner within the limit.
---@param corner any
---@return boolean
local function isWithinLimit(corner)
    return isvector(corner) and math.max(math.abs(corner.x), math.abs(corner.y), math.abs(corner.z)) <= MARAUTH_WATER_HITBOX_LIMIT
end

--- Refuses edits a source cannot honour: it has no model to scale, and its box must stay a box.
---@realm shared
---@param record table Proposed authored record.
---@return boolean bAllowed
---@return string|nil reason
function SOURCES:ValidateRecord(record)
    if ( ( record.appearance and record.appearance.scale or 1 ) != 1 ) then
        return false, "@watersources.validate.scale"
    end

    local mins, maxs = self:GetRecordHitbox(record)
    if ( !isWithinLimit(mins) or !isWithinLimit(maxs) ) then
        return false, marauth.language:Pack("watersources.validate.limit", MARAUTH_WATER_HITBOX_LIMIT)
    end

    if ( mins.x >= maxs.x or mins.y >= maxs.y or mins.z >= maxs.z ) then
        return false, "@watersources.validate.order"
    end

    return true
end
