---@class marauth.admin.moderation
--- Staff moderation: warnings, kicks, bans, text mutes, voice gags, OOC timeouts and private notes, every one of them kept as a record against the account, enforced in game and mirrored to the platform when a backend such as Relay is connected. The Records section of the admin panel is its window: look anyone up, read their profile and their full record, and act on them.
---
--- Bans are not stored here. They stay with `marauth.ban`, which owns the connect gate; this addon mirrors each staff ban into its own records so a person's history reads in one place and reaches the platform like everything else.
---
--- The server half lives in `server/moderation/moderation.lua` (records, cache, enforcement), `server/moderation/platform.lua` (the platform link), `server/moderation/records.lua` (profiles and search), `server/moderation/hooks.lua` and `server/moderation/net.lua`; the panel lives under `ui/`. This file is the vocabulary both realms speak.
---@field kinds table<string, table> Every sanction kind, keyed by its id.
marauth.admin = marauth.admin or {}
marauth.admin.moderation = marauth.admin.moderation or {}

local moderation = marauth.admin.moderation

-- Sanction kinds. The strings are the platform's own sanction types, so a record keeps one name from the game to the website and back.
MARAUTH_MODERATION_KIND_WARN = "warn"
MARAUTH_MODERATION_KIND_KICK = "kick"
MARAUTH_MODERATION_KIND_BAN  = "ban"
MARAUTH_MODERATION_KIND_MUTE = "mute"
MARAUTH_MODERATION_KIND_GAG  = "gag"
MARAUTH_MODERATION_KIND_OOC  = "ooc_timeout"
MARAUTH_MODERATION_KIND_NOTE = "note"

-- Where a record stands. `recorded` is a warning, kick or note that simply happened; the other four describe a restriction, or a record somebody struck off.
MARAUTH_MODERATION_STATUS_ACTIVE   = "active"
MARAUTH_MODERATION_STATUS_EXPIRED  = "expired"
MARAUTH_MODERATION_STATUS_LIFTED   = "lifted"
MARAUTH_MODERATION_STATUS_VOIDED   = "voided"
MARAUTH_MODERATION_STATUS_RECORDED = "recorded"

-- How far a record has travelled to the platform. `pending` waits for the platform to take it, `lifting` waits for it to hear the record was lifted, `local` never leaves this server.
MARAUTH_MODERATION_SYNC_PENDING = "pending"
MARAUTH_MODERATION_SYNC_LIFTING = "lifting"
MARAUTH_MODERATION_SYNC_SYNCED  = "synced"
MARAUTH_MODERATION_SYNC_LOCAL   = "local"

-- Column widths, mirrored here so a payload is refused with a count rather than silently truncated by the database.
MARAUTH_MODERATION_REASON_MAX = 500
MARAUTH_MODERATION_NAME_MAX   = 64

-- Opening the Records section and reading anybody's record. The section privilege every `records.*` handler re-checks.
MARAUTH_PRIV_RECORDS_VIEW = "admin.records.view"

-- One privilege per kind, so a trial moderator can be handed warnings and mutes without kicks, and a group can be denied any one of them. Lifting a restriction needs the privilege that issues it.
MARAUTH_PRIV_MODERATION_WARN = "admin.moderation.warn"
MARAUTH_PRIV_MODERATION_KICK = "admin.moderation.kick"
MARAUTH_PRIV_MODERATION_MUTE = "admin.moderation.mute"
MARAUTH_PRIV_MODERATION_GAG  = "admin.moderation.gag"
MARAUTH_PRIV_MODERATION_OOC  = "admin.moderation.ooc"
MARAUTH_PRIV_MODERATION_NOTE = "admin.moderation.note"

-- Striking a warning, kick or note off somebody's record. Held above the others because it rewrites history rather than adding to it.
MARAUTH_PRIV_MODERATION_REMOVE = "admin.moderation.remove"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_RECORDS_VIEW, {
        name        = "@admin.shared.privilege.records.name",
        description = "@admin.shared.privilege.records.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_WARN, {
        name        = "@admin.shared.privilege.moderation.warn.name",
        description = "@admin.shared.privilege.moderation.warn.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_KICK, {
        name        = "@admin.shared.privilege.moderation.kick.name",
        description = "@admin.shared.privilege.moderation.kick.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_MUTE, {
        name        = "@admin.shared.privilege.moderation.mute.name",
        description = "@admin.shared.privilege.moderation.mute.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_GAG, {
        name        = "@admin.shared.privilege.moderation.gag.name",
        description = "@admin.shared.privilege.moderation.gag.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_OOC, {
        name        = "@admin.shared.privilege.moderation.ooc.name",
        description = "@admin.shared.privilege.moderation.ooc.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_NOTE, {
        name        = "@admin.shared.privilege.moderation.note.name",
        description = "@admin.shared.privilege.moderation.note.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_MODERATION_REMOVE, {
        name        = "@admin.shared.privilege.moderation.remove.name",
        description = "@admin.shared.privilege.moderation.remove.description",
        category    = MARAUTH_PRIV_CATEGORY_COMMAND,
        minAccess   = MARAUTH_USERGROUP_ID_SUPERADMIN,
    })
end

--- Every sanction kind and how it behaves. `bRestriction` kinds stay in force until they lapse or are lifted, and `standing` names one while it holds; the rest are records of something that happened, which can only be struck off. `action` and `liftAction` are the phrase keys the staff feed's sentence is built from, for issuing and for lifting or striking: `{1}` is the staff member and `{2}` the player. `announce` is what the public chat line says after the player's name; a kind without one is never announced.
moderation.kinds = {
    [MARAUTH_MODERATION_KIND_WARN] = {
        name = "@admin.shared.moderation.kind.warn.name",
        tag = "@admin.shared.moderation.kind.warn.tag",
        color = MARAUTH_COLOR_WARNING,
        privilege = MARAUTH_PRIV_MODERATION_WARN,
        bNeedsReason = true,
        action = "admin.shared.moderation.describe.warn",
        announce = "@admin.shared.moderation.kind.warn.announce",
        liftAction = "admin.shared.moderation.describe.warn.lift",
        description = "@admin.shared.moderation.kind.warn.description",
        order = 1,
    },
    [MARAUTH_MODERATION_KIND_MUTE] = {
        name = "@admin.shared.moderation.kind.mute.name",
        tag = "@admin.shared.moderation.kind.mute.tag",
        standing = "@admin.shared.moderation.kind.mute.standing",
        color = MARAUTH_COLOR_INFO,
        privilege = MARAUTH_PRIV_MODERATION_MUTE,
        bRestriction = true,
        action = "admin.shared.moderation.describe.mute",
        announce = "@admin.shared.moderation.kind.mute.announce",
        liftAction = "admin.shared.moderation.describe.mute.lift",
        description = "@admin.shared.moderation.kind.mute.description",
        order = 2,
    },
    [MARAUTH_MODERATION_KIND_GAG] = {
        name = "@admin.shared.moderation.kind.gag.name",
        tag = "@admin.shared.moderation.kind.gag.tag",
        standing = "@admin.shared.moderation.kind.gag.standing",
        color = MARAUTH_COLOR_INFO,
        privilege = MARAUTH_PRIV_MODERATION_GAG,
        bRestriction = true,
        action = "admin.shared.moderation.describe.gag",
        announce = "@admin.shared.moderation.kind.gag.announce",
        liftAction = "admin.shared.moderation.describe.gag.lift",
        description = "@admin.shared.moderation.kind.gag.description",
        order = 3,
    },
    [MARAUTH_MODERATION_KIND_OOC] = {
        name = "@admin.shared.moderation.kind.ooc_timeout.name",
        tag = "@admin.shared.moderation.kind.ooc_timeout.tag",
        standing = "@admin.shared.moderation.kind.ooc_timeout.standing",
        color = MARAUTH_COLOR_WARNING,
        privilege = MARAUTH_PRIV_MODERATION_OOC,
        bRestriction = true,
        action = "admin.shared.moderation.describe.ooc_timeout",
        announce = "@admin.shared.moderation.kind.ooc_timeout.announce",
        liftAction = "admin.shared.moderation.describe.ooc_timeout.lift",
        description = "@admin.shared.moderation.kind.ooc_timeout.description",
        order = 4,
    },
    [MARAUTH_MODERATION_KIND_KICK] = {
        name = "@admin.shared.moderation.kind.kick.name",
        tag = "@admin.shared.moderation.kind.kick.tag",
        color = MARAUTH_COLOR_GRAY_LIGHT,
        privilege = MARAUTH_PRIV_MODERATION_KICK,
        bNeedsOnline = true,
        action = "admin.shared.moderation.describe.kick",
        announce = "@admin.shared.moderation.kind.kick.announce",
        liftAction = "admin.shared.moderation.describe.kick.lift",
        description = "@admin.shared.moderation.kind.kick.description",
        order = 5,
    },
    [MARAUTH_MODERATION_KIND_BAN] = {
        name = "@admin.shared.moderation.kind.ban.name",
        tag = "@admin.shared.moderation.kind.ban.tag",
        standing = "@admin.shared.moderation.kind.ban.standing",
        color = MARAUTH_COLOR_ERROR,
        privilege = MARAUTH_PRIV_BAN_ADD,
        liftPrivilege = MARAUTH_PRIV_BAN_REMOVE,
        bRestriction = true,
        bConfirm = true,
        action = "admin.shared.moderation.describe.ban",
        announce = "@admin.shared.moderation.kind.ban.announce",
        liftAction = "admin.shared.moderation.describe.ban.lift",
        description = "@admin.shared.moderation.kind.ban.description",
        order = 6,
    },
    [MARAUTH_MODERATION_KIND_NOTE] = {
        name = "@admin.shared.moderation.kind.note.name",
        tag = "@admin.shared.moderation.kind.note.tag",
        color = MARAUTH_COLOR_WHITE_50,
        privilege = MARAUTH_PRIV_MODERATION_NOTE,
        bNeedsReason = true,
        bPrivate = true,
        action = "admin.shared.moderation.describe.note",
        liftAction = "admin.shared.moderation.describe.note.lift",
        description = "@admin.shared.moderation.kind.note.description",
        order = 7,
    },
}

--- Looks up a kind's definition.
---@realm shared
---@param kind any
---@return table|nil def
function moderation:GetKind(kind)
    if ( !isstring(kind) ) then return nil end

    return self.kinds[kind]
end

--- Whether a string names a kind this addon understands.
---@realm shared
---@param kind any
---@return boolean bValid
function moderation:IsValidKind(kind)
    return self:GetKind(kind) != nil
end

--- Whether a kind stays in force until it lapses or is lifted.
---@realm shared
---@param kind string
---@return boolean bRestriction
function moderation:IsRestriction(kind)
    local def = self:GetKind(kind)

    return def != nil and def.bRestriction == true
end

--- Every kind, sorted the way the panel lists them.
---@realm shared
---@return table kinds Array of `{ id, def }`.
function moderation:GetKinds()
    local kinds = {}

    for id, def in pairs(self.kinds) do
        kinds[#kinds + 1] = { id = id, def = def }
    end

    table.sort(kinds, function(a, b) return a.def.order < b.def.order end)

    return kinds
end

--- The privilege a player needs to issue a kind.
---@realm shared
---@param kind string
---@return string|nil privilege
function moderation:GetIssuePrivilege(kind)
    local def = self:GetKind(kind)

    return def and def.privilege or nil
end

--- The privilege a player needs to lift a restriction, or to strike a record of a kind that is not one.
---@realm shared
---@param kind string
---@return string|nil privilege
function moderation:GetLiftPrivilege(kind)
    local def = self:GetKind(kind)
    if ( !def ) then return nil end
    if ( !def.bRestriction ) then return MARAUTH_PRIV_MODERATION_REMOVE end

    return def.liftPrivilege or def.privilege
end

--- Whether a player may issue a kind. Answers false for anyone not holding the Records section as well, since every way into these tools runs through it.
---@realm shared
---@param client Player
---@param kind string
---@return boolean bAllowed
function moderation:CanIssue(client, kind)
    if ( !IsValid(client) or !isfunction(client.HasPrivilege) ) then return false end

    local privilege = self:GetIssuePrivilege(kind)

    return privilege != nil and client:HasPrivilege(privilege)
end

--- Whether a player may lift a restriction of a kind, or strike a record of it.
---@realm shared
---@param client Player
---@param kind string
---@return boolean bAllowed
function moderation:CanLift(client, kind)
    if ( !IsValid(client) or !isfunction(client.HasPrivilege) ) then return false end

    local privilege = self:GetLiftPrivilege(kind)

    return privilege != nil and client:HasPrivilege(privilege)
end

--- Where a record stands. This is the single definition of "in force" both realms use: a restriction applies only while it has not been lifted and has not run out.
---@realm shared
---@param entry? table A record.
---@return string status One of the `MARAUTH_MODERATION_STATUS_*` values.
function moderation:GetStatus(entry)
    if ( !istable(entry) ) then return MARAUTH_MODERATION_STATUS_RECORDED end
    if ( entry.bVoided ) then return MARAUTH_MODERATION_STATUS_VOIDED end

    if ( ( tonumber(entry.removedAt) or 0 ) > 0 ) then
        return self:IsRestriction(entry.kind) and MARAUTH_MODERATION_STATUS_LIFTED or MARAUTH_MODERATION_STATUS_VOIDED
    end

    if ( !self:IsRestriction(entry.kind) ) then return MARAUTH_MODERATION_STATUS_RECORDED end

    return marauth.util:IsDeadlineLive(entry.expires) and MARAUTH_MODERATION_STATUS_ACTIVE or MARAUTH_MODERATION_STATUS_EXPIRED
end

--- Whether a record is a restriction still in force.
---@realm shared
---@param entry? table
---@return boolean bActive
function moderation:IsActive(entry)
    return self:GetStatus(entry) == MARAUTH_MODERATION_STATUS_ACTIVE
end

--- The tail a sanction's sentence ends with: " for 1h", " permanently", or nothing for a kind that has no duration.
---@realm shared
---@param kind string
---@param seconds? number
---@return string window
function moderation:FormatWindow(kind, seconds)
    if ( !self:IsRestriction(kind) ) then return "" end

    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    if ( seconds <= 0 ) then return marauth.language:Get("admin.shared.moderation.window.permanent") end

    return marauth.language:Get("admin.shared.moderation.window.timed", marauth.util:FormatDuration(seconds))
end

--- How long a restriction has left, or how long ago it ended, as a short phrase for rows and tooltips.
---@realm shared
---@param entry table A record.
---@return string phrase
function moderation:DescribeRemaining(entry)
    local status = self:GetStatus(entry)

    if ( status == MARAUTH_MODERATION_STATUS_LIFTED ) then return marauth.language:Get("admin.shared.moderation.remaining.lifted") end
    if ( status == MARAUTH_MODERATION_STATUS_VOIDED ) then return marauth.language:Get("admin.shared.moderation.remaining.struck") end
    if ( status == MARAUTH_MODERATION_STATUS_RECORDED ) then return "" end

    local expires = tonumber(entry.expires) or 0
    if ( expires <= 0 ) then return marauth.language:Get("admin.shared.moderation.remaining.permanent") end

    local remaining = expires - os.time()
    if ( remaining <= 0 ) then return marauth.language:Get("admin.shared.moderation.remaining.ended", marauth.util:FormatDuration(-remaining)) end

    return marauth.language:Get("admin.shared.moderation.remaining.ends", marauth.util:FormatDuration(remaining))
end

--- The staff feed's sentence for an action, e.g. "Riggs muted Bob for 1h: spamming.".
---@realm shared
---@param kind string
---@param actorName string
---@param targetName string
---@param seconds? number
---@param reason? string
---@param bLift? boolean Describe lifting the restriction rather than issuing it.
---@return string sentence
function moderation:Describe(kind, actorName, targetName, seconds, reason, bLift)
    local def = self:GetKind(kind)
    if ( !def ) then return marauth.language:Get("admin.shared.moderation.describe.unknown", tostring(actorName), tostring(targetName)) end

    local window = bLift and "" or self:FormatWindow(kind, seconds)
    local tail = marauth.language:Get("admin.shared.moderation.reason.none")

    if ( isstring(reason) and reason != "" ) then
        tail = marauth.language:Get("admin.shared.moderation.reason", reason)
    end

    return marauth.language:Get(bLift and def.liftAction or def.action, tostring(actorName), tostring(targetName), window, tail)
end

--- Bounds and cleans free text a staff member typed: control characters become spaces, the ends are trimmed, and the length is held to the column.
---@realm shared
---@param text any
---@param limit? number Defaults to `MARAUTH_MODERATION_REASON_MAX`.
---@return string text
function moderation:CleanText(text, limit)
    if ( !isstring(text) ) then return "" end

    local cleaned = string.gsub(text, "[%z\1-\31\127]", " ")

    return string.sub(string.Trim(cleaned), 1, limit or MARAUTH_MODERATION_REASON_MAX)
end

--- The sentence a staff member is answered with, e.g. "Muted Bob for 1h.".
---@realm shared
---@param kind string
---@param targetName string
---@param seconds? number
---@param bLift? boolean
---@return string sentence
function moderation:DescribeResult(kind, targetName, seconds, bLift)
    local def = self:GetKind(kind)
    if ( !def ) then return marauth.language:Pack("admin.shared.moderation.result.unknown", tostring(targetName)) end

    local base = "admin.shared.moderation.result." .. kind
    if ( bLift ) then return marauth.language:Pack(base .. ".lift", tostring(targetName)) end
    if ( !self:IsRestriction(kind) ) then return marauth.language:Pack(base, tostring(targetName)) end

    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    if ( seconds <= 0 ) then return marauth.language:Pack(base .. ".permanent", tostring(targetName)) end

    return marauth.language:Pack(base .. ".timed", tostring(targetName), marauth.util:FormatDuration(seconds))
end

--- Packs a table for the wire: SFS, then compressed, so a long record fits one message.
---@realm shared
---@param data table
---@return string packed
function moderation:Pack(data)
    return util.Compress(sfs.encode(data)) or ""
end

--- Unpacks what `Pack` produced, or nil for anything that does not decode.
---@realm shared
---@param packed any
---@return table|nil data
function moderation:Unpack(packed)
    if ( !isstring(packed) or packed == "" ) then return nil end

    local raw = util.Decompress(packed)
    if ( !isstring(raw) ) then return nil end

    local bDecoded, data = pcall(sfs.decode, raw)
    if ( !bDecoded or !istable(data) ) then return nil end

    return data
end
