---@class marauth.anticheat
--- Connection screening. Watches who connects and decides whether they are the same person as somebody already on record, whether they are hiding behind a proxy, and whether either answer amounts to evading a ban.
---
--- Nothing here punishes on its own: every detector reports through `Flag`, which is the one place a verdict turns into a kick or a ban, and the one place the kill switch and the rate limiter can stop it.
---
--- The server half lives under `core/`; this file is the shared vocabulary, and the only part of it a client ever sees is the list of trait names it is asked to report.
---@field flags table Client-side mirror of the open flags, for the admin panel. The server-side state lives on `accounts` instead.
marauth.anticheat = marauth.anticheat or {}
marauth.anticheat.flags = marauth.anticheat.flags or {}

-- What a flag is about. Coded so the panel can group them and so `MARAUTH_CONFIG_ANTICHEAT_ACTIONS` can carry a separate response per kind.
MARAUTH_ANTICHEAT_FLAG_VPN         = "vpn"
MARAUTH_ANTICHEAT_FLAG_ALT         = "alt"
MARAUTH_ANTICHEAT_FLAG_EVASION     = "evasion"
MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE = "familyshare"
MARAUTH_ANTICHEAT_FLAG_WIPE        = "wipe"
MARAUTH_ANTICHEAT_FLAG_SILENT      = "silent"
MARAUTH_ANTICHEAT_FLAG_FORGED      = "forged"
MARAUTH_ANTICHEAT_FLAG_PROFILE     = "profile"

-- What a flag may do. `flag` records and tells staff but never removes anyone, which is where every detector should start.
MARAUTH_ANTICHEAT_ACTION_OFF  = "off"
MARAUTH_ANTICHEAT_ACTION_FLAG = "flag"
MARAUTH_ANTICHEAT_ACTION_KICK = "kick"
MARAUTH_ANTICHEAT_ACTION_BAN  = "ban"

-- The extra mode the alt rule alone understands: act only when the account it was linked to is under a live ban, which is the difference between catching evasion and banning somebody's brother.
MARAUTH_ANTICHEAT_ACTION_EVASION = "evasion"

-- Ban sources this addon stamps, so `unbanbysource` can lift one detector's work without touching another's.
MARAUTH_ANTICHEAT_SOURCE_VPN     = "anticheat.vpn"
MARAUTH_ANTICHEAT_SOURCE_ALT     = "anticheat.alt"
MARAUTH_ANTICHEAT_SOURCE_EVASION = "anticheat.evasion"

-- Reading the flags, and acting on them. Separated because most of what a moderator needs here is to look at what fired and why, and the settings behind it decide whether the whole system removes people.
MARAUTH_PRIV_ANTICHEAT_VIEW   = "admin.anticheat.view"
MARAUTH_PRIV_ANTICHEAT_MANAGE = "admin.anticheat.manage"

-- Being invisible to every detector. For the staff account that tests from a VPN, and for the second account somebody is knowingly allowed to hold.
MARAUTH_PRIV_ANTICHEAT_BYPASS = "admin.anticheat.bypass"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_ANTICHEAT_VIEW, {
        name        = "@anticheat.privilege.view.name",
        description = "@anticheat.privilege.view.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_ANTICHEAT_MANAGE, {
        name        = "@anticheat.privilege.manage.name",
        description = "@anticheat.privilege.manage.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = MARAUTH_USERGROUP_ID_SUPERADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_ANTICHEAT_BYPASS, {
        name        = "@anticheat.privilege.bypass.name",
        description = "@anticheat.privilege.bypass.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })
end

-- Length of a minted device nonce, and of the hex signature that authenticates it. Both are fixed so a malformed reply is refused on sight rather than after a query.
MARAUTH_ANTICHEAT_NONCE_LENGTH = 32
MARAUTH_ANTICHEAT_SIGNATURE_LENGTH = 64

-- Trait keys the client is asked to report. Shared because the client has to know what to collect; how much each one counts is server-side with the rest of the thresholds.
-- No trait names a machine on its own. The `install*` times say when Steam wrote this copy of the game, which differs between downloads and survives deleting every file this addon wrote. The rest are settings and hardware that many players share.
MARAUTH_ANTICHEAT_PARAMS = {
    "installMap",
    "installFont",
    "installPlatform",
    "platform",
    "display",
    "timezone",
    "language",
    "sensitivity",
}

-- Fewest traits a reply must carry before it is worth storing. A client that reports two values is not an installation that can be recognised later.
MARAUTH_ANTICHEAT_PARAM_MINIMUM = 5

-- Longest a single reported trait value may be. Values are hashes, numbers and short strings; anything longer is a client trying its luck.
MARAUTH_ANTICHEAT_VALUE_MAX = 64

-- Every parameter name as a set, so validating a reply is a lookup rather than a walk.
local PARAM_SET = {}
for i = 1, #MARAUTH_ANTICHEAT_PARAMS do
    PARAM_SET[MARAUTH_ANTICHEAT_PARAMS[i]] = true
end

--- Whether a string is a trait key this addon asked for. Reported parameters are keys in a table that reaches a query, so unknown names are dropped rather than stored.
---@realm shared
---@param param any
---@return boolean bKnown
function marauth.anticheat:IsKnownParam(param)
    return isstring(param) and PARAM_SET[param] == true
end

--- Whether a reported trait value is safe to store: printable, short, and free of the quote and placeholder characters that the bundled MySQL wrapper mishandles when it substitutes parameters.
---@realm shared
---@param value any
---@return boolean bSafe
function marauth.anticheat:IsSafeValue(value)
    if ( !isstring(value) or value == "" ) then return false end
    if ( #value > MARAUTH_ANTICHEAT_VALUE_MAX ) then return false end

    return string.match(value, "^[%w%._%-:]+$") != nil
end

--- Whether a string is a well-formed device cookie: `steamID64,nonce,signature`, with both trailing fields exactly the length and charset they are minted at. Returns the parts so a caller never has to split it twice.
---@realm shared
---@param cookie any
---@return string|nil steamID64
---@return string|nil nonce
---@return string|nil signature
function marauth.anticheat:ParseCookie(cookie)
    if ( !isstring(cookie) or cookie == "" ) then return nil end

    local steamID64, nonce, signature = string.match(cookie, "^(%d+),(%w+),(%x+)$")
    if ( !steamID64 ) then return nil end

    if ( !marauth.util:IsSteamID64(steamID64) ) then return nil end
    if ( #nonce != MARAUTH_ANTICHEAT_NONCE_LENGTH ) then return nil end
    if ( #signature != MARAUTH_ANTICHEAT_SIGNATURE_LENGTH ) then return nil end

    return steamID64, nonce, signature
end

--- English label for a flag kind, for the log lines and the console readouts. The panel shows `GetFlagTitle`.
---@realm shared
---@param kind string One of the `MARAUTH_ANTICHEAT_FLAG_*` values.
---@return string label
function marauth.anticheat:GetFlagLabel(kind)
    local labels = {
        [MARAUTH_ANTICHEAT_FLAG_VPN]         = "Proxy",
        [MARAUTH_ANTICHEAT_FLAG_ALT]         = "Alt Account",
        [MARAUTH_ANTICHEAT_FLAG_EVASION]     = "Ban Evasion",
        [MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE] = "Family Share",
        [MARAUTH_ANTICHEAT_FLAG_WIPE]        = "Identity Wiped",
        [MARAUTH_ANTICHEAT_FLAG_SILENT]      = "No Reply",
        [MARAUTH_ANTICHEAT_FLAG_FORGED]      = "Forged Cookie",
        [MARAUTH_ANTICHEAT_FLAG_PROFILE]     = "Profile Risk",
    }

    return labels[kind] or tostring(kind)
end

--- Phrase key of each flag kind's label, for the panel.
local FLAG_TITLE_KEYS = {
    [MARAUTH_ANTICHEAT_FLAG_VPN]         = "anticheat.flag.vpn",
    [MARAUTH_ANTICHEAT_FLAG_ALT]         = "anticheat.flag.alt",
    [MARAUTH_ANTICHEAT_FLAG_EVASION]     = "anticheat.flag.evasion",
    [MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE] = "anticheat.flag.familyshare",
    [MARAUTH_ANTICHEAT_FLAG_WIPE]        = "anticheat.flag.wipe",
    [MARAUTH_ANTICHEAT_FLAG_SILENT]      = "anticheat.flag.silent",
    [MARAUTH_ANTICHEAT_FLAG_FORGED]      = "anticheat.flag.forged",
    [MARAUTH_ANTICHEAT_FLAG_PROFILE]     = "anticheat.flag.profile",
}

--- Label of a flag kind as the panel shows it, in the player's language.
---@realm shared
---@param kind string One of the `MARAUTH_ANTICHEAT_FLAG_*` values.
---@return string label
function marauth.anticheat:GetFlagTitle(kind)
    local key = FLAG_TITLE_KEYS[kind]
    if ( !key ) then return self:GetFlagLabel(kind) end

    return marauth.language:Get(key)
end
