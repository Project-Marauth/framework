local BUILDER = marauth.builder

--- Resolves a retired scripted class only when its registered replacement is available.
---@param class string
---@return string
function BUILDER:GetLegacyClass(class)
    local replacement = self.legacyClasses and self.legacyClasses[class]
    if ( !replacement or scripted_ents.GetStored(class) or !scripted_ents.GetStored(replacement) ) then
        return class
    end

    return replacement
end

--- Decodes legacy Vector and Angle representations without evaluating saved source text.
---@param value any
---@param bAngle? boolean
---@return Vector|Angle|nil
function BUILDER:DecodeLegacyTransform(value, bAngle)
    if ( bAngle and isangle(value) ) then return value end
    if ( !bAngle and isvector(value) ) then return value end

    local components = {}

    if ( istable(value) ) then
        components = bAngle and {
            value[1] or value.p or value.pitch,
            value[2] or value.y or value.yaw,
            value[3] or value.r or value.roll,
        } or {
            value[1] or value.x,
            value[2] or value.y,
            value[3] or value.z,
        }
    elseif ( isstring(value) ) then
        for component in string.gmatch(value, "[%+%-]?[%d%.]+[eE]?[%+%-]?%d*") do
            components[#components + 1] = tonumber(component)
        end
    end

    if ( #components != 3 ) then return nil end

    for i = 1, 3 do
        components[i] = tonumber(components[i])
        if ( !components[i] or components[i] != components[i] or math.abs(components[i]) == math.huge ) then return nil end
    end

    return bAngle and Angle(components[1], components[2], components[3]) or Vector(components[1], components[2], components[3])
end

--- Writes an immutable copy of an import source before converting its records.
---@param source string
---@param payload table
---@return boolean
function BUILDER:BackupLegacySource(source, payload)
    local path = self:GetMapDirectory() .. "build_migration_backups/" .. marauth.util:SanitizeKey(source) .. ".json"

    if ( file.Exists(path, "DATA") ) then
        return istable(marauth.util:ReadJSON(path, true))
    end

    local encoded = self:EncodeValue(payload)
    if ( !marauth.util:WriteJSON(path, encoded) ) then return false end

    return self:ValuesEqual(encoded, marauth.util:ReadJSON(path, true))
end

--- Derives a migration match from authored identity and transform, ignoring appearance overrides.
---@param record table
---@return string
function BUILDER:LegacyPlacementSignature(record)
    local pos = record.pos or vector_origin
    local ang = record.ang or angle_zero

    return table.concat({
        tostring(record.kind == "npc" and record.defKey or record.class),
        tostring(record.model or ""),
        string.format("%.4f,%.4f,%.4f", pos.x, pos.y, pos.z),
        string.format("%.4f,%.4f,%.4f", ang.p, ang.y, ang.r),
    }, "|")
end

--- Converts one legacy placement while preserving creator, NPC identity, and container bindings.
---@param raw table
---@param source string
---@param sourceID string|number
---@return table|nil
function BUILDER:ConvertLegacyPlacement(raw, source, sourceID)
    if ( !istable(raw) ) then return nil end

    local record = table.Copy(raw)
    record.pos = self:DecodeLegacyTransform(raw.pos or raw.position)
    record.ang = self:DecodeLegacyTransform(raw.ang or raw.angles, true) or angle_zero
    if ( !isvector(record.pos) ) then return nil end

    record.id = tostring(raw.id or "legacy." .. source .. "." .. sourceID)
    record.owner = tostring(raw.owner or raw.by or "shared")
    if ( !string.match(record.owner, "^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") ) then record.owner = "shared" end
    record.layer = "base"
    record.revision = tonumber(record.revision) or 1
    record.legacy = { source = source, id = tostring(sourceID) }
    record.appearance = istable(raw.appearance) and table.Copy(raw.appearance) or {}
    record.frozen = raw.frozen != false and record.appearance.frozen != false

    if ( record.kind == "prop" ) then record.class = record.class or "prop_dynamic" end
    if ( record.kind == "lootable" ) then record.class = "marauth_base_lootable" end

    if ( record.kind == "npc" ) then
        record.class = "marauth_npc"
        record.npcID = record.npcID or "builder." .. record.id
    end

    if ( !isstring(record.class) or record.class == "" ) then
        return nil
    end

    local originalClass = record.class
    record.class = self:GetLegacyClass(originalClass)
    if ( record.class != originalClass ) then
        record.legacy.class = originalClass

        if ( record.dupe and record.dupe.Class == originalClass ) then
            record.dupe.Class = record.class
        end
    end

    if ( record.class == "marauth_base_lootable" and ( record.storageKey == nil or record.storageKey == "" ) ) then
        if ( !marauth.lootable or !isfunction(marauth.lootable.DeriveKeyForPosition) ) then
            return nil
        end

        record.storageKey = marauth.lootable:DeriveKeyForPosition(record.pos)
        if ( !isstring(record.storageKey) or record.storageKey == "" ) then
            return nil
        end
    end

    record.name = raw.name or record.config and record.config.name or record.npcID or record.class
    if ( record.appearance.frozen == nil and record.kind != "spawn" ) then record.appearance.frozen = true end

    if ( istable(record.appearance.color) and !IsColor(record.appearance.color) ) then
        local color = record.appearance.color
        record.appearance.color = Color(color.r or color[1] or 255, color.g or color[2] or 255, color.b or color[3] or 255, color.a or color[4] or 255)
    end

    record.by = nil
    record.at = nil

    if ( self:GetWeaponDefinition(record) ) then
        record.kind = "weapon"
    end

    local adapter = self:GetAdapter(record)
    if ( adapter and adapter.Sanitize ) then
        adapter.Sanitize(record)
    end

    return record
end

--- Converts authored legacy volumes into linked Parallax zone records.
---@param id string
---@param raw table
---@return table
function BUILDER:ConvertLegacyZone(id, raw)
    if ( !istable(raw) or !istable(raw.volumes) ) then return {} end

    local data = table.Copy(raw)
    data.volumes = {}

    for _, volume in ipairs(raw.volumes or {}) do
        if ( !istable(volume) ) then return {} end

        local mins = self:DecodeLegacyTransform(volume.mins)
        local maxs = self:DecodeLegacyTransform(volume.maxs)
        if ( !mins or !maxs ) then return {} end

        data.volumes[#data.volumes + 1] = { kind = "box", mins = mins, maxs = maxs }
    end

    if ( istable(data.color) and !IsColor(data.color) ) then
        local color = data.color
        data.color = Color(color.r or color[1] or 255, color.g or color[2] or 255, color.b or color[3] or 255, color.a or color[4] or 255)
    end

    return marauth.zone:ImportLegacy(id, data)
end

--- Imports a source once, retaining its source identities after later edits and deletions.
---@param source string
---@param payload table
---@param bSeed? boolean
---@return boolean
---@return string|nil
function BUILDER:ImportLegacySource(source, payload, bSeed)
    if ( self.layout.imports[source] ) then return true end

    if ( !istable(payload) or payload.placements != nil and !istable(payload.placements) or payload.legacyZones != nil and !istable(payload.legacyZones) or payload.placementSources != nil and !istable(payload.placementSources) ) then
        return false, "Invalid legacy " .. source .. " records."
    end

    for id, placementSource in pairs(payload.placementSources or {}) do
        if ( !isstring(id) or id == "" or !isstring(placementSource) or placementSource == "" ) then
            return false, "Invalid legacy " .. source .. " placement source."
        end
    end

    if ( !self:BackupLegacySource(source, payload) ) then return false, "Could not back up legacy " .. source .. "." end

    local placements = {}
    local zones = {}
    local signatures = {}

    for id, record in pairs(self.layout.placements) do
        if ( record.kind != "spawn" ) then signatures[self:LegacyPlacementSignature(record)] = id end
    end

    for sourceID, raw in pairs(payload.placements or {}) do
        if ( !istable(raw) ) then return false, "Invalid placement " .. tostring(sourceID) .. " from " .. source .. "." end

        if ( raw.kind == "zone" ) then
            local id = tostring(raw.zoneID or "builder." .. tostring(raw.id or sourceID))
            zones[id] = raw
        else
            local record = self:ConvertLegacyPlacement(raw, source, sourceID)
            if ( !record ) then return false, "Cannot convert placement " .. tostring(sourceID) .. " from " .. source .. ". The backup is retained." end

            local signature = self:LegacyPlacementSignature(record)
            local existingID = signatures[signature]
            local placementSource = payload.placementSources and payload.placementSources[record.id]
            local bHasLiveSource = bSeed and placementSource and self.layout.imports[placementSource] != nil

            if ( !bSeed or !bHasLiveSource and !existingID and !self.layout.placements[record.id] and !placements[record.id] ) then
                placements[record.id] = record
                signatures[signature] = record.id
            end
        end
    end

    for id, raw in pairs(payload.legacyZones or {}) do
        if ( !istable(raw) ) then return false, "Invalid zone " .. tostring(id) .. " from " .. source .. "." end

        zones[tostring(raw.id or id)] = raw
    end

    local convertedZones = {}
    local existingLogicalZones = {}

    for id, spec in pairs(self.layout.zones) do
        existingLogicalZones[spec.logicalID or id] = true
    end

    for id, raw in pairs(zones) do
        if ( !bSeed or !self.layout.imports["zones.v1"] and !existingLogicalZones[id] ) then
            local converted = self:ConvertLegacyZone(id, raw)
            if ( !istable(converted) or !next(converted) ) then return false, "Cannot convert zone " .. id .. " from " .. source .. "." end

            for zoneID, spec in pairs(converted) do
                if ( !bSeed or !self.layout.zones[zoneID] ) then convertedZones[zoneID] = spec end
            end
        end
    end

    local identities = {}

    for id, record in pairs(placements) do
        self.layout.placements[id] = record
        identities[#identities + 1] = id
    end

    for id, spec in pairs(convertedZones) do
        self.layout.zones[id] = spec
        identities[#identities + 1] = id
    end

    table.sort(identities)
    self.layout.imports[source] = { imported = os.time(), identities = identities }

    return true
end

--- Imports old builder and zone JSON before bundled defaults, making live authored overrides authoritative.
---@return boolean
---@return string|nil
function BUILDER:ImportLegacy()
    self.layout.imports = self.layout.imports or {}

    local paths = {
        { source = "builder.v1", key = "builder" },
        { source = "zones.v1", key = "zones" },
        { source = "faction_npcs.v1", key = "faction_npcs" },
    }

    for _, entry in ipairs(paths) do
        local path = marauth.util:BuildDataPath(entry.key, { scope = "map" })

        if ( !self.layout.imports[entry.source] and file.Exists(path, "DATA") ) then
            local raw = marauth.util:ReadJSON(path, true)
            if ( !istable(raw) ) then return false, "Legacy file " .. path .. " could not be read. It was left untouched." end

            local payload = raw

            if ( entry.key == "zones" ) then
                payload = { legacyZones = raw }
            elseif ( entry.key == "faction_npcs" ) then
                payload = { placements = {} }

                for index, npc in pairs(raw) do
                    payload.placements[index] = {
                        id = "legacy.faction_npc." .. tostring(npc.id or index),
                        kind = "npc",
                        class = "marauth_npc",
                        defKey = tostring(npc.factionId) .. "_enlistment",
                        npcID = "faction." .. tostring(npc.id or index),
                        pos = npc.pos,
                        ang = npc.ang,
                        owner = npc.owner or npc.by,
                    }
                end
            end

            if ( !self:BackupLegacySource(entry.source .. ".original", raw) ) then return false, "Could not preserve original " .. path .. "." end

            local bSuccess, reason = self:ImportLegacySource(entry.source, payload)
            if ( !bSuccess ) then return false, reason end
        end
    end

    local source = "seed.v1"
    if ( self.layout.imports[source] ) then return true end

    local relative = engine.ActiveGamemode() .. "/gamemode/build_seeds/" .. game.GetMap() .. ".json"
    local raw = file.Read(relative, "LUA") or file.Read("gamemodes/" .. relative, "GAME")
    if ( !raw ) then
        self.layout.imports[source] = { imported = os.time(), identities = {} }
        return true
    end

    local payload = marauth.util:DecodeJSON(raw, nil, true, true)
    if ( !istable(payload) ) then return false, "Bundled map migration data could not be read." end

    return self:ImportLegacySource(source, payload, true)
end
