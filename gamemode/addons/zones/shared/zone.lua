--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    You may use, copy, modify, merge, publish, distribute, and sublicense this file
    under the terms of the LICENSE file included with this project.

    Attribution is required. If you use or modify this file, you must retain this notice.
]]

---@class marauth.zone
--- Parallax zone specifications backed by the authoritative live build layout.
---@field stored table<string, table> Physical and visibility records keyed by stable placement ID.
---@field logical table<string, table> Linked records combined for gameplay effects and legacy consumers.
marauth.zone = marauth.zone or {}
marauth.zone.types = marauth.zone.types or {}
marauth.zone.stored = marauth.zone.stored or {}
marauth.zone.logical = marauth.zone.logical or {}
marauth.zone.list = marauth.zone.list or {}
marauth.zone.byID = marauth.zone.byID or {}
marauth.zone.byCategory = marauth.zone.byCategory or {}
marauth.zone.playerState = marauth.zone.playerState or {}

--- Registers a Parallax geometry implementation.
---@param typeName string
---@param implementation table
function marauth.zone:RegisterType(typeName, implementation)
    self.types[typeName] = implementation
    self.lookupSource = nil
end

--- Returns a registered zone geometry implementation.
---@param typeName string
---@return table|nil
function marauth.zone:GetType(typeName)
    return self.types[typeName]
end

--- Checks finite authored coordinates.
---@param value Vector
---@return boolean
function marauth.zone:IsFiniteVector(value)
    if ( !isvector(value) ) then
        return false
    end

    for _, component in ipairs({ value.x, value.y, value.z }) do
        if ( component != component or math.abs(component) > 131072 ) then
            return false
        end
    end

    return true
end

--- Validates common fields and the chosen zone geometry.
---@param spec table
---@return boolean
---@return string|nil
function marauth.zone:ValidateSpec(spec)
    if ( !istable(spec) ) then
        return false, "@zones.error.spec"
    end

    if ( !isstring(spec.name) or string.Trim(spec.name) == "" or #spec.name > 96 ) then
        return false, "@zones.error.name"
    end

    if ( !isnumber(spec.priority) or spec.priority != spec.priority or math.abs(spec.priority) > 999999 ) then
        return false, "@zones.error.priority"
    end

    if ( !istable(spec.flags or {}) or !istable(spec.data or {}) ) then
        return false, "@zones.error.tables"
    end

    local data = spec.data or {}
    if ( data.effects != nil ) then
        if ( !istable(data.effects) ) then
            return false, "@zones.error.effects"
        end

        for i = 1, #data.effects do
            local effect = data.effects[i]
            if ( !istable(effect) or !isstring(effect.id) or effect.id == "" ) then
                return false, "@zones.error.effectId"
            end
        end
    end

    if ( data.category != nil ) then
        if ( !istable(data.category) ) then
            return false, "@zones.error.categories"
        end

        for i = 1, #data.category do
            if ( !isstring(data.category[i]) ) then
                return false, "@zones.error.category"
            end
        end
    end

    for _, effectID in ipairs({ "restricted", "radiation", "ambience", "screen", "hook", "falldamage" }) do
        if ( data[effectID] != nil and !istable(data[effectID]) ) then
            return false, marauth.language:Pack("zones.error.effectParams", effectID)
        end
    end

    local implementation = self.types[spec.type]
    if ( !implementation ) then
        return false, "@zones.error.type"
    end

    return implementation.Validate(spec)
end

--- Returns whether this record participates in gameplay evaluation.
---@param zone table
---@return boolean
function marauth.zone:IsActive(zone)
    if ( zone.enabled == false ) then
        return false
    end

    if ( CLIENT and zone._active != nil ) then
        return zone._active
    end

    return !marauth.builder or !marauth.builder.IsLayerEnabled or marauth.builder:IsLayerEnabled(zone.layer or "base")
end

--- Rebuilds compatibility projections while retaining Parallax specifications as the source.
function marauth.zone:RebuildCaches()
    self.logical = {}
    self.list = {}
    self.byID = {}
    self.byCategory = {}
    self.lookupSource = nil

    local ids = table.GetKeys(self.stored)
    table.sort(ids, function(a, b)
        return tostring(a) < tostring(b)
    end)

    for i = 1, #ids do
        local zone = self.stored[ids[i]]
        local logicalID = zone.logicalID or zone.id
        local logical = self.logical[logicalID]

        if ( !logical ) then
            logical = table.Copy(zone)
            for key, value in pairs(zone.data or {}) do
                logical[key] = value
            end

            logical.id = logicalID
            logical.name = zone.name
            logical.type = zone.type
            logical.priority = zone.priority
            logical.flags = zone.flags or {}
            logical.data = zone.data or {}
            logical.effects = table.Copy(logical.data.effects or {})
            logical.threat = logical.data.threat or "neutral"
            logical.color = logical.data.color or MARAUTH_COLOR_WHITE
            logical.category = logical.data.category or {}
            logical.volumes = {}
            logical.records = {}
            logical.enabled = false
            self.logical[logicalID] = logical
            self.list[#self.list + 1] = logical

            if ( logical.flags.safezone == true ) then
                logical.effects[#logical.effects + 1] = { id = "safezone" }
            end

            for _, effectID in ipairs({ "restricted", "radiation", "ambience", "screen", "hook", "falldamage" }) do
                local parameters = logical.data[effectID]
                if ( istable(parameters) ) then
                    local effect = table.Copy(parameters)
                    effect.id = effectID
                    logical.effects[#logical.effects + 1] = effect
                end
            end

            for j = 1, #logical.category do
                local category = logical.category[j]
                self.byCategory[category] = self.byCategory[category] or {}
                self.byCategory[category][#self.byCategory[category] + 1] = logical
            end
        end

        logical.records[#logical.records + 1] = zone
        logical.enabled = logical.enabled or self:IsActive(zone)

        if ( zone.type == "box" ) then
            logical.volumes[#logical.volumes + 1] = self:MakeBox(zone.mins, zone.maxs)
        end

        self.byID[zone.id] = zone
        self.byID[logicalID] = logical
    end
end

--- Rehydrates the builder's saved records without writing or resetting unchanged tracking state, then fires `OnZoneLayoutLoaded` for anything derived from zone geometry or data.
function marauth.zone:LoadLayout()
    self.stored = {}

    if ( SERVER ) then
        self.editSession = self.editSession or marauth.builder:NewID()
        self.editSerial = self.editSerial or 0
        self.editVersions = self.editVersions or {}
    end

    for id, source in pairs(marauth.builder and marauth.builder.layout and marauth.builder.layout.zones or {}) do
        local zone = table.Copy(source)
        zone.id = tostring(id)
        zone.owner = zone.owner or "shared"
        zone.layer = zone.layer or "base"
        zone._editToken = nil
        zone._active = nil

        local bValid, reason = self:ValidateSpec(zone)
        if ( bValid ) then
            if ( SERVER ) then
                local previous = self.editVersions[zone.id]
                if ( !previous or !marauth.builder:ValuesEqual(previous.source, zone) ) then
                    self.editSerial = self.editSerial + 1
                    previous = { source = table.Copy(zone), token = self.editSession .. ":" .. self.editSerial }
                    self.editVersions[zone.id] = previous
                end

                zone._editToken = previous.token
            end

            self.stored[zone.id] = zone
        else
            marauth.util:PrintWarning("[Zones] Retaining unavailable layout record " .. tostring(id) .. ": " .. tostring(reason))
        end
    end

    if ( SERVER ) then
        for id in pairs(self.editVersions) do
            if ( !self.stored[id] ) then
                self.editVersions[id] = nil
            end
        end
    end

    self:RebuildCaches()

    if ( SERVER and self.BroadcastRegistry ) then
        self:BroadcastRegistry()
    end

    hook.Run("OnZoneLayoutLoaded")
end

--- Converts an old multi-volume zone into linked Parallax specifications without changing saved data.
---@param id string
---@param source table
---@return table<string, table>
function marauth.zone:ImportLegacy(id, source)
    local result = {}
    if ( !istable(source) ) then
        return result
    end

    local owner = tostring(source.owner or source.by or "shared")
    if ( !string.match(owner, "^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") ) then
        owner = "shared"
    end

    if ( source.type and self.types[source.type] ) then
        local copy = table.Copy(source)
        copy.id = tostring(id)
        copy.owner = owner
        copy.layer = copy.layer or "base"
        copy.flags = copy.flags or {}
        copy.data = copy.data or {}
        result[copy.id] = copy
        return result
    end

    local data = {}
    for _, key in ipairs({ "altName", "description", "category", "threat", "color", "faction", "parent", "effects", "phoneSignal" }) do
        data[key] = source[key]
    end

    for i = 1, #(source.volumes or {}) do
        local volume = source.volumes[i]
        if ( !istable(volume) or !isvector(volume.mins) or !isvector(volume.maxs) ) then
            continue
        end

        local box = self:MakeBox(volume.mins, volume.maxs)
        if ( !box ) then
            continue
        end

        local recordID = tostring(id) .. ".box." .. i
        result[recordID] = {
            id = recordID,
            logicalID = tostring(id),
            name = source.name or tostring(id),
            type = "box",
            priority = source.priority or 0,
            enabled = source.enabled != false,
            flags = {},
            data = table.Copy(data),
            mins = box.mins,
            maxs = box.maxs,
            owner = owner,
            layer = source.layer or "base",
        }
    end

    return result
end

--- Stages legacy registration for the one-time layout importer.
---@param id string
---@param source table
---@return table|nil
function marauth.zone:Register(id, source)
    self.legacy = self.legacy or {}
    self.legacy[id] = table.Copy(source)

    return source
end

--- Looks up a stable record, linked legacy identity, or unique zone name.
---@param identifier string
---@return table|nil
function marauth.zone:Get(identifier)
    if ( identifier == nil ) then
        return nil
    end

    local exact = self.stored[tostring(identifier)] or self.byID[tostring(identifier)]
    if ( exact ) then
        return exact
    end

    for _, zone in pairs(self.stored) do
        if ( zone.name == identifier ) then
            return zone
        end
    end
end

--- Returns compatibility records grouped by logical zone identity.
---@return table
function marauth.zone:GetAll()
    return self.list
end

--- Returns logical zones carrying a legacy category.
---@param category string
---@return table
function marauth.zone:GetByCategory(category)
    return self.byCategory[category] or {}
end

--- Resolves linked metadata for a Parallax record.
---@param zone table|nil
---@return table|nil
function marauth.zone:GetLogical(zone)
    return zone and self.logical[zone.logicalID or zone.id] or nil
end

--- Resolves the player's dominant logical zone. The server knows everyone's; a client is only told its own, so on the client this answers for the local player alone.
---@param client Player
---@return table|nil
function marauth.zone:GetPlayerZone(client)
    if ( !IsValid(client) ) then
        return nil
    end

    local id = client:GetSyncVar("zone.current", "")
    if ( SERVER ) then
        local state = self.playerState[client:SteamID64()]
        id = state and state.currentZoneID or ""
    end

    return self.logical[id] or self:Get(id)
end

--- Returns the player's dominant logical identity.
---@param client Player
---@return string
function marauth.zone:GetPlayerZoneID(client)
    local zone = self:GetPlayerZone(client)
    return zone and zone.id or ""
end

--- Tests physical or visible membership independently of dominant-zone hysteresis.
---@param client Player
---@param id string
---@return boolean
function marauth.zone:PlayerInZone(client, id)
    if ( !IsValid(client) ) then
        return false
    end

    local blend = self:BlendFor(client)
    for _, zones in ipairs({ blend.physical, blend.visible }) do
        for i = 1, #zones do
            local zone = zones[i]
            local logical = self:GetLogical(zone)

            if ( zone.id == id or zone.logicalID == id ) then
                return true
            end

            local visited = {}
            while ( logical and logical.parent and !visited[logical.id] ) do
                visited[logical.id] = true

                if ( logical.parent == id ) then
                    return true
                end

                logical = self.logical[logical.parent]
            end
        end
    end

    return false
end

--- Invokes a callback for each logical zone.
---@param callback function
function marauth.zone:Each(callback)
    for i = 1, #self.list do
        callback(self.list[i])
    end
end
