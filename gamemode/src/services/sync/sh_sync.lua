---@class marauth.sync
--- SyncVar replication layer: per-entity key/value state mirrored to clients via the multiplexed net surface, plus the persistent player-data store.
---@realm shared
---@field stored table Per-uid (SteamID64 for players, EntIndex for entities) map of replicated SyncVars.
---@field enums table Networking enums; `enums.TYPE` selects the recipient strategy for an update.
marauth.sync = marauth.sync or {}
marauth.sync.stored = marauth.sync.stored or {}
marauth.sync.restricted = marauth.sync.restricted or {}
marauth.sync.enums = marauth.sync.enums or {
    TYPE = {
        ALL = 1,
        PAS = 2,
        PVS = 3,
        RECIPIENTS = 4,
        RECIPIENTS_OMIT = 5,
    }
}

local ENTITY = FindMetaTable("Entity")
local PLAYER = FindMetaTable("Player")

local sync = marauth.sync

-- The key each entity's SyncVars are filed under, remembered per entity: a player's SteamID64, anything else's entity index. Reading a SyncVar is the commonest call in the framework, made for every player on every frame by the animation hooks and the HUD, and asking the engine for the id each time cost more than the lookup it was for. Weak keys, and cleared when an entity is removed so a stale handle can never borrow the vars of whatever took its index.
local uids = setmetatable({}, { __mode = "k" })

-- Shortest string taken for a real SteamID64. A player whose id the realm has not learned yet answers nil or "0", and that answer is not remembered.
local STEAMID64_MINIMUM = 9

--- Returns the key an entity's SyncVars are filed under, remembering it once it can no longer change.
---@param entity Entity
---@return string|number uid SteamID64 for a player, entity index otherwise.
local function resolveUID(entity)
    local uid = uids[entity]
    if ( uid != nil ) then return uid end

    if ( marauth.util:IsValidPlayer(entity) ) then
        uid = entity:SteamID64()

        if ( !isstring(uid) or #uid < STEAMID64_MINIMUM ) then
            return uid or entity:EntIndex()
        end
    else
        uid = entity:EntIndex()
    end

    uids[entity] = uid

    return uid
end

hook.Add("EntityRemoved", "marauth.sync.uid", function(entity)
    uids[entity] = nil
end)

--- Sets a replicated SyncVar on this entity. Updates the local store, then (server-side) networks the change to the recipients selected by `syncType`. A RECIPIENTS update with no valid recipient goes to nobody, never to everyone.
---@realm shared
---@param var string SyncVar key.
---@param value any Value to store and replicate.
---@param syncType? number One of `marauth.sync.enums.TYPE.*`; defaults to ALL.
---@param recipientArg? any Recipient(s) or position, interpreted per `syncType` (player/table for RECIPIENTS, Vector for PAS/PVS, omit-list for RECIPIENTS_OMIT).
function ENTITY:SetSyncVar(var, value, syncType, recipientArg)
    local uid = resolveUID(self)

    marauth.sync.stored[uid] = marauth.sync.stored[uid] or {}
    marauth.sync.stored[uid][var] = value

    if ( syncType == nil ) then syncType = marauth.sync.enums.TYPE.ALL end

    if ( SERVER ) then
        marauth.sync:FlushInvalidations()
        marauth.sync:SetRestriction(uid, var, syncType, recipientArg)

        if ( syncType == marauth.sync.enums.TYPE.ALL ) then
            net.Start("marauth.entity.syncvar")
                net.WriteType(uid)
                net.WriteString(var)
                net.WriteType(value)
            net.Broadcast()
        elseif ( syncType == marauth.sync.enums.TYPE.RECIPIENTS ) then
            local target = recipientArg
            if ( !marauth.util:IsValidPlayer(target) and !istable(target) ) then target = {} end

            net.Start("marauth.entity.syncvar")
                net.WriteType(uid)
                net.WriteString(var)
                net.WriteType(value)
            net.Send(target)
        elseif ( syncType == marauth.sync.enums.TYPE.PAS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.entity.syncvar")
                net.WriteType(uid)
                net.WriteString(var)
                net.WriteType(value)
            net.SendPAS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.PVS ) then
            if ( recipientArg == nil ) then recipientArg = self:GetPos() end

            net.Start("marauth.entity.syncvar")
                net.WriteType(uid)
                net.WriteString(var)
                net.WriteType(value)
            net.SendPVS(recipientArg)
        elseif ( syncType == marauth.sync.enums.TYPE.RECIPIENTS_OMIT ) then
            net.Start("marauth.entity.syncvar")
                net.WriteType(uid)
                net.WriteString(var)
                net.WriteType(value)
            net.SendOmit(recipientArg)
        end

        hook.Run("EntitySyncVarChanged", self, var, value, syncType)
    end
end

--- Sets a SyncVar that replicates only to this player (RECIPIENTS strategy targeting self).
---@realm shared
---@param var string SyncVar key.
---@param value any Value to store and replicate.
function PLAYER:SetLocalSyncVar(var, value)
    self:SetSyncVar(var, value, marauth.sync.enums.TYPE.RECIPIENTS, self)
end

if ( SERVER ) then
    --- Sets a SyncVar (local or broadcast) and persists the player's full data blob to the `players` table.
    ---@realm server
    ---@param key string SyncVar key.
    ---@param value any Value to store, replicate, and persist.
    ---@param isLocal? boolean Replicate only to this player when true.
    ---@param noUpdateDB? boolean Reserved flag; currently unused by the persistence path.
    function PLAYER:StoreSyncVar(key, value, isLocal, noUpdateDB)
        local selfTable = self:GetTable()

        if ( isLocal ) then self:SetLocalSyncVar(key, value)
        else self:SetSyncVar(key, value) end

        local ok, serialized = pcall(util.TableToJSON, selfTable.marauth.data or {})
        if ( !ok or !isstring(serialized) ) then
            serialized = "{}"
        end

        local query = marauth.mysql:Update(marauth.database:Table("players"))
            query:Update("data", serialized)
            query:Where("steamID64", self:SteamID64())
        query:Execute()
    end
end

--- Returns a SyncVar value previously set on this entity, or `fallback` when unset.
---@realm shared
---@param var string SyncVar key.
---@param fallback? any Value returned when the key is unset.
---@return any The stored value, or `fallback`.
function ENTITY:GetSyncVar(var, fallback)
    local vars = sync.stored[uids[self] or resolveUID(self)]
    if ( vars == nil ) then return fallback end

    local value = vars[var]
    if ( value != nil ) then return value end

    return fallback
end

-- ---------------------------------------------------------------------------
-- Named delegates for engine-event hooks. Net handlers live in `src/services/sync/sh_net.lua`; engine forwarders live in `src/hooks/sv_hooks.lua`.
-- ---------------------------------------------------------------------------

if ( SERVER ) then
    local INVALIDATE_BATCH_SIZE = 512

    -- Size in bytes past which a join-state message is closed and the next one opened. Stock net drops anything over 64 KB.
    local SYNC_PAGE_BYTES = 32000

    marauth.sync.pendingInvalidations = marauth.sync.pendingInvalidations or {}

    --- Queues a uid for the next coalesced invalidate broadcast. A map cleanup removes thousands of entities inside one tick, and one reliable message per removal overflows every client's reliable buffer, so removals are gathered and sent as a handful of list messages on the next tick instead.
    ---@realm server
    ---@param uid string|number SteamID64 or EntIndex to invalidate.
    function marauth.sync:QueueInvalidation(uid)
        local pending = self.pendingInvalidations
        pending[#pending + 1] = uid

        if ( #pending > 1 ) then return end

        timer.Simple(0, function()
            if ( !marauth or !marauth.sync ) then return end

            marauth.sync:FlushInvalidations()
        end)
    end

    --- Broadcasts every queued invalidation now, in chunks of `INVALIDATE_BATCH_SIZE`. `SetSyncVar` calls this before it sends, so an entity index freed and reused within the same tick (cleanup respawns) has its stale keys dropped on the client before the new value lands, never after.
    ---@realm server
    function marauth.sync:FlushInvalidations()
        local pending = self.pendingInvalidations
        if ( pending[1] == nil ) then return end

        self.pendingInvalidations = {}

        for i = 1, #pending, INVALIDATE_BATCH_SIZE do
            local uids = {unpack(pending, i, math.min(i + INVALIDATE_BATCH_SIZE - 1, #pending))}

            net.Start("marauth.entity.sync.invalidate")
                net.WriteTable(uids, true)
            net.Broadcast()
        end
    end

    --- Drops a player's SyncVar state on disconnect, and tells every client to do the same.
    ---
    --- The broadcast is what `OnEntityRemoved` has always done and this path was missing: clearing only the server copy left every connected client holding the leaver's last known values forever, keyed by their SteamID64. Nothing reads a departed player's vars directly, but the entry outlives the session and comes back the moment that SteamID reconnects, so a flag they were carrying when they left reads as still set before anything has had a chance to overwrite it.
    ---@realm server
    ---@param uid string SteamID64 of the leaver.
    function marauth.sync:OnPlayerDisconnect(uid)
        if ( uid == nil ) then return end

        self.stored[uid] = nil
        self.restricted[uid] = nil

        self:QueueInvalidation(uid)
    end

    --- Records who may see a SyncVar on a new connection. `sync_all` replays the whole map, so without this a private (RECIPIENTS) var reached every joiner. RECIPIENTS is private to its recipients and RECIPIENTS_OMIT is hidden from them; every other strategy stays visible to everyone, as it always was.
    ---@realm server
    ---@param uid string|number SteamID64 or EntIndex of the entity.
    ---@param var string SyncVar key.
    ---@param syncType number One of `marauth.sync.enums.TYPE.*`.
    ---@param recipientArg any The recipient(s) the update was sent with.
    function marauth.sync:SetRestriction(uid, var, syncType, recipientArg)
        local types = self.enums.TYPE
        if ( syncType != types.RECIPIENTS and syncType != types.RECIPIENTS_OMIT ) then
            if ( self.restricted[uid] ) then self.restricted[uid][var] = nil end

            return
        end

        local target = recipientArg
        if ( !marauth.util:IsValidPlayer(target) and !istable(target) ) then target = {} end

        local set = {}
        if ( marauth.util:IsValidPlayer(target) ) then
            if ( IsValid(target) ) then set[target:SteamID64()] = true end
        else
            for i = 1, #target do
                local recipient = target[i]
                if ( marauth.util:IsValidPlayer(recipient) and IsValid(recipient) ) then set[recipient:SteamID64()] = true end
            end
        end

        self.restricted[uid] = self.restricted[uid] or {}
        self.restricted[uid][var] = { set = set, bOmit = syncType == types.RECIPIENTS_OMIT }
    end

    --- Sends one player every SyncVar they are allowed to see, leaving out each restricted entry they are not a recipient of. Entities are written one after another with typed keys, and each variable name is written once per message and referred to by index afterwards. A message is closed once it passes `SYNC_PAGE_BYTES` and the rest continues in the next; they all leave in the same tick on the reliable channel, so an update sent afterwards can never be overwritten by an older value.
    ---@realm server
    ---@param client Player The joining player.
    function marauth.sync:SendAll(client)
        local steamID64 = client:SteamID64()
        local names = {}
        local nameCount = 0

        net.Start("marauth.entity.sync_all")
        net.WriteBool(true)

        for uid, vars in pairs(self.stored) do
            local rules = self.restricted[uid]
            local bOpen = false

            for var, value in pairs(vars) do
                local rule = rules and rules[var]
                if ( rule and ( rule.set[steamID64] == true ) == rule.bOmit ) then continue end

                if ( !bOpen ) then
                    bOpen = true

                    net.WriteBool(true)
                    net.WriteBool(isstring(uid))

                    if ( isstring(uid) ) then
                        net.WriteUInt64(uid)
                    else
                        net.WriteUInt(uid, 16)
                    end
                end

                local index = names[var]
                net.WriteBool(true)

                if ( index ) then
                    net.WriteUInt(index, 12)
                else
                    nameCount = nameCount + 1
                    names[var] = nameCount

                    net.WriteUInt(0, 12)
                    net.WriteString(var)
                end

                net.WriteType(value)
            end

            if ( !bOpen ) then continue end

            net.WriteBool(false)

            if ( net.BytesWritten() > SYNC_PAGE_BYTES ) then
                net.WriteBool(false)
                net.Send(client)

                names = {}
                nameCount = 0

                net.Start("marauth.entity.sync_all")
                net.WriteBool(false)
            end
        end

        net.WriteBool(false)
        net.Send(client)
    end

    --- Drops a removed entity's SyncVar state and queues an invalidate. Entities that never carried a SyncVar have nothing to clear on any client, so they send nothing.
    ---@realm server
    ---@param entity Entity Entity being removed.
    function marauth.sync:OnEntityRemoved(entity)
        local uid = marauth.util:IsValidPlayer(entity) and entity:SteamID64() or entity:EntIndex()
        if ( self.stored[uid] == nil ) then return end

        self.stored[uid] = nil
        self.restricted[uid] = nil
        self:QueueInvalidation(uid)
    end

    --- Pushes the full SyncVar map and the player's persisted data on PlayerReady.
    ---@realm server
    ---@param client Player Player that just became ready.
    function marauth.sync:OnPlayerReady(client)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        self:SendAll(client)

        local query = marauth.mysql:Select(marauth.database:Table("players"))
        query:Select("data")
        query:Where("steamID64", client:SteamID64())

        query:Callback(function(result, status)
            if ( status == false ) then
                marauth.util:PrintError("Failed to restore " .. tostring(client) .. "'s data: " .. tostring(result))
                return
            end

            local clientTable = client:GetTable()
            clientTable.marauth = clientTable.marauth or {}

            local row = istable(result) and result[1] or nil
            local data = marauth.util:DecodeJSON(row and row.data, {})
            clientTable.marauth.data = data

            local packed = sfs.encode(data)
            local bCompressed = #packed > 60000

            if ( bCompressed ) then
                packed = util.Compress(packed)
            end

            net.Start("marauth.player.data.restore")
                net.WriteBool(bCompressed)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
            net.Send(client)
        end)

        query:Execute()
    end
end
