-- ---------------------------------------------------------------------------
-- Repair-sweep tuning (shared by the `character.none` handler and the sweep below, so declared before either)
-- ---------------------------------------------------------------------------

-- Seconds between repair sweeps. `character.set` is fire-and-forget, so any client that misses one (the payload landed before the owner's entity existed here, the join backfill raced the entity snapshot, an errored handler swallowed it) would otherwise be left unable to describe that player until map change. Everything downstream of `PLAYER:GetCharacter` degrades visibly when that happens, `GM:PrePlayerDraw` hides the body outright, so the client re-asks rather than waiting for a broadcast that already happened.
local REPAIR_INTERVAL = 2

-- Hard ceiling on targets per sweep, mirroring the server's own limit so a full server never builds a request the receiver will truncate anyway.
local REPAIR_LIMIT = 64

-- How long a `character.none` answer suppresses re-asking about that player. Long enough that a client watching a lobby of menu-sitters is not re-requesting them every couple of seconds, short enough that a missed load broadcast still self-heals within it.
local ABSENT_RECHECK = 10

-- Applies one player's character payload. Shared by the single-target `character.set` and the batched `character.batch`, so the two paths can never drift.
local function applyCharacter(client, character)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end
    if ( !istable(character) ) then return end

    marauth.character:Deserialize(character)
    marauth.character:Register(character)

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    clientTable.marauth.characterAbsentUntil = nil

    local existing = clientTable.marauth.character
    if ( istable(existing) ) then
        character.inventory   = existing.inventory
        character.itemClasses = existing.itemClasses

        if ( !istable(character.equipment) and istable(existing.equipment) ) then
            character.equipment = existing.equipment
        end

        if ( !istable(character.apparel) and istable(existing.apparel) ) then
            character.apparel = existing.apparel
        end

        if ( !istable(character.tempData) and istable(existing.tempData) ) then
            character.tempData = existing.tempData
        end

        if ( !istable(character.data) and istable(existing.data) ) then
            character.data = existing.data
        end
    end

    clientTable.marauth.character = character

    hook.Run("OnCharacterSet", client, character)
end

-- Marks a player as genuinely having no active character. Shared by `character.none` and the batched `character.absent`.
local function markCharacterAbsent(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    clientTable.marauth.characterAbsentUntil = RealTime() + ABSENT_RECHECK
end

-- Copies an unloaded character's banked play time onto the matching entry of its owner's character list, which is a separate copy restored at join, so the selection screen shows the session just played.
local function syncListedPlayTime(client, character)
    local characters = client:GetTable().marauth.characters
    if ( !istable(characters) ) then return end

    local id = character:GetID()

    for i = 1, #characters do
        if ( istable(characters[i]) and ( tonumber(characters[i].id) or 0 ) == id ) then
            characters[i].playTime = character.playTime
            characters[i].playStart = nil
        end
    end
end

--- Handles a player's active character being set, deserialising and registering it while preserving client-managed state (live inventory, item-class map) the server snapshot would otherwise blank. Sent for every player, not just the local one, so the payload's owner may be someone this client has not finished creating an entity for yet: `sfs` carries a player as an entity index, and an index this client cannot resolve decodes to NULL. Dropping the message is safe because the repair sweep below re-asks for anything still unknown.
---@realm client
---@param client Player The player the character belongs to.
---@param character table Serialised character payload from the server.
net.Receive("marauth.character.set", function()
    local client = net.ReadPlayer()
    local character = net.ReadTable()

    applyCharacter(client, character)
end)

--- Handles a batch of players' characters in one message, used by the join backfill and the repair sweep. Each entry is applied exactly as a lone `character.set` would be.
---@realm client
net.Receive("marauth.character.batch", function()
    while ( net.ReadBool() ) do
        local client = net.ReadPlayer()
        local character = net.ReadTable()

        applyCharacter(client, character)
    end
end)

--- Marks a batch of players as having no active character, the `character.none` counterpart to `character.batch`. A lobby of players sitting in the main menu is the case that produces the most of these at once.
---@realm client
---@param targets table Array of Player entities with no active character.
net.Receive("marauth.character.absent", function()
    local targets = {}
    for i = 1, net.ReadUInt(16) do
        targets[i] = net.ReadPlayer()
    end

    if ( !istable(targets) ) then return end

    for i = 1, #targets do
        markCharacterAbsent(targets[i])
    end
end)

--- Records that a player genuinely has no active character, as opposed to one this client failed to receive, damping the repair sweep so it stops re-asking about everyone sitting in the main menu every couple of seconds. The marker EXPIRES rather than latching: if that player later loads a character and this client somehow misses the broadcast, the sweep must eventually notice, so "absent" only suppresses re-asking for `ABSENT_RECHECK` seconds.
---@realm client
---@param client Player The player with no active character.
net.Receive("marauth.character.none", function()
    local client = net.ReadPlayer()

    markCharacterAbsent(client)
end)

--- Drops a player's active character from every cache holding it, for the case `character.none` deliberately does not cover: the server has detached a character that WAS embodied, so the copy this client holds is stale rather than merely unconfirmed. The absent marker is stamped alongside it so the repair sweep does not immediately re-ask for the player it just dropped. The character itself stays registered in `marauth.character.stored` and in the owner's list, because that is what the selection screen lists it from.
---@realm client
---@param client Player The player whose character was unloaded.
net.Receive("marauth.character.unset", function()
    local client = net.ReadPlayer()
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    local character = clientTable.marauth.character
    if ( !istable(character) ) then return end

    clientTable.marauth.character = nil
    clientTable.marauth.characterAbsentUntil = RealTime() + ABSENT_RECHECK

    character:StopPlayTime()
    syncListedPlayTime(client, character)

    hook.Run("OnCharacterUnloaded", client, character)
end)

-- ---------------------------------------------------------------------------
-- Repair sweep
-- ---------------------------------------------------------------------------

-- Collects every player this client cannot currently describe: no character stored, and no un-expired server answer saying there is none to store. Skips the local player, whose own character arrives over `character.loaded`, never the third-party path.
local function collectUnknownPlayers()
    local targets = {}
    local now = RealTime()

    for _, other in player.Iterator() do
        if ( !IsValid(other) or other == marauth.client ) then continue end

        local stored = other:GetTable().marauth
        if ( istable(stored) ) then
            if ( istable(stored.character) ) then continue end

            local absentUntil = tonumber(stored.characterAbsentUntil)
            if ( absentUntil and absentUntil > now ) then continue end
        end

        targets[#targets + 1] = other
        if ( #targets >= REPAIR_LIMIT ) then break end
    end

    return targets
end

--- Asks the server to re-send the active character of every player this client cannot describe. Idles at the cost of one player loop when nothing is missing, which is the normal case.
---@realm client
function marauth.character:RequestUnknown()
    if ( !marauth.util:IsValidPlayer(marauth.client) or !IsValid(marauth.client) ) then return end

    local targets = collectUnknownPlayers()
    if ( targets[1] == nil ) then return end

    net.Start("marauth.character.request")
        net.WriteUInt(#targets, 16)
        for i = 1, #targets do
            net.WritePlayer(targets[i])
        end
    net.SendToServer()
end

timer.Create("marauth.character.repair", REPAIR_INTERVAL, 0, function()
    marauth.character:RequestUnknown()
end)

--- Handles a character finishing loading, deserialising and registering it before firing OnCharacterLoaded.
---@realm client
---@param character table Serialised character payload from the server.
net.Receive("marauth.character.loaded", function()
    local bCompressed = net.ReadBool()
    local character = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        character = util.Decompress(character)
    end

    character = sfs.decode(character)

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.character:Deserialize(character)
    marauth.character:Register(character)

    hook.Run("OnCharacterLoaded", client, character)
end)

-- Rebuilds the selection screen when the character list or slot limit changes underneath it. No-op when the menu isn't open.
local function refreshSelect()
    if ( !IsValid(marauth.ui.select) ) then return end

    marauth.ui.select:Rebuild()
end

--- Handles a newly created character, registering it and appending it to the local player's character list.
---@realm client
---@param character table Serialised character payload from the server.
---@param bLoaded boolean True when the server also embodied the new character, meaning `GM:OnCharacterLoaded` is about to fade the menu away.
net.Receive("marauth.character.created", function()
    local bCompressed = net.ReadBool()
    local character = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        character = util.Decompress(character)
    end

    character = sfs.decode(character)
    local bLoaded = net.ReadBool()

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.character:Deserialize(character)
    marauth.character:Register(character)

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.characters = clientTable.marauth.characters or {}
    clientTable.marauth.characters[#clientTable.marauth.characters + 1] = character

    if ( bLoaded != true and IsValid(marauth.ui.main) and marauth.ui.main.ShowSelect ) then
        marauth.ui.main:ShowSelect()
    else
        refreshSelect()
    end

    hook.Run("OnCharacterCreated", client, character)
end)

--- Handles a character being deleted server-side, dropping it from the registry and the local player's character list.
---@realm client
---@param id number ID of the deleted character.
net.Receive("marauth.character.deleted", function()
    local id = net.ReadUInt(32)

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    id = tonumber(id)
    if ( !id ) then return end

    local character = marauth.character:Unregister(id)

    local clientTable = client:GetTable()
    local characters = clientTable.marauth and clientTable.marauth.characters
    if ( istable(characters) ) then
        for i = #characters, 1, -1 do
            if ( ( tonumber(characters[i].id) or 0 ) == id ) then
                table.remove(characters, i)
            end
        end
    end

    refreshSelect()

    hook.Run("OnCharacterDeleted", client, id, character)
end)

--- Stores the server-resolved character slot limit. The server owns this number (a `GetCharacterLimit` listener may widen it per usergroup); the client only uses it to decide how many slots the selection screen draws.
---@realm client
---@param limit number Number of character slots this player is entitled to.
net.Receive("marauth.character.limit", function()
    local limit = net.ReadDouble()

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    limit = tonumber(limit)
    if ( !limit ) then return end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.characterLimit = limit

    refreshSelect()

    hook.Run("OnCharacterLimitChanged", client, limit)
end)

--- Surfaces a server-side refusal (slot limit reached, invalid payload, character not owned) as a notification so a rejected request never looks like the UI silently dropped it.
---@realm client
---@param reason string Human-readable refusal reason, or an `@key` phrase reference.
net.Receive("marauth.character.refused", function()
    local reason = net.ReadString()

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isstring(reason) ) then return end

    client:Notify(reason, MARAUTH_TYPE_ALERT)

    hook.Run("OnCharacterRequestRefused", reason)
end)

--- Handles the full set of a player's characters being restored, registering each and storing the list locally.
---@realm client
---@param characters table Array of serialised character payloads from the server.
net.Receive("marauth.character.restored", function()
    local bCompressed = net.ReadBool()
    local characters = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        characters = util.Decompress(characters)
    end

    characters = sfs.decode(characters)

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.character:Deserialize(characters)

    for i = 1, #characters do
        marauth.character:Register(characters[i])
        hook.Run("OnCharacterRestored", client, characters[i])
    end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.characters = characters

    refreshSelect()

    hook.Run("OnCharactersRestored", client, characters)
end)

--- Applies a synced transient (temp) character variable to the stored character's tempData table.
---@realm client
---@param charID number ID of the character to update.
---@param key string Temp-data key to set.
---@param value any New value for the key.
net.Receive("marauth.character.syncvar", function()
    local charID = net.ReadInt(32)
    local key = net.ReadString()
    local value = net.ReadType()

    local character = marauth.character.stored[charID]
    if ( !istable(character) ) then return end

    local tempData = character.tempData
    if ( tempData == nil ) then tempData = {} end

    tempData[key] = value
    character.tempData = tempData
end)

--- Applies a synced persistent character variable to the stored character's data table.
---@realm client
---@param charID number ID of the character to update.
---@param key string Persistent-data key to set.
---@param value any New value for the key.
net.Receive("marauth.character.syncvar.stored", function()
    local charID = net.ReadInt(32)
    local key = net.ReadString()
    local value = net.ReadType()

    local character = marauth.character.stored[charID]
    if ( !istable(character) ) then return end

    local data = character.data
    if ( data == nil ) then data = {} end

    data[key] = value
    character.data = data

    hook.Run("CharacterStoredSyncVarChanged", character, key, value)
end)

