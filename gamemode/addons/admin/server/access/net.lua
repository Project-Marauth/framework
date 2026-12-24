--- Net handlers behind the access panel. Every one re-derives the caller's authority from `marauth.admin:CanAccessSection` instead of trusting that the client was only shown the panel it was allowed to see, and validates each field before it can reach the cache or a query.
---@realm server

local access = marauth.admin.access

--- Replies to a caller with a one-line outcome, as a phrase reference, or as a phrase family key the client pluralises with `count`, so the panel can surface a failure without inventing its own copy.
---@realm server
---@param client Player
---@param bSuccess boolean
---@param message string Phrase reference, or a family key when `count` is given.
---@param count? number Count the client pluralises the family with.
---@param arg? any Second placeholder of the family.
local function respond(client, bSuccess, message, count, arg)
    net.Start("marauth.access.result")
        net.WriteBool(bSuccess == true)
        net.WriteString(message)
        net.WriteBool(count != nil)
        if ( count != nil ) then
            net.WriteUInt(count, 32)
        end
        net.WriteType(arg)
    net.Send(client)
end

--- Whether a caller may manage the roster at all.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canManage(client)
    return marauth.util:IsValidPlayer(client) and marauth.admin:CanAccessSection(client, "access")
end

--- Gate for the mutating handlers. Unlike a plain `canManage` check this tells the caller *why* nothing happened: a handler that drops a click in silence is indistinguishable from a broken panel, which is exactly how a missing server-side section registration went unnoticed.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canMutate(client)
    if ( canManage(client) ) then return true end

    if ( marauth.util:IsValidPlayer(client) ) then
        respond(client, false, "@admin.server.access.nopermission")
    end

    return false
end

net.Receive("marauth.access.request", function(len, client)
    if ( !canManage(client) ) then return end

    access:SendTo(client)
end)

net.Receive("marauth.access.add", function(len, client)
    local steamID64 = net.ReadString()
    local entryType = net.ReadString()
    local duration = net.ReadString()
    local reason = net.ReadString()

    if ( !canMutate(client) ) then return end

    steamID64 = access:NormalizeInput(steamID64)
    if ( !steamID64 ) then
        return respond(client, false, "@admin.server.access.invalidid")
    end

    if ( entryType != MARAUTH_ACCESS_TYPE_ALLOW and entryType != MARAUTH_ACCESS_TYPE_DENY ) then return end

    local seconds = access:ParseDuration(isstring(duration) and duration or "")
    if ( !seconds ) then
        return respond(client, false, "@admin.server.access.invalidduration")
    end

    reason = isstring(reason) and string.sub(string.Trim(reason), 1, MARAUTH_ACCESS_REASON_MAX) or ""

    local bSuccess = access:Upsert(steamID64, entryType, seconds, reason, client)
    if ( !bSuccess ) then
        return respond(client, false, "@admin.server.access.storefailed")
    end

    respond(client, true, marauth.language:Pack(entryType == MARAUTH_ACCESS_TYPE_DENY and "admin.server.access.denied" or "admin.server.access.granted", steamID64))
end)

net.Receive("marauth.access.addBatch", function(len, client)
    local ids = {}
    for i = 1, net.ReadUInt(16) do
        ids[i] = net.ReadString()
    end

    local entryType = net.ReadString()
    local duration = net.ReadString()
    local reason = net.ReadString()

    if ( !canMutate(client) ) then return end
    if ( !istable(ids) ) then return end

    if ( entryType != MARAUTH_ACCESS_TYPE_ALLOW and entryType != MARAUTH_ACCESS_TYPE_DENY ) then return end

    if ( #ids == 0 ) then
        return respond(client, false, "@admin.server.access.batch.empty")
    end

    if ( #ids > MARAUTH_ACCESS_BATCH_MAX ) then
        return respond(client, false, marauth.language:Pack("admin.server.access.batch.toomany", #ids, MARAUTH_ACCESS_BATCH_MAX))
    end

    local seconds = access:ParseDuration(isstring(duration) and duration or "")
    if ( !seconds ) then
        return respond(client, false, "@admin.server.access.invalidduration")
    end

    reason = isstring(reason) and string.sub(string.Trim(reason), 1, MARAUTH_ACCESS_REASON_MAX) or ""

    local stored, skipped = 0, 0

    access:BeginBatch()

    for i = 1, #ids do
        local steamID64 = access:NormalizeInput(ids[i])

        if ( steamID64 and access:Upsert(steamID64, entryType, seconds, reason, client) ) then
            stored = stored + 1
            continue
        end

        skipped = skipped + 1
    end

    access:EndBatch()

    local bDenied = entryType == MARAUTH_ACCESS_TYPE_DENY
    if ( skipped > 0 ) then
        return respond(client, stored > 0, bDenied and "admin.server.access.batch.denied.skipped" or "admin.server.access.batch.granted.skipped", stored, skipped)
    end

    respond(client, stored > 0, bDenied and "admin.server.access.batch.denied" or "admin.server.access.batch.granted", stored)
end)

-- Background correction rather than an action anyone took, so it answers with nothing at all: the roster it rewrites is pushed back out by `SetEntryName`, and a notification per resolved name would bury whatever the admin was actually doing.
net.Receive("marauth.access.names", function(len, client)
    local names = net.ReadTable()
    if ( !canManage(client) or !istable(names) ) then return end

    local applied = 0

    access:BeginBatch()

    for steamID64, name in pairs(names) do
        if ( applied >= MARAUTH_ACCESS_NAME_BATCH ) then break end

        applied = applied + 1
        access:SetEntryName(steamID64, name)
    end

    access:EndBatch()
end)

net.Receive("marauth.access.remove", function(len, client)
    local steamID64 = net.ReadString()
    local entryType = net.ReadString()

    if ( !canMutate(client) ) then return end

    steamID64 = access:NormalizeInput(steamID64)
    if ( !steamID64 ) then
        return respond(client, false, "@admin.server.access.invalidid")
    end

    if ( entryType != nil and entryType != MARAUTH_ACCESS_TYPE_ALLOW and entryType != MARAUTH_ACCESS_TYPE_DENY ) then return end

    local removed = access:Revoke(steamID64, entryType, client)
    if ( removed == 0 ) then
        if ( entryType != MARAUTH_ACCESS_TYPE_DENY and access:IsPlaytester(steamID64) ) then
            return respond(client, false, "@admin.server.access.playtester.managed")
        end

        return respond(client, false, marauth.language:Pack("admin.server.access.remove.none", steamID64))
    end

    if ( access:IsPlaytester(steamID64) ) then
        return respond(client, true, "admin.server.access.remove.playtester", removed, steamID64)
    end

    respond(client, true, "admin.server.access.remove", removed, steamID64)
end)

net.Receive("marauth.access.toggle", function(len, client)
    local bEnforce = net.ReadBool()
    if ( !canMutate(client) ) then return end

    if ( !client:HasPrivilege(MARAUTH_PRIV_ACCESS_TOGGLE) ) then
        return respond(client, false, "@admin.server.access.toggle.nopermission")
    end

    local bEnforcing, kicked = access:SetEnforcing(bEnforce == true, client)

    if ( kicked > 0 ) then
        return respond(client, true, "admin.server.access.toggle.kicked", kicked)
    end

    respond(client, true, bEnforcing and "@admin.server.access.toggle.closed" or "@admin.server.access.toggle.open")
end)
