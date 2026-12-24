--- Group shared-storage integration. Rather than reimplement persistence, access enforcement, sessions, snapshots, and the container UI, the group's storage is a regular `marauth.storage` record of a dedicated type. Access is gated by a custom `CanAccess` that checks group membership + the storage permission, and capacity grows by resizing the backing inventory as the roster changes.
---@realm server

-- Register the group-storage type. The grid base size comes from the config; per-group capacity is
-- adjusted afterwards by ResizeStorage. Access is fully overridden: only members with the storage
-- permission may open it, resolved through the group the record's data points at.
marauth.storage:RegisterType("group_storage", {
    name   = "@groups.storage.name",
    title  = "@groups.storage.title",
    width  = MARAUTH_CONFIG_GROUP_STORAGE_WIDTH,
    height = MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_BASE,
    access = MARAUTH_STORAGE_ACCESS_SHARED_GROUP,
    CanAccess = function(client, record)
        local character = client:GetCharacter()
        if ( !istable(character) ) then return false end

        local data = record:GetData()
        local group = marauth.groups:Get(tonumber(data.groupID))
        if ( !istable(group) ) then return false end

        return group:HasPermission(character:GetID(), MARAUTH_GROUP_PERM_STORAGE)
    end,
})

--- Resolves the storage record backing a group: the cached id first, then a scan by `groupID` (covers the post-restart case where storage hydrated independently of the group registry). Caches the resolution back onto the group.
---@realm server
---@param group table Group record.
---@return table|nil record
function marauth.groups:GetStorageRecord(group)
    local recordID = tonumber(group.storageRecordID) or 0
    local record = recordID > 0 and marauth.storage:GetRecord(recordID) or nil
    if ( istable(record) ) then return record end

    local found

    marauth.storage:ForEachRecord(function(candidate)
        if ( found ) then return end

        if ( tonumber(candidate:GetData().groupID) == group:GetID() ) then
            found = candidate
        end
    end)

    if ( istable(found) ) then
        group.storageRecordID = found:GetID()
        group.invID = found:GetInvID()
    end

    return found
end

--- Ensures a group has shared storage, creating the record on first need. Invokes the callback with the record (or nil on failure).
---@realm server
---@param group table Group record.
---@param callback? function function(record)
function marauth.groups:EnsureStorage(group, callback)
    local record = self:GetStorageRecord(group)
    if ( istable(record) ) then
        if ( isfunction(callback) ) then callback(record) end
        return
    end

    marauth.storage:CreateRecord("group_storage", group:GetLeaderCharID(), { groupID = group:GetID() }, function(ok, created)
        if ( !ok or !istable(created) ) then
            marauth.util:PrintError("[Groups] EnsureStorage: failed to create storage for group " .. group:GetID())
            if ( isfunction(callback) ) then callback(nil) end
            return
        end

        group.invID = created:GetInvID()
        group.storageRecordID = created:GetID()
        self:ResizeStorage(group)

        if ( isfunction(callback) ) then callback(created) end
    end)
end

--- Recomputes the storage grid for the current member count and resizes the backing inventory when it differs. Persists the new dimensions.
---@realm server
---@param group table Group record.
function marauth.groups:ResizeStorage(group)
    local record = self:GetStorageRecord(group)
    if ( !istable(record) ) then return end

    local width, height = self:ComputeStorageDimensions(group:GetMemberCount())

    marauth.storage:LoadInventoryForRecord(record, function(success, inventory)
        if ( !success or !istable(inventory) ) then return end
        if ( inventory.width == width and inventory.height == height ) then return end

        inventory.width = width
        inventory.height = height
        marauth.inventory:Save(inventory)
    end)
end

--- Tears down a group's shared storage record + inventory (used on disband).
---@realm server
---@param group table Group record.
function marauth.groups:DestroyStorage(group)
    local record = self:GetStorageRecord(group)
    if ( !istable(record) ) then return end

    marauth.storage:DeleteRecord(record)
    group.storageRecordID = 0
    group.invID = 0
end

--- Opens a group's shared storage for a player. Assumes the caller already authorized the request; re-checks access through the type policy as a safety net, then hands off to the storage open path and asks the client to surface the container UI.
---@realm server
---@param client Player Requesting player.
---@param group table Group record.
function marauth.groups:OpenStorage(client, group)
    self:EnsureStorage(group, function(record)
        if ( !istable(record) ) then return end
        if ( !marauth.storage:CanAccess(client, record) ) then return end

        marauth.storage:Open(client, record)

        net.Start("marauth.storage.requestMenu")
        net.Send(client)
    end)
end
