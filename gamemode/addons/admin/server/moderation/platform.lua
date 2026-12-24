--- Moderation's link to the platform. Records written here are offered to the platform once, retried until it takes them, and lifted there when they are lifted here; the platform in turn sends a snapshot of the restrictions it holds, which this server enforces beside its own, and names the records from this server that were lifted on the website.
---
--- The link itself is a backend: `{ name, IsAvailable(), Send(request) }`, where `Send` returns whether the request left. Relay registers one from `lua/relay/sv_moderation.lua` and answers through `ReceiveResult`; its snapshots arrive through `ReceiveSync`. No backend means every record stays on this server, which works exactly as before apart from the website never hearing of it.
---@realm server

local moderation = marauth.admin.moderation

moderation.pending = moderation.pending or {}
moderation.syncing = moderation.syncing or {}
moderation.liftedSeen = moderation.liftedSeen or {}
moderation.liftedSeenCount = moderation.liftedSeenCount or 0
moderation.bPlatformAvailable = moderation.bPlatformAvailable == true

--- Seconds a request may wait on the platform before it counts as unanswered.
local REQUEST_TIMEOUT = 12

--- Records offered to the platform per pass over the outbox, oldest first.
local OUTBOX_BATCH = 25

--- Lifted records remembered as already handled before the memory is cleared and rebuilt from the next snapshot.
local LIFTED_MEMORY = 10000

--- Entries accepted from one snapshot. Anything larger is refused whole rather than half applied.
local SNAPSHOT_MAX = 5000

--- Where the last snapshot is kept, so a restart enforces the platform's restrictions before the link is back.
local MANAGED_FILE = "moderation_platform"

--- The actor named on changes the platform made.
local PLATFORM_ACTOR = { steamID64 = "PLATFORM", name = "The website" }

--- Kinds the platform's snapshot may carry. Bans travel separately, through Relay's own connect gate.
local SNAPSHOT_KINDS = {
    [MARAUTH_MODERATION_KIND_MUTE] = true,
    [MARAUTH_MODERATION_KIND_GAG]  = true,
    [MARAUTH_MODERATION_KIND_OOC]  = true,
}

--- Answers that mean the platform will never take a record, so retrying it is pointless.
local PERMANENT_ERRORS = {
    invalid_request = true,
    rejected = true,
}

local MESSAGE_OFFLINE = "@admin.server.platform.offline"
local MESSAGE_TIMEOUT = "@admin.server.platform.timeout"
local MESSAGE_UNAVAILABLE = "@admin.server.platform.unavailable"

--- Sets the link to the platform. Passing nil removes it.
---@realm server
---@param backend table|nil `{ name, IsAvailable(), Send(request) }`.
---@return boolean bSet
function moderation:SetBackend(backend)
    if ( backend != nil and ( !istable(backend) or !isfunction(backend.IsAvailable) or !isfunction(backend.Send) ) ) then
        marauth.util:PrintError("marauth.admin.moderation:SetBackend - a backend needs IsAvailable and Send")
        return false
    end

    self.backend = backend
    self:CheckPlatform()

    return true
end

--- Whether records are meant to reach the platform at all.
---@realm server
---@return boolean bSync
function moderation:ShouldSync()
    return MARAUTH_CONFIG_MODERATION_SYNC != false
end

--- Whether the platform can be reached right now.
---@realm server
---@return boolean bAvailable
function moderation:IsPlatformAvailable()
    local backend = self.backend
    if ( !istable(backend) ) then return false end

    local bCalled, bAvailable = pcall(backend.IsAvailable)

    return bCalled and bAvailable == true
end

--- Notices the link coming or going. When it comes back, everything waiting is offered again and staff with Records open re-read what they were looking at.
---@realm server
function moderation:CheckPlatform()
    local bAvailable = self:IsPlatformAvailable()
    if ( bAvailable == self.bPlatformAvailable ) then return end

    self.bPlatformAvailable = bAvailable
    marauth.util:Print("[moderation] " .. ( bAvailable and "Connected to" or "Lost" ) .. " the platform.")

    local viewers = self:GetViewers()
    if ( #viewers > 0 ) then
        net.Start("marauth.records.platform.state")
            net.WriteBool(bAvailable)
        net.Send(viewers)
    end

    if ( bAvailable ) then
        self.bOutboxDirty = true
        self:FlushOutbox()
    end
end

--- A fresh id for one request, unique across this server's lifetime.
---@realm server
---@return string requestID
function moderation:NewRequestID()
    self.requestCounter = ( self.requestCounter or 0 ) + 1

    return string.sub(util.SHA256(SysTime() .. ":" .. self.requestCounter .. ":" .. math.random(1, 2147483647)), 1, 24)
end

--- Who a request is made on behalf of, as the platform reads it. `bStaff` says they may open Records here; the platform still checks their website role before showing anything of its own.
---@realm server
---@param actor? Player|table|string
---@return table claim
function moderation:BuildActor(actor)
    if ( IsValid(actor) and actor:IsPlayer() ) then
        return {
            steamId = actor:SteamID64(),
            name = string.sub(actor:SteamName(), 1, 64),
            bStaff = marauth.admin:CanAccessSection(actor, "records"),
        }
    end

    local steamID64, name = self:ResolveStaff(actor)

    return {
        steamId = marauth.util:IsSteamID64(steamID64) and steamID64 or "",
        name = string.sub(name, 1, 64),
        bStaff = true,
    }
end

--- Runs one request's callback, reporting a failure inside it instead of losing the error.
---@realm server
---@param pending table
---@param bOk boolean
---@param data table
---@param code? string
---@param message? string
function moderation:FinishRequest(pending, bOk, data, code, message)
    local bCalled, err = pcall(pending.callback, bOk, data, code, message)
    if ( bCalled ) then return end

    marauth.util:PrintError("[moderation] The answer to a '" .. tostring(pending.op) .. "' request could not be handled: " .. tostring(err))
end

--- Asks the platform something.
---@realm server
---@param op string One of `issue`, `revoke`, `profile`.
---@param payload table
---@param actor? Player|table|string Who it is asked on behalf of.
---@param callback fun(bOk: boolean, data: table, code: string|nil, message: string|nil)
function moderation:Request(op, payload, actor, callback)
    if ( !self:IsPlatformAvailable() ) then
        return callback(false, {}, "offline", MESSAGE_OFFLINE)
    end

    local requestID = self:NewRequestID()
    local pending = { op = op, callback = callback }
    self.pending[requestID] = pending

    local bCalled, bSent = pcall(self.backend.Send, {
        requestId = requestID,
        op = op,
        actor = self:BuildActor(actor),
        payload = payload,
    })

    if ( !bCalled or bSent != true ) then
        self.pending[requestID] = nil
        return callback(false, {}, "offline", MESSAGE_OFFLINE)
    end

    timer.Simple(REQUEST_TIMEOUT, function()
        if ( moderation.pending[requestID] != pending ) then return end

        moderation.pending[requestID] = nil
        moderation:FinishRequest(pending, false, {}, "timeout", MESSAGE_TIMEOUT)
    end)
end

--- Takes the platform's answer to one request. Called by the backend.
---@realm server
---@param requestID string
---@param result table `{ ok, data?, error?, message? }`.
function moderation:ReceiveResult(requestID, result)
    local pending = self.pending[requestID]
    if ( !pending ) then return end

    self.pending[requestID] = nil

    if ( istable(result) and result.ok == true ) then
        return self:FinishRequest(pending, true, istable(result.data) and result.data or {})
    end

    local code = istable(result) and isstring(result.error) and result.error or "unavailable"
    local message = istable(result) and isstring(result.message) and result.message or MESSAGE_UNAVAILABLE

    self:FinishRequest(pending, false, {}, code, message)
end

-- ---------------------------------------------------------------------------
-- Outbox
-- ---------------------------------------------------------------------------

--- Offers one record to the platform: the record itself while it waits to be taken, then its lifting once it has been. Does nothing for a record that stays local, one already confirmed, or one already on its way.
---@realm server
---@param entry table
function moderation:PushEntry(entry)
    if ( !self:ShouldSync() or self.syncing[entry.uid] ) then return end
    if ( entry.syncState != MARAUTH_MODERATION_SYNC_PENDING and entry.syncState != MARAUTH_MODERATION_SYNC_LIFTING ) then return end

    if ( !self:IsPlatformAvailable() ) then
        self.bOutboxDirty = true
        return
    end

    local bIssue = entry.syncState == MARAUTH_MODERATION_SYNC_PENDING or entry.platformID == ""
    local op = bIssue and "issue" or "revoke"
    local payload = bIssue and self:BuildIssuePayload(entry) or self:BuildRevokePayload(entry)

    self.syncing[entry.uid] = true

    self:Request(op, payload, { steamID64 = bIssue and entry.issuedBy or entry.removedBy, name = bIssue and entry.data.issuedByName or entry.data.removedByName }, function(bOk, data, code, message)
        moderation.syncing[entry.uid] = nil
        moderation:OnPushAnswered(entry, op, bOk, data, code, message)
    end)
end

--- What the platform is told about a new record.
---@realm server
---@param entry table
---@return table payload
function moderation:BuildIssuePayload(entry)
    return {
        ref = entry.uid,
        type = entry.kind,
        targetSteamId = entry.steamID64,
        targetName = entry.name,
        reason = entry.reason,
        durationSec = tonumber(entry.data.duration) or 0,
        issuedAt = entry.issuedAt,
        issuedBySteamId = entry.issuedBy,
        issuedByName = entry.data.issuedByName or "",
    }
end

--- What the platform is told when a record is lifted or struck here.
---@realm server
---@param entry table
---@return table payload
function moderation:BuildRevokePayload(entry)
    return {
        sanctionId = entry.platformID,
        ref = entry.uid,
        action = self:IsRestriction(entry.kind) and "revoked" or "voided",
        reason = entry.data.removedReason or "",
        removedBySteamId = entry.removedBy,
        removedByName = entry.data.removedByName or "",
    }
end

--- Records the platform's answer to an offered record. A record the platform will never take stays on this server and says so in the console; anything else that failed is retried on the next sweep.
---@realm server
---@param entry table
---@param op string
---@param bOk boolean
---@param data table
---@param code? string
---@param message? string
function moderation:OnPushAnswered(entry, op, bOk, data, code, message)
    if ( !bOk ) then
        if ( PERMANENT_ERRORS[code] or ( op == "revoke" and code == "not_found" ) ) then
            marauth.util:PrintWarning("[moderation] the platform refused the " .. entry.kind .. " " .. entry.uid .. " (" .. tostring(code) .. "): " .. tostring(message) .. ". It stays on this server.")
            entry.syncState = MARAUTH_MODERATION_SYNC_LOCAL
            self:SaveSync(entry)
            return
        end

        self.bOutboxDirty = true
        return
    end

    if ( op == "issue" ) then
        entry.platformID = isstring(data.sanctionId) and string.sub(data.sanctionId, 1, 40) or ""
        entry.syncState = ( tonumber(entry.removedAt) or 0 ) > 0 and MARAUTH_MODERATION_SYNC_LIFTING or MARAUTH_MODERATION_SYNC_SYNCED
        self:SaveSync(entry)

        if ( entry.syncState == MARAUTH_MODERATION_SYNC_LIFTING ) then
            self:PushEntry(entry)
        end

        return
    end

    entry.syncState = MARAUTH_MODERATION_SYNC_SYNCED
    self:SaveSync(entry)
end

--- The cached copy of a record, when it is a restriction in force, so a record read back from SQL and the one the chat hooks hold never drift apart.
---@realm server
---@param entry table
---@return table entry
function moderation:Canonical(entry)
    local cached = self.active[entry.steamID64]

    return cached and cached[entry.uid] or entry
end

--- Offers everything still waiting to the platform, oldest first.
---@realm server
function moderation:FlushOutbox()
    if ( !self:ShouldSync() or !self.bReady or self.bFlushing ) then return end
    if ( !self:IsPlatformAvailable() ) then return end

    self.bFlushing = true
    self.bOutboxDirty = false

    self:Select(function(query)
        query:WhereIn("syncState", { MARAUTH_MODERATION_SYNC_PENDING, MARAUTH_MODERATION_SYNC_LIFTING })
    end, OUTBOX_BATCH, function(entries)
        moderation.bFlushing = false

        for i = 1, #entries do
            moderation:PushEntry(moderation:Canonical(entries[i]))
        end

        if ( #entries >= OUTBOX_BATCH ) then
            moderation.bOutboxDirty = true
        end
    end, true)
end

--- Revokes restrictions the platform issued, on behalf of a staff member. The platform checks their website role first.
---@realm server
---@param entries table Managed records.
---@param staff? Player|table|string
---@param reason? string
---@param callback fun(bOk: boolean, message: string|nil)
function moderation:RevokeManaged(entries, staff, reason, callback)
    if ( !self:IsPlatformAvailable() ) then
        return callback(false, "@admin.server.platform.revoke.offline")
    end

    local remaining = #entries
    local failure = nil
    local staffID64, staffName = self:ResolveStaff(staff)

    for i = 1, #entries do
        local entry = entries[i]

        self:Request("revoke", {
            sanctionId = entry.platformID,
            action = "revoked",
            reason = self:CleanText(reason),
            removedBySteamId = staffID64,
            removedByName = staffName,
        }, staff, function(bOk, data, code, message)
            if ( bOk ) then
                local held = moderation.managed[entry.steamID64]
                if ( held ) then
                    held[entry.platformID] = nil
                end
            else
                failure = message or MESSAGE_UNAVAILABLE
            end

            remaining = remaining - 1
            if ( remaining > 0 ) then return end

            moderation:SaveManaged()
            callback(failure == nil, failure)
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Snapshots from the platform
-- ---------------------------------------------------------------------------

--- Reads one entry of a snapshot into a record, or nil when it does not hold up.
---@realm server
---@param raw any
---@return table|nil entry
function moderation:ReadManaged(raw)
    if ( !istable(raw) ) then return nil end
    if ( !marauth.util:IsSteamID64(raw.steamId) or !SNAPSHOT_KINDS[raw.type] ) then return nil end
    if ( !isstring(raw.sanctionId) or raw.sanctionId == "" or #raw.sanctionId > 40 ) then return nil end

    local expires = math.floor(tonumber(raw.expiresAt) or -1)
    if ( expires < 0 ) then return nil end

    return {
        uid = "platform:" .. raw.sanctionId,
        platformID = raw.sanctionId,
        kind = raw.type,
        steamID64 = raw.steamId,
        name = self:CleanText(raw.targetName, MARAUTH_MODERATION_NAME_MAX),
        reason = self:CleanText(raw.reason),
        issuedAt = math.floor(tonumber(raw.issuedAt) or 0),
        expires = expires,
        removedAt = 0,
        bManaged = true,
        data = {
            issuedByName = self:CleanText(raw.issuedByName, MARAUTH_MODERATION_NAME_MAX),
            source = isstring(raw.source) and string.sub(raw.source, 1, 16) or "panel",
        },
    }
end

--- Applies a snapshot from the platform: the restrictions it holds replace the last set whole, players who just gained or lost one are told, and records from this server that were lifted on the website are lifted here too. Called by the backend.
---@realm server
---@param payload table `{ entries = { ... }, lifted = { uid, ... } }`.
---@return boolean bApplied
function moderation:ReceiveSync(payload)
    if ( !istable(payload) ) then return false end

    local raw = istable(payload.entries) and payload.entries or {}
    if ( #raw > SNAPSHOT_MAX ) then
        marauth.util:PrintWarning("[moderation] refused a platform snapshot of " .. #raw .. " entries.")
        return false
    end

    local managed = {}
    for i = 1, #raw do
        local entry = self:ReadManaged(raw[i])
        if ( !entry or !self:IsActive(entry) ) then continue end

        managed[entry.steamID64] = managed[entry.steamID64] or {}
        managed[entry.steamID64][entry.platformID] = entry
        self:RememberName(entry.steamID64, entry.name)
    end

    local previous = self.managed
    self.managed = managed
    self:SaveManaged()
    self:AnnounceManagedChanges(previous, managed)

    if ( istable(payload.lifted) ) then
        self:ApplyPlatformLifts(payload.lifted)
    end

    return true
end

--- Tells players about restrictions the platform just gave or took from them, and refreshes them for staff. Nothing is said for a restriction that was already known, so a restart or a reconnect never repeats itself.
---@realm server
---@param previous table
---@param current table
function moderation:AnnounceManagedChanges(previous, current)
    local touched = {}

    for steamID64, entries in pairs(current) do
        for id, entry in pairs(entries) do
            if ( previous[steamID64] and previous[steamID64][id] ) then continue end

            touched[steamID64] = true

            local target = player.GetBySteamID64(steamID64)
            if ( IsValid(target) ) then
                entry.data.duration = entry.expires > 0 and ( entry.expires - os.time() ) or 0
                self:Deliver(entry, target)
            end
        end
    end

    for steamID64, entries in pairs(previous) do
        for id, entry in pairs(entries) do
            if ( current[steamID64] and current[steamID64][id] ) then continue end

            touched[steamID64] = true

            local target = player.GetBySteamID64(steamID64)
            if ( IsValid(target) and self:IsActive(entry) and !self:HasRestriction(steamID64, entry.kind) ) then
                target:Notify(marauth.language:Pack("admin.server.platform.lifted", self:GetKind(entry.kind).name), MARAUTH_TYPE_SUCCESS, 8)
            end
        end
    end

    for steamID64 in pairs(touched) do
        self:Refresh(steamID64)
    end
end

--- Lifts records from this server that the platform says were lifted or voided on the website. Each id is handled once; a ban is lifted in the ban service as well, after its record, so the ban service's own report finds nothing left to lift.
---@realm server
---@param refs table Record uids.
function moderation:ApplyPlatformLifts(refs)
    if ( self.liftedSeenCount > LIFTED_MEMORY ) then
        self.liftedSeen = {}
        self.liftedSeenCount = 0
    end

    local unseen = {}
    for i = 1, math.min(#refs, SNAPSHOT_MAX) do
        local uid = refs[i]
        if ( !isstring(uid) or #uid > 32 or self.liftedSeen[uid] ) then continue end

        self.liftedSeen[uid] = true
        self.liftedSeenCount = self.liftedSeenCount + 1
        unseen[#unseen + 1] = uid
    end

    if ( #unseen == 0 ) then return end

    self:Select(function(query)
        query:WhereIn("uid", unseen)
        query:Where("removedAt", 0)
    end, #unseen, function(entries)
        for i = 1, #entries do
            local entry = moderation:Canonical(entries[i])
            if ( !moderation:Lift(entry, PLATFORM_ACTOR, "Lifted on the website", { bFromPlatform = true, bQuiet = true }) ) then continue end

            moderation:NotifyStaff(moderation:Describe(entry.kind, "@admin.server.platform.actor", entry.name != "" and entry.name or entry.steamID64, 0, nil, true))

            if ( entry.kind == MARAUTH_MODERATION_KIND_BAN ) then
                marauth.ban:Unban(MARAUTH_BAN_KIND_STEAMID, entry.steamID64, PLATFORM_ACTOR.steamID64)
            end
        end
    end)
end

--- Writes the platform's restrictions to disk.
---@realm server
function moderation:SaveManaged()
    local list = {}

    for _, entries in pairs(self.managed) do
        for _, entry in pairs(entries) do
            list[#list + 1] = entry
        end
    end

    marauth.util:WriteJSON(marauth.util:BuildDataPath(MANAGED_FILE), { entries = list })
end

--- Reads the platform's restrictions back from disk, dropping any that ran out while the server was down.
---@realm server
function moderation:LoadManaged()
    local stored = marauth.util:ReadJSON(marauth.util:BuildDataPath(MANAGED_FILE))
    local list = istable(stored) and istable(stored.entries) and stored.entries or {}

    self.managed = {}

    for i = 1, #list do
        local raw = list[i]
        if ( !istable(raw) ) then continue end

        local entry = self:ReadManaged({
            steamId = raw.steamID64,
            type = raw.kind,
            sanctionId = raw.platformID,
            expiresAt = raw.expires,
            reason = raw.reason,
            targetName = raw.name,
            issuedAt = raw.issuedAt,
            issuedByName = istable(raw.data) and raw.data.issuedByName or nil,
            source = istable(raw.data) and raw.data.source or nil,
        })

        if ( !entry or !self:IsActive(entry) ) then continue end

        self.managed[entry.steamID64] = self.managed[entry.steamID64] or {}
        self.managed[entry.steamID64][entry.platformID] = entry
    end
end

--- Asks the platform for everything it holds on one person, on behalf of a staff member.
---@realm server
---@param client Player
---@param steamID64 string
---@param callback fun(bOk: boolean, data: table, code: string|nil, message: string|nil)
function moderation:RequestPlatformProfile(client, steamID64, callback)
    local limit = math.Clamp(math.floor(tonumber(MARAUTH_CONFIG_MODERATION_RECORD_LIMIT) or 100), 10, 200)

    self:Request("profile", { steamId = steamID64, limit = limit }, client, callback)
end
