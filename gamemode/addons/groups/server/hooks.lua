local ADDON = ADDON

-- The group tables are registered into `marauth.database.tables` at library load (before GM:Initialize
-- connects the DB), so the core SetupTables sweep creates them. We only need to hydrate once they're ready.
hook.Add("OnDatabaseTablesReady", "marauth.groups.loadAll", function()
    marauth.groups:LoadAll()
end)

--- Pushes a player's group state once their character is active: refreshes the replicated identity tag and sends full detail for every group the character belongs to.
---@realm server
---@param client Player The player whose character loaded.
---@param character table The active character.
function ADDON:OnCharacterLoaded(client, character)
    if ( !marauth.util:IsValidPlayer(client) or !istable(character) ) then return end

    marauth.groups:RefreshTag(client)

    local owned = marauth.groups:GetByCharID(character:GetID())
    if ( #owned == 0 ) then return end

    local payloads = {}
    for i = 1, #owned do
        payloads[i] = marauth.groups:Serialize(owned[i])
    end

    local packed = sfs.encode(payloads)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.groups.detailList")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end

--- Detaches a deleted character from every group it belonged to. Membership is keyed by character id and character ids are never reused, so a leftover row would be dead weight that still counts toward group size and storage. A group the deleted character led is disbanded outright rather than left headless.
---@realm server
---@param client Player|nil The owning player, if still connected.
---@param charID number Id of the deleted character.
function ADDON:OnCharacterDeleted(client, charID)
    charID = tonumber(charID)
    if ( !charID ) then return end

    marauth.groups:SyncInviteCleanup(marauth.groups:ClearInvitesForCharacter(charID))

    local owned = marauth.groups:GetByCharID(charID)
    for i = 1, #owned do
        local group = owned[i]

        if ( group:GetLeaderCharID() == charID ) then
            marauth.groups:Disband(group)
            continue
        end

        marauth.groups:RemoveMember(group, charID)
    end
end

--- Clears any pending invites addressed to a disconnecting player's character and refreshes the groups that were waiting on them.
---@realm server
---@param client Player The disconnecting player.
function ADDON:PlayerDisconnected(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    marauth.groups:SyncInviteCleanup(marauth.groups:ClearInvitesForCharacter(character:GetID()))
end
