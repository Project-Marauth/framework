--- Server-side hook wiring for the lootable service: record index hydration, grant teardown, disconnect cleanup, entity churn, and boot-time drop-table validation.
---@realm server

-- Rebuild the bindingKey -> recordID index whenever storage finishes hydrating (initial boot and late DB connects), then re-stamp live entities so nameplates reflect persisted searched/locked state.
hook.Add("OnStorageRecordsLoaded", "marauth.lootable.indexRecords", function()
    marauth.lootable.recordByKey = {}

    marauth.storage:ForEachRecord(function(record)
        local key = record:GetData().bindingKey
        if ( isstring(key) ) then
            marauth.lootable.recordByKey[key] = record:GetID()
        end
    end, function(record)
        return record:GetType() == MARAUTH_LOOTABLE_STORAGE_TYPE
    end)

    for _, instance in pairs(marauth.lootable.instances) do
        if ( IsValid(instance.entity) ) then
            local typeDef = marauth.lootable:GetType(instance.typeID)
            if ( istable(typeDef) ) then
                marauth.lootable:RefreshEntityState(instance.entity, typeDef)
            end
        end
    end
end)

-- The take phase ends when the storage session closes; drop the matching grant with it.
hook.Add("OnStorageClosed", "marauth.lootable.revokeOnClose", function(client, record)
    if ( !marauth.util:IsValidPlayer(client) or !istable(record) ) then return end
    if ( record:GetType() != MARAUTH_LOOTABLE_STORAGE_TYPE ) then return end

    marauth.lootable:RevokeAccess(client)
end)

-- Disconnect cleanup: revoke the grant and free any container the leaver was mid-dial on: the interaction service drops its entry without firing onCancel on disconnect, so `bBeingSearched` would otherwise stick forever.
hook.Add("PlayerDisconnected", "marauth.lootable.cleanup", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.lootable:RevokeAccess(client:SteamID64())

    for _, instance in pairs(marauth.lootable.instances) do
        local entity = instance.entity
        if ( IsValid(entity) and entity.searcher == client ) then
            entity.bBeingSearched = false
            entity.searcher = nil
        end
    end
end)

-- Entity churn: keep the instance slot (its record association survives) but drop the dead handle so PostCleanupMap respawns re-register cleanly.
hook.Add("EntityRemoved", "marauth.lootable.entityRemoved", function(entity)
    local key = entity.lootableKey
    if ( !isstring(key) ) then return end

    local instance = marauth.lootable.instances[key]
    if ( istable(instance) and instance.entity == entity ) then
        instance.entity = nil
    end
end)

-- One-shot boot validation: warn about drop entries referencing unregistered item classes so typos surface at startup instead of as silently empty rolls.
hook.Add("InitPostEntity", "marauth.lootable.validateDrops", function()
    for id, def in pairs(marauth.lootable:GetAllTypes()) do
        for i = 1, #def.drops do
            local entry = def.drops[i]
            if ( istable(entry) and isstring(entry.item) and !marauth.item:Get(entry.item) ) then
                marauth.util:PrintWarning("[Lootable] type '" .. id .. "' drop #" .. i .. " references unknown item '" .. entry.item .. "'")
            end
        end
    end
end)
