local ADDON = ADDON

--- Remembers the body a character went down on.
---@realm server
---@param client Player Downed player.
---@param body Entity Their body.
function ADDON:OnPlayerNearDeath(client, body)
    marauth.deathDrops:TrackDowned(client, body)
end

--- Moves a dead character's death drops onto their corpse. Fires for an ordinary death and for a downed body promoted in place alike.
---@realm server
---@param client Player Player that died.
---@param body Entity Their corpse.
function ADDON:OnPlayerCorpseFinalized(client, body)
    marauth.deathDrops:HandleDeath(client, body)
end

--- Settles a tracked body's belongings when it leaves the world.
---@realm server
---@param entity Entity Removed entity.
function ADDON:EntityRemoved(entity)
    if ( !marauth.deathDrops.bodies[entity] ) then return end

    marauth.deathDrops:HandleBodyRemoved(entity)
end

--- Drops a downed leaver's belongings onto their body and drops their search grant. Runs before the framework's own disconnect flush, which then saves the character without them.
---@realm server
---@param client Player Disconnecting player.
function ADDON:PlayerDisconnected(client)
    marauth.deathDrops:HandleDisconnect(client)
    marauth.deathDrops:RevokeAccess(client:SteamID64())
end

--- The take phase ends with the storage session.
---@realm server
---@param client Player Player whose session closed.
---@param record table|nil Record they had open.
function ADDON:OnStorageClosed(client, record)
    if ( !istable(record) or record:GetType() != MARAUTH_DEATHDROPS_STORAGE_TYPE ) then return end

    marauth.deathDrops:RevokeAccess(client)
end

--- Clears out body containers a crash left behind once storage has hydrated.
---@realm server
function ADDON:OnStorageRecordsLoaded()
    marauth.deathDrops:PurgeOrphans()
end

--- Reconciles weapons a tick after a body is left. The ragdoll service hands back every weapon held when the player went down, including one that was searched off them since; `ApplyLoadout` strips any whose item is no longer equipped.
---@realm server
---@param client Player Player who got back up.
function ADDON:OnPlayerRagdollRestored(client)
    client:CreateTimer("deathDrops.loadout", 0, 1, function(player)
        local character = player:GetCharacter()
        if ( !istable(character) ) then return end

        character:ApplyLoadout()
    end)
end
