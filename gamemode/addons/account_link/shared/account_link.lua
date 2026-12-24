---@class marauth.accountLink
--- Platform account link state, and the limits held against accounts without a linked Discord account. The state has three answers: true (linked), false (the platform says not linked) and nil (nothing has answered yet). An account nobody has answered for is treated as unlinked, so a player never gets more than an unlinked account does before the platform vouches for them.
---@realm shared
marauth.accountLink = marauth.accountLink or {}

local PLAYER = FindMetaTable("Player")

--- The address a player links at, read at call time so a schema override of the URL applies, or nil when none is configured.
---@realm shared
---@return string|nil url
local function getLinkURL()
    local url = MARAUTH_CONFIG_ACCOUNT_LINK_URL
    if ( !isstring(url) or url == "" ) then return nil end

    return url
end

--- The platform's answer for a player, or nil while nothing has answered. On the client this is known only for the local player, since the SyncVar is sent to its owner alone.
---@realm shared
---@param client Player
---@return boolean|nil bLinked
function marauth.accountLink:GetState(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    local state = client:GetSyncVar(MARAUTH_ACCOUNT_LINK_VAR, nil)
    if ( isbool(state) ) then return state end

    return nil
end

--- Whether the platform has said this player's account is linked to Discord.
---@realm shared
---@param client Player
---@return boolean bLinked
function marauth.accountLink:IsLinked(client)
    return self:GetState(client) == true
end

--- Whether the unlinked-account limits apply to a player. They do when the switch is on and the account is not known to be linked, unless the player is a bot, the listen-server host, or holds `MARAUTH_PRIV_UNLINKED_BYPASS`.
---@realm shared
---@param client Player
---@return boolean bRestricted
function marauth.accountLink:IsRestricted(client)
    if ( MARAUTH_CONFIG_UNLINKED_RESTRICTIONS != true ) then return false end
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end
    if ( client:IsBot() or client:IsListenServerHost() ) then return false end
    if ( self:IsLinked(client) ) then return false end
    if ( client:HasPrivilege(MARAUTH_PRIV_UNLINKED_BYPASS) ) then return false end

    return true
end

--- The character slot limit for an unlinked account, given the limit it would otherwise have. Never raises it.
---@realm shared
---@param base number The limit the player would otherwise get.
---@return number limit
function marauth.accountLink:GetCharacterLimit(base)
    local limit = math.floor(tonumber(MARAUTH_CONFIG_UNLINKED_CHARACTER_LIMIT) or base)

    return math.max(1, math.min(base, limit))
end

--- Whether the unlinked limit is lower than the configured base, which is what decides whether the messages mention slots at all.
---@realm shared
---@return boolean bLowers
function marauth.accountLink:LowersCharacterLimit()
    local base = math.floor(tonumber(MARAUTH_CONFIG_CHARACTER_LIMIT) or 1)

    return self:GetCharacterLimit(base) < base
end

--- The multiplier on a failed quiz's cooldown for an unlinked account, never below 1.
---@realm shared
---@return number scale
function marauth.accountLink:GetQuizCooldownScale()
    return math.max(1, tonumber(MARAUTH_CONFIG_UNLINKED_QUIZ_COOLDOWN_SCALE) or 1)
end

--- The sentence an unlinked player reads when their character slots are full.
---@realm shared
---@return string message
function marauth.accountLink:GetSlotsMessage()
    local base = math.floor(tonumber(MARAUTH_CONFIG_CHARACTER_LIMIT) or 1)
    local count = self:GetCharacterLimit(base)
    local url = getLinkURL()

    if ( url ) then
        return marauth.language:PackPlural("accountlink.slots.url", count, url)
    end

    return marauth.language:PackPlural("accountlink.slots.site", count)
end

--- The notice an unlinked player gets after joining, naming every limit that applies to them, or nil when none of them changes anything.
---@realm shared
---@return string|nil message
function marauth.accountLink:GetNoticeMessage()
    local bSlots = self:LowersCharacterLimit()
    local scale = self:GetQuizCooldownScale()
    local bQuiz = scale > 1

    if ( !bSlots and !bQuiz ) then return nil end

    local base = math.floor(tonumber(MARAUTH_CONFIG_CHARACTER_LIMIT) or 1)
    local count = self:GetCharacterLimit(base)
    local url = getLinkURL()
    local args = {}

    if ( bQuiz ) then
        args[#args + 1] = string.format("%g", scale)
    end

    if ( url ) then
        args[#args + 1] = url
    end

    local key
    if ( bSlots and bQuiz ) then
        key = url and "accountlink.notice.both.url" or "accountlink.notice.both.site"
    elseif ( bSlots ) then
        key = url and "accountlink.notice.slots.url" or "accountlink.notice.slots.site"
    else
        key = url and "accountlink.notice.quiz.url" or "accountlink.notice.quiz.site"
    end

    if ( bSlots ) then
        return marauth.language:PackPlural(key, count, unpack(args))
    end

    return marauth.language:Pack(key, unpack(args))
end

--- Whether the platform has said this player's account is linked to Discord. See `marauth.accountLink:IsLinked`.
---@realm shared
---@return boolean bLinked
function PLAYER:IsAccountLinked()
    return marauth.accountLink:IsLinked(self)
end
