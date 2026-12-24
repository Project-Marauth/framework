local ZONE = marauth.zone

--- Sends the explicit authored zone projection to gameplay clients.
---@param target? Player
function ZONE:BroadcastRegistry(target)
    local projection = {}
    local ids = table.GetKeys(self.stored)
    table.sort(ids)

    for i = 1, #ids do
        local record = table.Copy(self.stored[ids[i]])
        record._active = self:IsActive(record)
        projection[#projection + 1] = record
    end

    local settings = marauth.builder and marauth.builder.layout and marauth.builder.layout.zoneSettings or {}
    local digest = util.CRC(util.TableToJSON({ projection, settings }) or "")
    if ( !target and self.syncDigest == digest ) then
        return
    end

    self.syncDigest = digest
    local pageSize = 12
    local pageCount = math.max(1, math.ceil(#projection / pageSize))

    for pageIndex = 1, pageCount do
        local page = {}
        for i = (pageIndex - 1) * pageSize + 1, math.min(pageIndex * pageSize, #projection) do
            page[#page + 1] = projection[i]
        end

        local payload = {
            token = digest,
            page = pageIndex,
            total = pageCount,
            zones = page,
            settings = settings,
        }

        net.Start("marauth.zone.registry")
            net.WriteTable(payload)

        if ( target ) then
            net.Send(target)
        else
            net.Broadcast()
        end
    end
end

--- Adds a zone through the builder transaction and attributes its author. Fires `CanPlayerCreateZone(client, spec)` before anything is written, return false (and a reason) to refuse, and `OnZoneCreated(client, record)` after the layout commit succeeds.
---@param client Player
---@param spec table
---@return string|nil
---@return string|nil
function ZONE:Add(client, spec)
    if ( !self.editor:CanUse(client) ) then
        return nil, "@zones.error.builder"
    end

    local bValid, reason = self:ValidateSpec(spec)
    if ( !bValid ) then
        return nil, reason
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerCreateZone", client, spec)
    if ( bHookAllowed == false ) then
        return nil, isstring(hookReason) and hookReason or "@zones.error.cannotCreate"
    end

    local record = table.Copy(spec)
    record._editToken = nil
    record._active = nil
    record.id = "zone." .. marauth.builder:NewID()
    record.flags = record.flags or {}
    record.data = record.data or {}
    record.owner = client:SteamID64()
    record.revision = 1
    record.layer = marauth.builder:GetState(client).layer or "base"
    if ( !marauth.builder:IsLayerEnabled(record.layer) ) then
        return nil, "@zones.error.layerEnable"
    end

    local bCommitted, errorText = marauth.builder:Commit(client, "Create zone " .. record.name, function(layout)
        layout.zones[record.id] = record
        return true
    end)

    if ( bCommitted ) then
        hook.Run("OnZoneCreated", client, record)
    end

    return bCommitted and record.id or nil, errorText
end

--- Replaces an authored spec while preserving identity, ownership, group and linked effects. Fires `CanPlayerUpdateZone(client, zone, spec)` before anything is written, return false (and a reason) to refuse, and `OnZoneUpdated(client, record, previous)` after the layout commit succeeds.
---@param client Player
---@param identifier string
---@param spec table
---@return boolean
---@return string|nil
function ZONE:Update(client, identifier, spec)
    if ( !self.editor:CanUse(client) ) then
        return false, "@zones.error.builder"
    end

    local current = self.stored[tostring(identifier)]
    if ( !current ) then
        return false, "@zones.error.missing"
    end

    local bAllowed, reason = marauth.builder:CanEditRecord(client, current)
    if ( !bAllowed ) then
        return false, reason
    end

    local bValid, errorText = self:ValidateSpec(spec)
    if ( !bValid ) then
        return false, errorText
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerUpdateZone", client, current, spec)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@zones.error.cannotChange"
    end

    local record = table.Copy(spec)
    record._editToken = nil
    record._active = nil
    record.id = current.id
    record.flags = record.flags or {}
    record.data = record.data or {}
    record.logicalID = current.logicalID
    record.group = current.group
    record.owner = current.owner
    record.revision = (current.revision or 0) + 1
    record.layer = spec.layer or current.layer
    record.enabled = current.enabled

    if ( !marauth.builder:GetLayer(record.layer) ) then
        return false, "@zones.error.layerMissing"
    end

    local bCommitted, commitReason = marauth.builder:Commit(client, "Edit zone " .. current.name, function(layout)
        for id, linked in pairs(layout.zones) do
            if ( current.logicalID and linked.logicalID == current.logicalID ) then
                local bEditable, blockedReason = marauth.builder:CanEditRecord(client, linked)
                if ( !bEditable ) then
                    return false, blockedReason
                end
            end
        end

        layout.zones[current.id] = record

        for id, linked in pairs(layout.zones) do
            if ( current.logicalID and linked.logicalID == current.logicalID and id != current.id ) then
                linked.name = record.name
                linked.priority = record.priority
                linked.flags = table.Copy(record.flags)
                linked.data = table.Copy(record.data)
                linked.revision = (linked.revision or 0) + 1
            end
        end

        return true
    end)

    if ( bCommitted ) then
        hook.Run("OnZoneUpdated", client, record, current)
    end

    return bCommitted, commitReason
end

--- Deletes one editable geometry record without erasing its linked siblings. Fires `CanPlayerDeleteZone(client, zone)` before anything is written, return false (and a reason) to refuse, and `OnZoneDeleted(client, zone)` after the layout commit succeeds.
---@param client Player
---@param identifier string
---@return boolean
---@return string|nil
function ZONE:Remove(client, identifier)
    if ( !self.editor:CanUse(client) ) then
        return false, "@zones.error.builder"
    end

    local current = self.stored[tostring(identifier)]
    if ( !current ) then
        return false, "@zones.error.missing"
    end

    local bAllowed, reason = marauth.builder:CanEditRecord(client, current)
    if ( !bAllowed ) then
        return false, reason
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerDeleteZone", client, current)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@zones.error.cannotDelete"
    end

    local bCommitted, commitReason = marauth.builder:Commit(client, "Delete zone " .. current.name, function(layout)
        layout.zones[current.id] = nil
        return true
    end)

    if ( bCommitted ) then
        hook.Run("OnZoneDeleted", client, current)
    end

    return bCommitted, commitReason
end

--- Persists zone records only as part of the authoritative layout.
---@param client Player
---@return boolean
function ZONE:Save(client)
    if ( !self.editor:CanUse(client) ) then
        return false
    end

    return marauth.builder:Commit(client, "Save zone layout", function()
        return true
    end)
end

--- Changes live editor and tracking defaults through the layout transaction and history.
---@param client Player
---@param key string
---@param value number|boolean
---@return boolean
---@return string|nil
function ZONE:SetTrackingSetting(client, key, value)
    if ( !self.editor:CanUse(client) ) then
        return false, "@zones.error.builder"
    end

    local bValid, reason = self:ValidateSetting(key, value)
    if ( !bValid ) then
        return false, reason
    end

    return marauth.builder:Commit(client, "Change zone setting " .. key, function(layout)
        layout.zoneSettings = layout.zoneSettings or {}
        if ( !layout.zoneSettings.tracking ) then
            layout.zoneSettings.tracking = table.Copy(self.settings)
            layout.zoneSettings.tracking.id = "tracking"
            layout.zoneSettings.tracking.name = "Zone settings"
            layout.zoneSettings.tracking.owner = "shared"
            layout.zoneSettings.tracking.layer = "base"
        end

        layout.zoneSettings.tracking[key] = value

        return true
    end)
end

--- Rehydrates the authoritative layout without a separate zone file.
function ZONE:Load()
    self:LoadLayout()
end

local function SendResult(client, bSuccess, reason, action, id)
    if ( !bSuccess ) then
        client:Notify(reason or "@zones.error.failed", MARAUTH_TYPE_ALERT)
        return
    end

    local payload = { action = action, zoneId = id }

    net.Start("marauth.zones.editor.commit")
        net.WriteTable(payload)
    net.Send(client)

    client:Notify("@zones.editor.saved", MARAUTH_TYPE_TIP)
end

local function TeleportToZone(client, zone)
    if ( !client:HasPrivilege(MARAUTH_PRIV_NOCLIP) ) then
        return false, "@zones.error.teleportPrivilege"
    end

    local position = ZONE.editor:GetZoneAnchor(zone)
    if ( !isvector(position) or !util.IsInWorld(position) ) then
        return false, "@zones.error.anchorOutside"
    end

    local trace = util.TraceHull({
        start = position,
        endpos = position,
        mins = client:OBBMins(),
        maxs = client:OBBMaxs(),
        filter = client,
        mask = MASK_PLAYERSOLID,
    })

    if ( trace.StartSolid or trace.AllSolid ) then
        return false, "@zones.error.anchorUnsafe"
    end

    client:SetPos(position)
    ZONE:RefreshPlayer(client)

    return true
end

--- Validates all editor operations against build state, permissions, and ownership protection.
---@param client Player
---@param payload table
function ZONE:HandleEditorAction(client, payload)
    if ( !self.editor:CanUse(client) ) then
        if ( IsValid(client) ) then
            client:Notify("@zones.error.builder", MARAUTH_TYPE_ALERT)
        end

        return
    end

    if ( !istable(payload) or !isstring(payload.action) ) then
        return
    end

    local action = payload.action
    local id = isstring(payload.zoneId) and payload.zoneId or nil
    local current = id and self.stored[id] or nil

    if ( action == "save" ) then
        if ( id and (!current or !istable(payload.draft) or payload.draft.revision != (current.revision or 0) or payload.draft._editToken != current._editToken) ) then
            SendResult(client, false, "@zones.error.changed")
            return
        end

        local draft, reason = self.editor:SanitizeDraft(payload.draft)
        if ( !draft ) then
            SendResult(client, false, reason) return
        end

        if ( id ) then
            local bSuccess, errorText = self:Update(client, id, draft)
            SendResult(client, bSuccess, errorText, action, id)
        else
            local newID, errorText = self:Add(client, draft)
            SendResult(client, newID != nil, errorText, action, newID)
        end

        return
    end

    if ( !current ) then
        SendResult(client, false, "@zones.error.selectExisting") return
    end

    local bAllowed, reason = marauth.builder:CanEditRecord(client, current)
    if ( !bAllowed ) then
        SendResult(client, false, reason) return
    end

    if ( action == "delete" ) then
        local bSuccess, errorText = self:Remove(client, id)
        SendResult(client, bSuccess, errorText, action, id)
    elseif ( action == "duplicate" ) then
        local copy = table.Copy(current)
        copy.id = nil
        copy.logicalID = nil
        copy.name = (isstring(copy.name) and string.sub(copy.name, 1, 89) or "Zone") .. " (copy)"
        local newID, errorText = self:Add(client, copy)
        SendResult(client, newID != nil, errorText, action, newID)
    elseif ( action == "teleport" ) then
        local bSuccess, errorText = TeleportToZone(client, current)
        if ( !bSuccess ) then
            SendResult(client, false, errorText)
        end
    end
end

net.Receive("marauth.zones.editor.action", function(len, client)
    local payload = net.ReadTable()

    ZONE:HandleEditorAction(client, payload)
end)

net.Receive("marauth.zone.requestSync", function(len, client)
    ZONE:BroadcastRegistry(client)
end)

net.Receive("marauth.zones.editor.setting", function(len, client)
    local key = net.ReadString()
    local value = net.ReadType()

    local bSuccess, reason = ZONE:SetTrackingSetting(client, key, value)
    if ( IsValid(client) ) then
        client:Notify(bSuccess and "@zones.command.setting" or reason, bSuccess and MARAUTH_TYPE_TIP or MARAUTH_TYPE_ALERT)
    end
end)
