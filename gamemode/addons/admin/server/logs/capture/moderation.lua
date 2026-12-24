--- Records bans, kicks, refused connections and the anti-cheat. Address and device bans keep their target to themselves, and a ban's data bag is never copied, because either can hold an address or a device cookie.
---@realm server

local logs = marauth.admin.logs

local REFUSAL_THROTTLE = 60
local DETECTION_THROTTLE = 60

--- Copies the safe parts of a ban onto a record.
---@realm server
---@param payload table
---@param entry table
---@return table payload
function logs:AddBan(payload, entry)
    payload.banKind = entry.kind
    payload.reason = self:ScrubText(entry.reason)
    payload.source = entry.source
    payload.permanent = entry.expires == 0

    if ( isstring(entry.steamID64) and entry.steamID64 != "" ) then
        payload.targetSteamId = entry.steamID64
        payload.targetName = entry.name != "" and entry.name or self:OnlineName(entry.steamID64)
    end

    return payload
end

--- Records a ban issued, by whoever the ban names as its author.
---@realm server
---@param entry table
function logs:OnBanIssuedLogged(entry)
    if ( !istable(entry) ) then return end

    local payload = self:StaffRecord(entry.bannedBy, istable(entry.data) and entry.data.bannedByName or nil)
    self:AddBan(payload, entry)
    payload.durationSec = ( tonumber(entry.expires) or 0 ) > 0 and ( entry.expires - ( tonumber(entry.bannedAt) or 0 ) ) or 0
    self:Add("ban_issued", payload)
end

--- Records a ban lifted.
---@realm server
---@param entry table
---@param staff Player|string|nil
function logs:OnBanLiftedLogged(entry, staff)
    if ( !istable(entry) ) then return end

    self:Add("ban_lifted", self:AddBan(self:StaffRecord(staff), entry))
end

--- Records a whole batch of automated bans lifted at once.
---@realm server
---@param source string
---@param removed number
---@param staff Player|string|nil
function logs:OnBansLiftedLogged(source, removed, staff)
    local payload = self:StaffRecord(staff)
    payload.source = source
    payload.count = removed
    self:Add("bans_lifted_in_bulk", payload)
end

--- Records a connection turned away. The engine asks again whenever a packet drops or the client retries, so each account and gate is only recorded once a minute.
---@realm server
---@param steamID64 string
---@param name string|nil
---@param source string Which gate refused them.
---@param reason string|nil
function logs:OnConnectRefusedLogged(steamID64, name, source, reason)
    if ( !isstring(steamID64) or !self:Throttle("join_refused:" .. steamID64 .. ":" .. tostring(source), REFUSAL_THROTTLE) ) then return end

    self:Add("join_refused", {
        targetSteamId = steamID64,
        targetName = isstring(name) and name or nil,
        source = tostring(source),
        reason = self:ScrubText(reason),
    })
end

--- Records a player removed from the server. The workshop gate turns people away for missing content, which is a refused join rather than a kick.
---@realm server
---@param client Player
---@param reason string|nil
---@param source string|nil
function logs:OnPlayerKickedLogged(client, reason, source)
    if ( !self:IsHuman(client) ) then return end

    if ( source == "workshop" ) then
        self:OnConnectRefusedLogged(client:SteamID64(), client:SteamName(), "workshop", "Missing required content")
        return
    end

    local payload = self:AddTarget({}, client)
    payload.reason = self:ScrubText(reason)
    payload.source = source or "unknown"
    self:Add("player_kicked", payload)
end

--- Records an anti-cheat detection and what was done about it. The evidence stays with the anti-cheat; the hook does not even carry it.
---@realm server
---@param steamID64 string
---@param kind string
---@param reason string
---@param action string
function logs:OnAnticheatFlaggedLogged(steamID64, kind, reason, action)
    if ( !self:Throttle("anticheat_detection:" .. tostring(steamID64) .. ":" .. tostring(kind), DETECTION_THROTTLE) ) then return end

    self:Add("anticheat_detection", {
        targetSteamId = steamID64,
        targetName = self:OnlineName(steamID64),
        kind = tostring(kind),
        reason = self:ScrubText(reason),
        action = tostring(action),
    })
end

--- Records staff dismissing a detection.
---@realm server
---@param steamID64 string
---@param kind string|nil
---@param staff Player|nil
function logs:OnAnticheatDismissedLogged(steamID64, kind, staff)
    local payload = self:StaffRecord(staff)
    payload.targetSteamId = steamID64
    payload.targetName = self:OnlineName(steamID64)
    payload.kind = kind or "all"
    self:Add("anticheat_dismissed", payload)
end

--- Records an account excused from the anti-cheat, or put back in scope.
---@realm server
---@param steamID64 string
---@param bExempt boolean
---@param staff Player|nil
function logs:OnAnticheatExemptLogged(steamID64, bExempt, staff)
    local payload = self:StaffRecord(staff)
    payload.targetSteamId = steamID64
    payload.targetName = self:OnlineName(steamID64)
    payload.exempt = bExempt == true
    self:Add("anticheat_exemption_changed", payload)
end

--- Records two accounts vouched for as one household.
---@realm server
---@param idA string
---@param idB string
---@param staff Player|string|nil
function logs:OnAnticheatLinkedLogged(idA, idB, staff)
    local payload = self:StaffRecord(staff)
    payload.targetSteamId = idA
    payload.linkedSteamId = idB
    self:Add("anticheat_accounts_linked", payload)
end

logs:Listen("OnBanIssued", "moderation.ban", function(entry)
    logs:OnBanIssuedLogged(entry)
end)

logs:Listen("OnBanLifted", "moderation.unban", function(entry, staff)
    logs:OnBanLiftedLogged(entry, staff)
end)

logs:Listen("OnBansLiftedBySource", "moderation.bulk", function(source, removed, staff)
    logs:OnBansLiftedLogged(source, removed, staff)
end)

logs:Listen("OnPlayerKicked", "moderation.kick", function(client, reason, source)
    logs:OnPlayerKickedLogged(client, reason, source)
end)

logs:Listen("OnPlayerConnectRefused", "moderation.refused", function(steamID64, name, source, reason)
    logs:OnConnectRefusedLogged(steamID64, name, source, reason)
end)

logs:Listen("OnAnticheatFlagged", "moderation.anticheat", function(steamID64, kind, reason, action)
    logs:OnAnticheatFlaggedLogged(steamID64, kind, reason, action)
end)

logs:Listen("OnAnticheatFlagDismissed", "moderation.dismissed", function(steamID64, kind, staff)
    logs:OnAnticheatDismissedLogged(steamID64, kind, staff)
end)

logs:Listen("OnAnticheatExemptionChanged", "moderation.exempt", function(steamID64, bExempt, staff)
    logs:OnAnticheatExemptLogged(steamID64, bExempt, staff)
end)

logs:Listen("OnAnticheatAccountsLinked", "moderation.linked", function(idA, idB, staff)
    logs:OnAnticheatLinkedLogged(idA, idB, staff)
end)
