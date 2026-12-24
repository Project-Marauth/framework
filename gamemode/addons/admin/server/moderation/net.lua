--- Net handlers behind the Records section and the warning dialog. Every staff handler re-derives authority server-side: the panel hides what a staff member may not do, but that is presentation, and the only thing between a crafted payload and somebody's record is this file.
---@realm server

local moderation = marauth.admin.moderation

--- Platform profile requests one staff member may have waiting at once.
local MAX_PROFILE_REQUESTS = 3

--- Warnings one acknowledgement may mark as read.
local MAX_ACKNOWLEDGED = 20

moderation.profileRequests = moderation.profileRequests or {}

--- Answers one action with a success flag and a line for the notification feed.
---@realm server
---@param client Player
---@param bSuccess boolean
---@param message string
local function respond(client, bSuccess, message)
    if ( !IsValid(client) ) then return end

    net.Start("marauth.moderation.result")
        net.WriteBool(bSuccess == true)
        net.WriteString(tostring(message or ""))
    net.Send(client)
end

--- Whether a player may open Records at all.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canView(client)
    return IsValid(client) and client:IsPlayer() and marauth.admin:CanAccessSection(client, "records")
end

--- Sends one person's profile, then asks the platform for its side and sends that on when it answers.
---@realm server
---@param client Player
---@param steamID64 string
function moderation:SendProfile(client, steamID64)
    self:BuildProfile(steamID64, function(profile)
        if ( !IsValid(client) ) then return end

        local packed = moderation:Pack(profile)

        net.Start("marauth.records.profile")
            net.WriteString(steamID64)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)

    local key = client:SteamID64()
    if ( ( self.profileRequests[key] or 0 ) >= MAX_PROFILE_REQUESTS ) then
        local packed = ""

        net.Start("marauth.records.platform")
            net.WriteString(steamID64)
            net.WriteBool(false)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
            net.WriteString("busy")
            net.WriteString("@admin.server.moderation.platform.busy")
        net.Send(client)

        return
    end

    self.profileRequests[key] = ( self.profileRequests[key] or 0 ) + 1

    self:RequestPlatformProfile(client, steamID64, function(bOk, data, code, message)
        moderation.profileRequests[key] = math.max(0, ( moderation.profileRequests[key] or 1 ) - 1)

        if ( !IsValid(client) ) then return end

        if ( !bOk ) then
            local packed = ""

            net.Start("marauth.records.platform")
                net.WriteString(steamID64)
                net.WriteBool(false)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
                net.WriteString(code or "unavailable")
                net.WriteString(message or "")
            net.Send(client)

            return
        end

        local packed = moderation:Pack(moderation:ReadPlatformProfile(data))

        net.Start("marauth.records.platform")
            net.WriteString(steamID64)
            net.WriteBool(true)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
            net.WriteString("")
            net.WriteString("")
        net.Send(client)
    end)
end

net.Receive("marauth.records.directory", function(len, client)
    if ( !canView(client) ) then return end

    moderation:BuildDirectory(function(directory)
        if ( !IsValid(client) ) then return end

        local packed = moderation:Pack(directory)

        net.Start("marauth.records.directory")
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)
end)

net.Receive("marauth.records.search", function(len, client)
    local text = net.ReadString()
    if ( !canView(client) or !isstring(text) ) then return end

    text = string.sub(text, 1, 64)

    moderation:Search(text, function(people)
        if ( !IsValid(client) ) then return end

        local packed = moderation:Pack({ people = people })

        net.Start("marauth.records.search")
            net.WriteString(text)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)
end)

net.Receive("marauth.records.profile", function(len, client)
    local steamID64 = net.ReadString()
    if ( !canView(client) or !marauth.util:IsSteamID64(steamID64) ) then return end

    moderation:SendProfile(client, steamID64)
end)

net.Receive("marauth.moderation.issue", function(len, client)
    local payload = net.ReadTable()
    if ( !canView(client) or !istable(payload) ) then return end

    local kind = payload.kind
    local def = moderation:GetKind(kind)
    if ( !def ) then return respond(client, false, "@admin.server.moderation.kind.invalid") end

    if ( !moderation:CanIssue(client, kind) ) then
        return respond(client, false, marauth.language:Pack("admin.server.moderation.permission.issue", moderation.kindWords[kind] or def.name))
    end

    local steamID64 = payload.steamID64
    if ( !marauth.util:IsSteamID64(steamID64) ) then return respond(client, false, "@admin.server.moderation.account.invalid") end

    local seconds = 0
    if ( def.bRestriction ) then
        if ( payload.duration != nil and !isstring(payload.duration) ) then
            return respond(client, false, "@admin.server.moderation.duration.invalid")
        end

        seconds = marauth.util:ParseDuration(isstring(payload.duration) and payload.duration or "")
        if ( !seconds ) then
            return respond(client, false, "@admin.server.moderation.duration.invalid")
        end
    end

    local name = isstring(payload.name) and payload.name or ""
    local bSuccess, result = moderation:Issue(kind, steamID64, seconds, isstring(payload.reason) and payload.reason or "", client, { name = name })

    if ( !bSuccess ) then
        return respond(client, false, isstring(result) and result or "@admin.server.moderation.issue.failed")
    end

    respond(client, true, moderation:DescribeResult(kind, moderation:GetKnownName(steamID64) or ( name != "" and name or steamID64 ), seconds))
end)

net.Receive("marauth.moderation.lift", function(len, client)
    local steamID64 = net.ReadString()
    local kind = net.ReadString()
    local reason = net.ReadString()

    if ( !canView(client) or !marauth.util:IsSteamID64(steamID64) ) then return end

    local def = moderation:GetKind(kind)
    if ( !def or !def.bRestriction ) then return respond(client, false, "@admin.server.moderation.lift.restrictionsonly") end

    if ( !moderation:CanLift(client, kind) ) then
        return respond(client, false, marauth.language:Pack("admin.server.moderation.permission.lift", moderation.kindWords[kind] or def.name))
    end

    moderation:LiftKind(steamID64, kind, client, isstring(reason) and reason or "", function(bSuccess, message)
        respond(client, bSuccess, message)
    end)
end)

net.Receive("marauth.moderation.strike", function(len, client)
    local uid = net.ReadString()
    local reason = net.ReadString()

    if ( !canView(client) or !isstring(uid) or #uid > 32 ) then return end

    if ( !client:HasPrivilege(MARAUTH_PRIV_MODERATION_REMOVE) ) then
        return respond(client, false, "@admin.server.moderation.permission.strike")
    end

    reason = moderation:CleanText(reason)
    if ( reason == "" ) then return respond(client, false, "@admin.server.moderation.strike.reason") end

    moderation:Strike(uid, client, reason, function(bSuccess, message)
        respond(client, bSuccess, message)
    end)
end)

net.Receive("marauth.moderation.seen", function(len, client)
    local uids = {}
    for i = 1, net.ReadUInt(16) do
        uids[i] = net.ReadString()
    end

    if ( !IsValid(client) or !istable(uids) ) then return end

    local clean = {}
    for i = 1, math.min(#uids, MAX_ACKNOWLEDGED) do
        if ( isstring(uids[i]) and #uids[i] <= 32 ) then
            clean[#clean + 1] = uids[i]
        end
    end

    moderation:AcknowledgeWarnings(client, clean)
end)
