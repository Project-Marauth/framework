--- Net handlers behind the Bans panel. They live here rather than in the `marauth.ban` service because they gate on `marauth.admin:CanAccessSection`, and a framework service reaching up into the admin addon is a dependency that breaks the moment someone removes it. The service keeps its surface to `Ban`, `Unban`, `Evaluate` and `GetHistory`.
---
--- Every handler re-derives authority server-side. The panel hides what a staff member may not do, but that is presentation: the only thing standing between a crafted payload and the ban list is this file.
---@realm server

local ban = marauth.ban

--- Answers one request with a success flag and a line for the notification feed.
---@realm server
---@param client Player
---@param bSuccess boolean
---@param message string
local function respond(client, bSuccess, message)
    net.Start("marauth.ban.result")
        net.WriteBool(bSuccess == true)
        net.WriteString(message)
    net.Send(client)
end

--- Whether a player may see the ban list at all.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canView(client)
    return marauth.util:IsValidPlayer(client) and marauth.admin:CanAccessSection(client, "bans")
end

--- Whether a player may act on the ban list, answering them when they may not.
---@realm server
---@param client Player
---@param privilege string The privilege the action needs.
---@param refusal string What to tell them when they lack it.
---@return boolean bAllowed
local function canAct(client, privilege, refusal)
    if ( !canView(client) ) then return false end

    if ( !client:HasPrivilege(privilege) ) then
        respond(client, false, refusal)
        return false
    end

    return true
end

net.Receive("marauth.ban.request", function(len, client)
    if ( !canView(client) ) then return end

    ban:SendTo(client)
end)

net.Receive("marauth.ban.add", function(len, client)
    local payload = net.ReadTable()
    if ( !canAct(client, MARAUTH_PRIV_BAN_ADD, "@admin.server.bans.nopermission.add") ) then return end
    if ( !istable(payload) ) then return end

    local kind = isstring(payload.kind) and payload.kind or MARAUTH_BAN_KIND_STEAMID
    if ( !ban:IsValidKind(kind) ) then
        return respond(client, false, "@admin.server.bans.kind.invalid")
    end

    local target = payload.target
    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        target = marauth.util:ResolveSteamID64(target)
        if ( !target ) then
            return respond(client, false, marauth.language:Pack("admin.server.bans.account.unreadable", tostring(payload.target)))
        end
    end

    if ( payload.duration != nil and !isstring(payload.duration) ) then
        return respond(client, false, "@admin.server.bans.duration.invalid")
    end

    local seconds = marauth.util:ParseDuration(payload.duration)
    if ( !seconds ) then
        return respond(client, false, "@admin.server.bans.duration.invalid")
    end

    local reason = isstring(payload.reason) and string.sub(payload.reason, 1, MARAUTH_BAN_REASON_MAX) or ""

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        local bPermitted, permitReason = hook.Run("CanPlayerIssueSanction", client, MARAUTH_MODERATION_KIND_BAN, target, seconds, reason)
        if ( bPermitted == false ) then
            return respond(client, false, isstring(permitReason) and permitReason or "@admin.server.bans.refused")
        end
    end

    local bSuccess, result = ban:Ban(kind, target, seconds, reason, client)
    if ( !bSuccess ) then
        return respond(client, false, isstring(result) and result or "@admin.server.bans.storefailed")
    end

    if ( seconds > 0 ) then
        return respond(client, true, marauth.language:Pack("admin.server.bans.banned.timed", result.target, marauth.util:FormatDuration(seconds)))
    end

    respond(client, true, marauth.language:Pack("admin.server.bans.banned.permanent", result.target))
end)

net.Receive("marauth.ban.remove", function(len, client)
    local kind = net.ReadString()
    local target = net.ReadString()

    if ( !canAct(client, MARAUTH_PRIV_BAN_REMOVE, "@admin.server.bans.nopermission.remove") ) then return end
    if ( !isstring(kind) or !isstring(target) ) then return end

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        local steamID64 = ban:NormalizeTarget(kind, target)
        if ( steamID64 and !ban:CanStaffBan(client, steamID64) ) then
            return respond(client, false, "@admin.server.bans.outranks")
        end
    end

    if ( ban:Unban(kind, target, client) == 0 ) then
        return respond(client, false, "@admin.server.bans.none")
    end

    respond(client, true, marauth.language:Pack("admin.server.bans.lifted", target))
end)

net.Receive("marauth.ban.bulk", function(len, client)
    local source = net.ReadString()
    local within = net.ReadString()

    if ( !canAct(client, MARAUTH_PRIV_BAN_BULK, "@admin.server.bans.nopermission.bulk") ) then return end
    if ( !isstring(source) or source == "" ) then return end

    if ( within != nil and !isstring(within) ) then
        return respond(client, false, "@admin.server.bans.window.invalid")
    end

    local seconds = marauth.util:ParseDuration(within)
    if ( !seconds ) then
        return respond(client, false, "@admin.server.bans.window.invalid")
    end

    local since = seconds > 0 and ( os.time() - seconds ) or 0
    local removed = ban:UnbanBySource(source, since, client)
    if ( removed == 0 ) then
        return respond(client, false, marauth.language:Pack("admin.server.bans.bulk.none", source))
    end

    respond(client, true, marauth.language:PackPlural("admin.server.bans.bulk.lifted", removed, source))
end)

net.Receive("marauth.ban.history", function(len, client)
    local steamID64 = net.ReadString()
    if ( !canView(client) ) then return end
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    ban:GetHistory(steamID64, function(entries)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        local packed = sfs.encode(entries)
        local bCompressed = #packed > 60000

        if ( bCompressed ) then
            packed = util.Compress(packed)
        end

        net.Start("marauth.ban.history")
            net.WriteString(steamID64)
            net.WriteBool(bCompressed)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)
end)
