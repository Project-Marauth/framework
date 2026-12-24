---@class marauth.character
--- Server-side character lifecycle: load, save (insert/update), restore. The CHARACTER metatable methods live in `meta/sv_character.lua`. This file owns the `marauth.character.*` namespace persistence helpers.
marauth.character = marauth.character or {}

-- ---------------------------------------------------------------------------
-- Save: shared payload + query dispatcher
-- ---------------------------------------------------------------------------

-- Builds the JSON-encoded column payload that's identical across INSERT and UPDATE. The only INSERT-only column is `inventory`, which stays NULL on first insert (CHARACTER:CreateInventory wires it up afterwards) and is updated explicitly on subsequent saves.
local function buildCharacterPayload(character)
    return {
        data      = marauth.util:EncodeJSON(character.data),
        equipment = marauth.util:EncodeJSON(character.equipment),
        apparel   = marauth.util:EncodeJSON(character.apparel),
    }
end

local function runInsert(character, payload, now, registry, callback)
    local query = marauth.mysql:Insert(marauth.database:Table("characters"))
    query:Insert("steamID64",  character.steamID64)
    query:Insert("name",       character.name)
    query:Insert("model",      character.model)
    query:Insert("skin",       character.skin)
    query:Insert("createTime", now)
    query:Insert("lastUse",    now)
    query:Insert("playTime",   math.floor(character:GetPlayTime()))
    query:Insert("data",       payload.data)
    query:Insert("equipment",  payload.equipment)
    query:Insert("apparel",    payload.apparel)

    query:Callback(function(result, status, lastInsertID)
        if ( status == false ) then
            marauth.util:PrintError("Failed to save character: " .. tostring(result))
            if ( isfunction(callback) ) then callback(false, result) end
            return
        end

        character.id = tonumber(lastInsertID)
        character.createTime = now
        character.lastUse = now
        registry:Register(character)

        if ( isfunction(callback) ) then callback(true, character) end
    end)

    query:Execute()
end

local function runUpdate(character, payload, now, callback)
    character:BankPlayTime()

    local query = marauth.mysql:Update(marauth.database:Table("characters"))
    query:Update("name",      character.name)
    query:Update("model",     character.model)
    query:Update("skin",      character.skin)
    query:Update("lastUse",   now)
    query:Update("playTime",  math.floor(character:GetPlayTime()))
    query:Update("data",      payload.data)
    query:Update("inventory", character.invID)
    query:Update("equipment", payload.equipment)
    query:Update("apparel",   payload.apparel)
    query:Where("id", character.id)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("Failed to update character " .. tostring(character.id) .. ": " .. tostring(result))
            if ( isfunction(callback) ) then callback(false, result) end
            return
        end

        character.lastUse = now
        if ( isfunction(callback) ) then callback(true, character) end
    end)

    query:Execute()
end

-- ---------------------------------------------------------------------------
-- Restore: row-mapper
-- ---------------------------------------------------------------------------

-- Resolves the faction a restored row comes back as. Faction is not a column, so the default is the schema's; `MARAUTH_CONFIG_PERSIST_FACTION` (on unless a schema opts out) is what makes a faction outlive the session that set it, by reading back the id `CHARACTER:SetFaction` stamped into `character.data`. A pin that no longer resolves (the faction file was renamed or dropped) falls back to the default rather than landing the character on whatever now occupies that index.
local function resolveRestoredFaction(character)
    local default = tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0
    if ( MARAUTH_CONFIG_PERSIST_FACTION == false ) then return default end

    local index = character:GetPersistedFaction()
    if ( index == 0 ) then return default end

    return index
end

-- Builds an in-memory character from a marauth_characters row. The misc-equipment normalisation handles a JSON quirk: encoders treat sparse arrays as objects with string keys (`equipment.misc[2] = 17` round-trips as `{"2": 17}`). Re-key those back to numbers so `CHARACTER:GetEquipment(MISC, miscIndex)` continues to hit. `bSlotRowsPending` marks the slot tables as naming item rows nobody has read yet; `CHARACTER:LoadInventory` clears it once they are cached.
local function characterFromRow(row, meta)
    local character = setmetatable({}, meta)

    character.id         = tonumber(row.id)
    character.steamID64  = row.steamID64
    character.name       = row.name
    character.model      = row.model
    character.skin       = tonumber(row.skin) or 0
    character.class      = tonumber(MARAUTH_CONFIG_DEFAULT_CLASS) or 0
    character.createTime = tonumber(row.createTime)
    character.lastUse    = tonumber(row.lastUse)
    character.playTime   = tonumber(row.playTime) or 0
    character.invID      = tonumber(row.inventory) or tonumber(row.invID)

    character.data       = marauth.util:DecodeJSON(row.data,      {})
    character.equipment  = marauth.util:DecodeJSON(row.equipment, {})
    character.apparel    = marauth.util:DecodeJSON(row.apparel,   {})
    character.bSlotRowsPending = true

    character.faction    = resolveRestoredFaction(character)

    local misc = character.equipment[MARAUTH_EQUIPMENT_MISC]
    if ( istable(misc) ) then
        local normalised = {}
        for key, value in pairs(misc) do
            local n = tonumber(key)
            if ( n ) then normalised[n] = tonumber(value) or value end
        end

        character.equipment[MARAUTH_EQUIPMENT_MISC] = normalised
    end

    return character
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

--- Activates an already-loaded character on a client. The character must already exist in `marauth.character.stored` (via `Restore` or a prior `Save`). Networks the load and fires the `OnCharacterLoaded` hook.
---@realm server
---@param client Player The target player.
---@param id number The character's database ID.
---@return boolean bLoaded True if the character was found and loaded.
function marauth.character:Load(client, id)
    local character = self.stored[id]
    if ( !character ) then
        marauth.util:PrintError("Failed to load character with ID " .. tostring(id) .. ": Not found in memory")
        return false
    end

    if ( character.bDeleting ) then return false end

    character:BankPlayTime()
    character.playStart = CurTime()

    client:SetCharacter(setmetatable(character, {__index = marauth.character.meta}))

    character:SetFaction(character:GetFaction())
    character:SetClass(character:GetClass())

    marauth.spawn:PrepareLoadOptions(client, character)

    local packed = sfs.encode(character)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.character.loaded")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)

    hook.Run("OnCharacterLoaded", client, character)

    return true
end

--- Puts an embodied character down and returns its player to character selection. The inverse of `Load`, and the only supported way to detach a character short of a disconnect. The flush mirrors `GM:PlayerDisconnected` step for step and for the same reasons: magazines are captured while the weapons are still held, the automatic issue list is stripped (rows a `CanKeepIssuedItem` listener allows stay) so the persisted state matches a graceful flag-off, and the inventory is written before the character row so the FK points at a current snapshot. The player is then respawned into exactly the state a fresh joiner sits in behind the menu (no character, no loadout, engine spawn point), which is what lets a subsequent `Load` run the identical path it runs on first pick.
---@realm server
---@param client Player The player to return to character selection.
---@return boolean bUnloaded True when a character was detached; false when the player had none.
function marauth.character:Unload(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    hook.Run("PreCharacterUnloaded", client, character)

    character:CaptureWeaponClips()
    character:StopPlayTime()
    marauth.item.issued:RemoveAll(character, true)

    if ( istable(character.inventory) and isfunction(character.inventory.GetID) ) then
        marauth.inventory:Save(character.inventory)
    end

    self:Save(character)

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.character = nil

    character.activeModel = nil

    client:SetTeam(0)
    client:Spawn()

    net.Start("marauth.character.unset")
        net.WritePlayer(client)
    net.Broadcast()

    hook.Run("OnCharacterUnloaded", client, character)

    marauth.util:PrintDebug("[Character] " .. client:SteamName() .. " was returned to character selection from " .. tostring(character.name))

    return true
end

--- Persists a character to the database. Inserts a new row when the character has no ID, otherwise updates the existing row. On insert, the assigned ID is written back to `character.id` and the character is registered in memory.
---@realm server
---@param character table The character to persist.
---@param callback? function Invoked with `(success, characterOrError)`.
function marauth.character:Save(character, callback)
    if ( !istable(character) ) then
        if ( isfunction(callback) ) then callback(false, "Invalid character") end
        return
    end

    if ( character.bAtomicCurrency ) then
        character.currencySaveCallbacks = character.currencySaveCallbacks or {}
        character.currencySaveCallbacks[#character.currencySaveCallbacks + 1] = function() marauth.character:Save(character, callback) end
        return
    end

    if ( character.inventory and character.inventory.bAtomicExchange ) then
        local inventory = character.inventory
        inventory.exchangeSaveCallbacks = inventory.exchangeSaveCallbacks or {}
        inventory.exchangeSaveCallbacks[#inventory.exchangeSaveCallbacks + 1] = function() marauth.character:Save(character, callback) end
        return
    end

    if ( character.bBot ) then
        if ( isfunction(callback) ) then callback(true, character) end
        return
    end

    local payload = buildCharacterPayload(character)
    local now = os.time()

    if ( !isnumber(character.id) ) then
        runInsert(character, payload, now, self, callback)
    else
        runUpdate(character, payload, now, callback)
    end
end

--- Permanently destroys a character and everything hanging off it: its backpack rows, its equipped / worn rows, the linked inventory, any storage records it owns, and finally the character row itself. Fires `PreCharacterDeleted(character)` while everything is still readable, then `OnCharacterDeleted(client, charID, character)` once the row is gone, so subsystems keyed by character id (groups membership, schema bookkeeping) can clean up. `client` is nil when the owner is offline. Refuses to touch a character that is currently embodied, or one already being deleted; the caller must unload it first. Sets `character.bDeleting` before the first query so `Load` refuses it while the query is in flight.
---@realm server
---@param character table The character to destroy.
---@param callback? function Invoked with `(bSuccess, errorOrID)`.
function marauth.character:Delete(character, callback)
    if ( !istable(character) ) then
        if ( isfunction(callback) ) then callback(false, "Invalid character") end
        return
    end

    if ( character.bAtomicCurrency ) then
        if ( isfunction(callback) ) then callback(false, "A credit transfer is finishing") end
        return
    end

    if ( character.inventory and character.inventory.bAtomicExchange ) then
        if ( isfunction(callback) ) then callback(false, "An inventory transaction is finishing") end
        return
    end

    local id = tonumber(character.id)
    if ( !id or id <= 0 ) then
        if ( isfunction(callback) ) then callback(false, "Character has no id") end
        return
    end

    if ( IsValid(character:GetPlayer()) ) then
        if ( isfunction(callback) ) then callback(false, "Character is currently in use") end
        return
    end

    if ( character.bDeleting ) then
        if ( isfunction(callback) ) then callback(false, "Character is already being deleted") end
        return
    end

    character.bDeleting = true

    hook.Run("PreCharacterDeleted", character)

    local looseRowIDs = character:GetEquipmentRowIDs()
    for i = 1, #looseRowIDs do
        marauth.item.row:Delete(looseRowIDs[i])
    end

    local invID = tonumber(character.invID)
    if ( invID and invID > 0 ) then
        local itemsQuery = marauth.mysql:Delete(marauth.database:Table("items"))
        itemsQuery:Where("invID", invID)
        itemsQuery:Execute()

        local inventory = marauth.inventory:Get(invID)
        if ( istable(inventory) ) then
            for rowID in inventory:Items_Iter() do
                marauth.item.row:Forget(rowID)
            end

            marauth.inventory.stored[invID] = nil
        end

        local inventoryQuery = marauth.mysql:Delete(marauth.database:Table("inventories"))
        inventoryQuery:Where("id", invID)
        inventoryQuery:Execute()
    end

    local storageQuery = marauth.mysql:Delete(marauth.database:Table("storage"))
    storageQuery:Where("charID", id)
    storageQuery:Execute()

    local query = marauth.mysql:Delete(marauth.database:Table("characters"))
    query:Where("id", id)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("Failed to delete character " .. tostring(id) .. ": " .. tostring(result))
            character.bDeleting = nil
            if ( isfunction(callback) ) then callback(false, result) end
            return
        end

        self:Unregister(id)

        local client = player.GetBySteamID64(character.steamID64 or "")
        if ( !marauth.util:IsValidPlayer(client) ) then
            client = nil
        else
            local restored = client:GetCharacters()
            for i = #restored, 1, -1 do
                if ( ( tonumber(restored[i].id) or 0 ) == id ) then
                    table.remove(restored, i)
                end
            end

            net.Start("marauth.character.deleted")
                net.WriteUInt(id, 32)
            net.Send(client)
        end

        hook.Run("OnCharacterDeleted", client, id, character)

        if ( isfunction(callback) ) then callback(true, id) end
    end)

    query:Execute()
end

--- Sends a player their resolved character slot limit so the selection screen knows how many slots to draw.
---@realm server
---@param client Player The recipient.
function marauth.character:NetworkLimitTo(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local limitValue = client:GetCharacterLimit()

    net.Start("marauth.character.limit")
        net.WriteDouble(limitValue)
    net.Send(client)
end

--- Describes one player's active character to a single recipient, answering `character.none` when there is none. Every re-send funnels through here so the join backfill and the client's repair request stay in step: a recipient that is told "no character" stops asking, which is what keeps the repair sweep from polling forever over everyone still sitting in the main menu.
---@realm server
---@param recipient Player The client to send to.
---@param target Player The player being described.
---@return boolean bHasCharacter True when the target had an active character to send.
function marauth.character:NetworkCharacterTo(recipient, target)
    if ( !marauth.util:IsValidPlayer(recipient) or !IsValid(recipient) ) then return false end
    if ( !marauth.util:IsValidPlayer(target) or !IsValid(target) ) then return false end

    local character = target:GetCharacter()
    if ( !istable(character) ) then
        net.Start("marauth.character.none")
            net.WritePlayer(target)
        net.Send(recipient)

        return false
    end

    local networked = character:GetNetworked(recipient)

    net.Start("marauth.character.set")
        net.WritePlayer(target)
        net.WriteTable(networked)
    net.Send(recipient)

    return true
end

--- Sends a player's active character to every client through `character.set`, each copy filtered by `CHARACTER:IsDataVisibleTo`. The owner gets the full projection, every player named by a data restriction gets their own, and everyone else shares one public copy, so a broadcast stays two messages unless a schema scopes data to other players.
---@realm server
---@param client Player The player whose character is sent.
---@param character table The character to send.
function marauth.character:BroadcastNetworked(client, character)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end
    if ( !istable(character) ) then return end

    local networked = character:GetNetworked(client)

    net.Start("marauth.character.set")
        net.WritePlayer(client)
        net.WriteTable(networked)
    net.Send(client)

    local omit = { client }

    for steamID64 in pairs(character:GetDataRestrictedPlayers()) do
        local listed = player.GetBySteamID64(steamID64)
        if ( !IsValid(listed) or listed == client ) then continue end

        omit[#omit + 1] = listed

        local networked = character:GetNetworked(listed)

        net.Start("marauth.character.set")
            net.WritePlayer(client)
            net.WriteTable(networked)
        net.Send(listed)
    end

    local networked = character:GetNetworked()

    net.Start("marauth.character.set")
        net.WritePlayer(client)
        net.WriteTable(networked)
    net.SendOmit(omit)
end

-- Size in bytes past which a `character.batch` message is closed and the next one opened. Stock net drops anything over 64 KB.
local BATCH_BYTES = 32000

--- Sends the active characters of `targets` to one recipient, batched. Targets with no active character are reported together as well, so a lobby of players sitting in the main menu costs one message rather than one each. Same payload per character as `NetworkCharacterTo`: the `GetNetworked` projection, never the full character.
---@realm server
---@param recipient Player The client to send to.
---@param targets table Array of Player entities to describe.
---@return number sent How many characters were sent.
function marauth.character:NetworkCharactersTo(recipient, targets)
    if ( !marauth.util:IsValidPlayer(recipient) or !IsValid(recipient) ) then return 0 end
    if ( !istable(targets) ) then return 0 end

    local absent = {}
    local sent = 0
    local bOpen = false

    for i = 1, #targets do
        local target = targets[i]
        if ( !marauth.util:IsValidPlayer(target) or !IsValid(target) ) then continue end

        local character = target:GetCharacter()
        if ( !istable(character) ) then
            absent[#absent + 1] = target
            continue
        end

        local networked = character:GetNetworked(recipient)

        if ( !bOpen ) then
            bOpen = true
            net.Start("marauth.character.batch")
        end

        net.WriteBool(true)
        net.WritePlayer(target)
        net.WriteTable(networked)
        sent = sent + 1

        if ( net.BytesWritten() > BATCH_BYTES ) then
            bOpen = false
            net.WriteBool(false)
            net.Send(recipient)
        end
    end

    if ( bOpen ) then
        net.WriteBool(false)
        net.Send(recipient)
    end

    if ( absent[1] != nil ) then
        net.Start("marauth.character.absent")
            net.WriteUInt(#absent, 16)
            for i = 1, #absent do
                net.WritePlayer(absent[i])
            end
        net.Send(recipient)
    end

    return sent
end

--- Pushes every currently-active character down to a single recipient. `client:SetCharacter` broadcasts `character.set` to everyone who is already connected, but a player joining later never sees those prior broadcasts, so `otherPlayer:GetCharacter()` returns nil on their client. Call this once the recipient is `PlayerReady` to backfill the characters already active on the server.
---@realm server
---@param recipient Player The newly-ready client to send to.
function marauth.character:NetworkActiveTo(recipient)
    if ( !marauth.util:IsValidPlayer(recipient) ) then return end

    local targets = {}
    for _, other in player.Iterator() do
        if ( other == recipient ) then continue end

        targets[#targets + 1] = other
    end

    self:NetworkCharactersTo(recipient, targets)
end

--- Restores all characters for a given SteamID64 into memory. Each restored character is registered in `marauth.character.stored` and `marauth.character.indices`.
---@realm server
---@param steamID64 string The 64-bit SteamID to look up.
---@param callback? function Invoked with an array of restored characters.
function marauth.character:Restore(steamID64, callback)
    if ( !isstring(steamID64) or steamID64 == "" ) then
        if ( isfunction(callback) ) then callback({}) end
        return
    end

    local query = marauth.mysql:Select(marauth.database:Table("characters"))
    query:Where("steamID64", steamID64)

    query:Callback(function(result, status)
        local restored = {}

        if ( status == false or !istable(result) ) then
            if ( isfunction(callback) ) then callback(restored) end
            return
        end

        for i = 1, #result do
            local character = characterFromRow(result[i], self.meta)
            self:Register(character)
            restored[#restored + 1] = character
        end

        local client = player.GetBySteamID64(steamID64)
        if ( marauth.util:IsValidPlayer(client) ) then
            client:GetTable().marauth.characters = restored

            local packed = sfs.encode(restored)
            local bCompressed = #packed > 60000

            if ( bCompressed ) then
                packed = util.Compress(packed)
            end

            net.Start("marauth.character.restored")
                net.WriteBool(bCompressed)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
            net.Send(client)

            hook.Run("OnCharactersRestored", client, restored)
        end

        if ( isfunction(callback) ) then callback(restored) end
    end)

    query:Execute()
end

-- Seconds between play time flushes. A crash loses at most this much of the session.
local PLAY_TIME_FLUSH_INTERVAL = 300

--- Writes the play time of every embodied character to the database, as a single-column update per character. Covers a crash or a hard stop, where neither `Unload` nor `PlayerDisconnected` gets to save.
---@realm server
function marauth.character:FlushPlayTimes()
    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( !istable(character) or !isnumber(character.id) or character.bBot ) then continue end

        character:BankPlayTime()

        local query = marauth.mysql:Update(marauth.database:Table("characters"))
        query:Update("playTime", math.floor(character:GetPlayTime()))
        query:Where("id", character.id)
        query:Execute()
    end
end

timer.Create("marauth.character.playTime", PLAY_TIME_FLUSH_INTERVAL, 0, function()
    marauth.character:FlushPlayTimes()
end)
