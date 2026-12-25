---@class marauth.admin.access
--- Server access gate: a per-SteamID allow/deny roster that decides who may connect at all. Distinct from HL2RP's per-class `whitelistId` requirement, which gates which role a character may take once they are already on the server.
---
--- The server half lives in `server/access/access.lua` (cache and persistence), `server/access/gate.lua` (the connect hooks) and `server/access/net.lua`; the panel is registered from `client/vgui/access/access.lua`. This file is the shared vocabulary both realms speak.
---@field stored table Client-side mirror of the roster, as the newest-first array the server sorted it into. The server-side cache lives on `entries` instead, keyed by SteamID64 and kind.
marauth.admin = marauth.admin or {}
marauth.admin.access = marauth.admin.access or {}

-- Entry kinds. A deny always outranks an allow for the same SteamID, so a revoked player cannot slip back in through a stale invite.
MARAUTH_ACCESS_TYPE_ALLOW = "allow"
MARAUTH_ACCESS_TYPE_DENY  = "deny"

-- Rejection codes. Coded rather than free text so the wording lives in `MARAUTH_CONFIG_ACCESS_MESSAGES` and the gate never invents a message of its own, mirroring `MARAUTH_QUIZ_REASON_*`.
MARAUTH_ACCESS_REASON_NOT_LISTED = "not_listed"
MARAUTH_ACCESS_REASON_EXPIRED    = "expired"
MARAUTH_ACCESS_REASON_DENIED     = "denied"
MARAUTH_ACCESS_REASON_NOT_READY  = "not_ready"

-- Longest note accepted on an entry, matching the `reason` column width so a payload can never be silently truncated by the database.
MARAUTH_ACCESS_REASON_MAX = 255

-- Longest display name stored on an entry, matching the `name` column width.
MARAUTH_ACCESS_NAME_MAX = 64

-- Ceiling on one batch add, and on one batch of Steam names pushed back from a panel. Both bound a single net payload; a paste larger than this is refused with a count rather than silently trimmed.
MARAUTH_ACCESS_BATCH_MAX = 250
MARAUTH_ACCESS_NAME_BATCH = 50

-- Why a pasted cell could not be read as an account. Coded so the batch dialog can explain each dropped line rather than reporting a bare count.
MARAUTH_ACCESS_INPUT_UNREADABLE = "unreadable"
MARAUTH_ACCESS_INPUT_VANITY     = "vanity"

-- Opening and closing the server is separated from editing the roster, because one is a routine moderation action and the other takes the whole server offline to anyone unlisted.
MARAUTH_PRIV_ACCESS_TOGGLE = "admin.access.toggle"

-- Getting in past a closed server, which is a different question from being allowed to edit who else does. Declared at `admin` so every admin-rooted group keeps the bypass it has always had, while a group rooted at `user` - a community partner, an event host, a paid tier - can be granted it outright without being made staff. A staff group can equally be denied it, which is the only way to make a closed server closed to staff too.
MARAUTH_PRIV_ACCESS_BYPASS = "admin.access.bypass"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_ACCESS_TOGGLE, {
        name        = "@admin.shared.privilege.access.toggle.name",
        description = "@admin.shared.privilege.access.toggle.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = "superadmin",
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_ACCESS_BYPASS, {
        name        = "@admin.shared.privilege.access.bypass.name",
        description = "@admin.shared.privilege.access.bypass.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "admin",
    })
end

--- Whether a string looks like a SteamID64. Thin alias over the boot-level helper, kept so the gate's own call sites read in its own vocabulary.
---@realm shared
---@param steamID64 any
---@return boolean bValid
function marauth.admin.access:IsSteamID64(steamID64)
    return marauth.util:IsSteamID64(steamID64)
end

--- Turns one pasted cell into a SteamID64. Accepts every SteamID spelling plus a `steamcommunity.com/profiles/<id>` link, because a roster pasted out of a spreadsheet is as likely to hold profile links as bare ids. A vanity `/id/<name>` link is refused rather than guessed at: resolving one needs the Steam Web API, and quietly skipping it would drop a person from an invite list without saying so.
---@realm shared
---@param input any Raw cell text.
---@return string|nil steamID64
---@return string|nil reason One of the `MARAUTH_ACCESS_INPUT_*` codes when the cell could not be read.
function marauth.admin.access:NormalizeInput(input)
    if ( !isstring(input) ) then return nil, MARAUTH_ACCESS_INPUT_UNREADABLE end

    input = string.Trim(input)
    if ( input == "" ) then return nil, MARAUTH_ACCESS_INPUT_UNREADABLE end

    local parsed = marauth.util:ParseSteamID(input)
    if ( parsed ) then return parsed end

    local lowered = string.lower(input)

    local digits = string.match(lowered, "steamcommunity%.com/profiles/(%d+)")
    if ( digits and marauth.util:IsSteamID64(digits) ) then return digits end

    if ( string.find(lowered, "steamcommunity%.com/id/") ) then return nil, MARAUTH_ACCESS_INPUT_VANITY end

    return nil, MARAUTH_ACCESS_INPUT_UNREADABLE
end

--- Splits a pasted block into a de-duplicated list of SteamID64s and a list of the cells that could not be read. Cells are separated by any run of whitespace, commas or semicolons, so a spreadsheet column, a comma-separated export and a hand-typed line all parse the same way, and a header row simply lands in the rejected list.
---@realm shared
---@param text string Raw pasted text.
---@return table ids Array of unique SteamID64s, in the order they appeared.
---@return table rejected Array of { text, reason } for each unreadable cell.
function marauth.admin.access:ParseIdList(text)
    local ids, rejected = {}, {}
    if ( !isstring(text) or text == "" ) then return ids, rejected end

    local seen = {}

    for token in string.gmatch(text, "[^%s,;]+") do
        local steamID64, reason = self:NormalizeInput(token)

        if ( !steamID64 ) then
            rejected[#rejected + 1] = { text = token, reason = reason }
            continue
        end

        if ( seen[steamID64] ) then continue end

        seen[steamID64] = true
        ids[#ids + 1] = steamID64
    end

    return ids, rejected
end

--- Normalises admin input into a SteamID64. Accepts every id spelling, a Steam profile link, or the name of a connected player. Offline players can only be addressed by id, which is why the commands take a string rather than `MARAUTH_TYPE.player`.
---@realm shared
---@param input string
---@return string|nil steamID64
---@return string|nil name Display name when the input resolved through a connected player.
function marauth.admin.access:ResolveSteamID64(input)
    local steamID64 = self:NormalizeInput(input)
    if ( steamID64 ) then return steamID64 end

    return marauth.util:ResolveSteamID64(input)
end

--- Parses an admin-supplied duration into seconds. Thin alias over the boot-level helper, kept so the gate's own call sites and the commands that already name it read in its own vocabulary.
---@realm shared
---@param text? string Duration text. An empty or missing value means permanent.
---@return number|nil seconds Seconds from now, 0 for permanent, or nil when the text is not a valid duration.
function marauth.admin.access:ParseDuration(text)
    return marauth.util:ParseDuration(text)
end

--- Whether an entry still applies. Entries are pruned lazily, so a lapsed row can outlive its deadline in both the cache and the database until the next sweep touches it.
---@realm shared
---@param entry? table
---@return boolean bActive
function marauth.admin.access:IsEntryActive(entry)
    if ( !istable(entry) ) then return false end

    return marauth.util:IsDeadlineLive(entry.expires)
end

--- Whether an allow entry is managed by the Resilience playtester whitelist.
---@realm shared
---@param entry? table
---@return boolean bPlaytester
function marauth.admin.access:IsPlaytesterEntry(entry)
    return istable(entry) and entry.type == MARAUTH_ACCESS_TYPE_ALLOW and istable(entry.data) and entry.data.source == "resilience_playtesters"
end

--- Who added an entry, as a name where one was recorded and as the raw id otherwise. The name is cached in `data` at write time rather than looked up, because the staff member who issued an invite may well have left by the time anyone reads the row.
---@realm shared
---@param entry? table
---@return string label
function marauth.admin.access:GetStaffName(entry)
    if ( !istable(entry) ) then return "unknown" end

    if ( istable(entry.data) and isstring(entry.data.addedByName) and entry.data.addedByName != "" ) then
        return entry.data.addedByName
    end

    return isstring(entry.addedBy) and entry.addedBy != "" and entry.addedBy or "unknown"
end

--- Formats an entry's deadline for display.
---@realm shared
---@param entry? table
---@return string label
function marauth.admin.access:FormatExpiry(entry)
    return marauth.util:FormatTimestamp(istable(entry) and entry.expires or 0)
end

--- Formats a span of seconds as a coarse "3d 4h" / "45m" label. Thin alias over the boot-level helper.
---@realm shared
---@param seconds number Span in seconds.
---@return string label
function marauth.admin.access:FormatDuration(seconds)
    return marauth.util:FormatDuration(seconds)
end

--- Resolves the rejection copy for a reason code, substituting the `{reason}`, `{expiry}` and `{url}` tokens. Unconfigured codes fall back to a generic line so a typo in the config can never hand a player an empty disconnect dialog.
---@realm shared
---@param reason string One of the `MARAUTH_ACCESS_REASON_*` codes.
---@param entry? table Entry the rejection came from, supplying `{reason}` and `{expiry}`.
---@return string message
function marauth.admin.access:GetMessage(reason, entry)
    local messages = istable(MARAUTH_CONFIG_ACCESS_MESSAGES) and MARAUTH_CONFIG_ACCESS_MESSAGES or {}
    local message = marauth.language:Translate(messages[reason])

    if ( !isstring(message) or message == "" ) then
        message = marauth.language:Get("admin.shared.access.message.default")
    end

    local note = istable(entry) and isstring(entry.reason) and entry.reason or ""
    if ( note == "" ) then note = marauth.language:Get("admin.shared.access.reason.none") end

    message = string.Replace(message, "{reason}", note)
    message = string.Replace(message, "{expiry}", self:FormatExpiry(entry))
    message = string.Replace(message, "{url}", isstring(MARAUTH_CONFIG_ACCESS_URL) and MARAUTH_CONFIG_ACCESS_URL or "")
    message = string.Replace(message, "{discord_url}", isstring(MARAUTH_CONFIG_LINK_DISCORD) and MARAUTH_CONFIG_LINK_DISCORD or "https://discord.gg/project-resilience")

    return string.Trim(message)
end
