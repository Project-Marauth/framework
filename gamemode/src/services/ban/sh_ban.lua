---@class marauth.ban
--- Connect-time ban store. Bans an account, a signed device cookie or an IP range, permanently or for a window, and enforces it in `CheckPassword` from a cache hydrated once on `OnDatabaseTablesReady`.
---
--- Distinct from its two neighbours, which are easy to confuse with it: `marauth.blacklist` gates which faction or class a character may take once they are already on the server, and `marauth.admin.access` is an invite roster that only applies while the server is closed. This one answers a single question - may this connection happen at all - and answers it whether or not anything else is enforcing.
---
--- The server half lives in `sv_ban.lua` (cache and persistence) and `sv_gate.lua` (the connect hooks); this file is the shared vocabulary both realms speak.
---@field stored table Client-side mirror of the ban list, newest first, for the admin panel. The server-side cache lives on `byKind` instead.
marauth.ban = marauth.ban or {}
marauth.ban.stored = marauth.ban.stored or {}

-- Declared on both realms rather than only alongside the server cache it describes, because the panel reads it before the first sync arrives and "we do not know yet" has to be false rather than nil for it to say so.
marauth.ban.bReady = marauth.ban.bReady or false

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BAN_VIEW, {
        name        = "@ban.privilege.view.name",
        description = "@ban.privilege.view.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BAN_ADD, {
        name        = "@ban.privilege.add.name",
        description = "@ban.privilege.add.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BAN_REMOVE, {
        name        = "@ban.privilege.remove.name",
        description = "@ban.privilege.remove.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BAN_BULK, {
        name        = "@ban.privilege.bulk.name",
        description = "@ban.privilege.bulk.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_SUPERADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BAN_IMMUNE, {
        name        = "@ban.privilege.immune.name",
        description = "@ban.privilege.immune.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = MARAUTH_USERGROUP_ID_SUPERADMIN,
    })
end

-- Every kind a ban row may be keyed on, as a set, so validation never has to spell them out again.
local VALID_KINDS = {
    [MARAUTH_BAN_KIND_STEAMID] = true,
    [MARAUTH_BAN_KIND_DEVICE]  = true,
    [MARAUTH_BAN_KIND_IP]      = true,
}

-- Which rejection code each kind reports, so the gate never has to branch on the kind to pick a message.
local KIND_REASONS = {
    [MARAUTH_BAN_KIND_STEAMID] = MARAUTH_BAN_REASON_BANNED,
    [MARAUTH_BAN_KIND_DEVICE]  = MARAUTH_BAN_REASON_DEVICE,
    [MARAUTH_BAN_KIND_IP]      = MARAUTH_BAN_REASON_IP,
}

--- Whether a string names a ban kind this service understands.
---@realm shared
---@param kind any
---@return boolean bValid
function marauth.ban:IsValidKind(kind)
    return isstring(kind) and VALID_KINDS[kind] == true
end

--- The rejection code a kind reports when it blocks a connection.
---@realm shared
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@return string reason
function marauth.ban:GetKindReason(kind)
    return KIND_REASONS[kind] or MARAUTH_BAN_REASON_BANNED
end

--- Whether a ban still applies. This is the single definition of "active" in the whole service, and every caller goes through it: a row is live only while it has not been lifted and has not lapsed, and a second copy of that predicate somewhere else is exactly how a banned player ends up connecting.
---
--- Both halves matter independently. `removedAt` is set rather than the row deleted, so an unbanned account keeps its history for a repeat-offender rule to read, and a lapsed row outlives its deadline in cache and database alike until the next sweep touches it.
---@realm shared
---@param entry? table Ban row.
---@return boolean bActive
function marauth.ban:IsEntryActive(entry)
    if ( !istable(entry) ) then return false end
    if ( ( tonumber(entry.removedAt) or 0 ) > 0 ) then return false end

    return marauth.util:IsDeadlineLive(entry.expires)
end

--- Who issued a ban, as a name where one was recorded and as the raw id otherwise. The name is cached in `data` at write time rather than looked up, because the staff member who issued it may well have left by the time anyone reads the row.
---@realm shared
---@param entry? table Ban row.
---@return string label
function marauth.ban:GetStaffName(entry)
    if ( !istable(entry) ) then return "unknown" end

    if ( istable(entry.data) and isstring(entry.data.bannedByName) and entry.data.bannedByName != "" ) then
        return entry.data.bannedByName
    end

    return ( isstring(entry.bannedBy) and entry.bannedBy != "" ) and entry.bannedBy or "unknown"
end

--- Formats a ban's deadline for display.
---@realm shared
---@param entry? table Ban row.
---@return string label
function marauth.ban:FormatExpiry(entry)
    return marauth.util:FormatTimestamp(istable(entry) and entry.expires or 0)
end

--- Resolves the disconnect copy for a ban, substituting the `{reason}`, `{expiry}` and `{url}` tokens. Unconfigured codes fall back to a generic line so a typo in the config can never hand a player an empty disconnect dialog.
---@realm shared
---@param reason string One of the `MARAUTH_BAN_REASON_*` codes.
---@param entry? table Ban row supplying `{reason}` and `{expiry}`.
---@return string message
function marauth.ban:GetMessage(reason, entry)
    local messages = istable(MARAUTH_CONFIG_BAN_MESSAGES) and MARAUTH_CONFIG_BAN_MESSAGES or {}
    local message = isstring(messages[reason]) and marauth.language:Translate(messages[reason]) or marauth.language:Get("ban.message.default")

    local note = ( istable(entry) and isstring(entry.reason) and entry.reason != "" ) and entry.reason or marauth.language:Get("ban.reason.none")
    message = string.Replace(message, "{reason}", note)
    message = string.Replace(message, "{expiry}", self:FormatExpiry(entry))

    local url = isstring(MARAUTH_CONFIG_BAN_URL) and MARAUTH_CONFIG_BAN_URL or ""
    message = string.Replace(message, "{url}", url)

    return string.Trim(message)
end
