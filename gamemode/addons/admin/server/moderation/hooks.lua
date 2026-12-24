--- Where moderation meets the rest of the framework: chat lines and private messages checked against mutes and OOC timeouts, voice checked against gags, bans mirrored into the records, and the cache loaded and swept. Every body here delegates to a named method on `marauth.admin.moderation`.
---@realm server

local moderation = marauth.admin.moderation

--- Seconds between two "you are muted" reminders to one player, so holding Enter does not bury them in notifications.
local REMINDER_INTERVAL = 4

--- How each restriction is put to the player it holds, as phrase keys.
local REMINDERS = {
    [MARAUTH_MODERATION_KIND_MUTE] = "admin.server.moderation.reminder.mute",
    [MARAUTH_MODERATION_KIND_GAG]  = "admin.server.moderation.reminder.gag",
    [MARAUTH_MODERATION_KIND_OOC]  = "admin.server.moderation.reminder.ooc",
}

moderation.reminders = moderation.reminders or {}

--- Tells a restricted player why their message went nowhere, at most once every few seconds.
---@realm server
---@param client Player
---@param entry table The restriction holding them.
function moderation:Remind(client, entry)
    local key = client:SteamID64() .. ":" .. entry.kind
    if ( ( self.reminders[key] or 0 ) > RealTime() ) then return end

    self.reminders[key] = RealTime() + REMINDER_INTERVAL

    local base = "@" .. ( REMINDERS[entry.kind] or "admin.server.moderation.reminder.other" )
    local bReason = entry.reason != ""

    if ( ( tonumber(entry.expires) or 0 ) <= 0 ) then
        return client:Notify(marauth.language:Pack(bReason and "admin.server.moderation.reminder.permanent.reason" or "admin.server.moderation.reminder.permanent", base, entry.reason), MARAUTH_TYPE_WARNING, 6)
    end

    local remaining = math.max(0, tonumber(entry.expires) - os.time())
    client:Notify(marauth.language:Pack(bReason and "admin.server.moderation.reminder.timed.reason" or "admin.server.moderation.reminder.timed", base, marauth.util:FormatDuration(remaining), entry.reason), MARAUTH_TYPE_WARNING, 6)
end

--- Whether a chat class counts as out of character, for OOC timeouts.
---@realm server
---@param uniqueID string
---@return boolean bOOC
function moderation:IsOutOfCharacter(uniqueID)
    local class = marauth.chat:GetClass(uniqueID)

    return istable(class) and class.bOutOfCharacter == true
end

--- Refuses chat from a muted player, and OOC from one timed out of it. Staff channels stay open, so a staff member can still be reached.
---@realm server
---@param speaker Player
---@param uniqueID string
---@return boolean|nil bAllowed
function moderation:CanPlayerSendMessage(speaker, uniqueID)
    if ( !IsValid(speaker) or !speaker:IsPlayer() ) then return end

    local class = marauth.chat:GetClass(uniqueID)
    if ( istable(class) and class.bAdminOnly ) then return end

    local steamID64 = speaker:SteamID64()

    local mute = self:GetRestriction(steamID64, MARAUTH_MODERATION_KIND_MUTE)
    if ( mute ) then
        self:Remind(speaker, mute)
        return false
    end

    if ( !self:IsOutOfCharacter(uniqueID) ) then return end

    local timeout = self:GetRestriction(steamID64, MARAUTH_MODERATION_KIND_OOC)
    if ( timeout ) then
        self:Remind(speaker, timeout)
        return false
    end
end

--- Refuses the private messaging commands to a muted player, since they reach their recipient without passing through chat.
---@realm server
---@param caller Player
---@param def table Command definition.
---@return boolean|nil bAllowed
---@return string|nil reason
function moderation:CanPlayerRunCommand(caller, def)
    if ( !IsValid(caller) or !caller:IsPlayer() or !istable(def) ) then return end

    local blocked = istable(MARAUTH_CONFIG_MODERATION_MUTED_COMMANDS) and MARAUTH_CONFIG_MODERATION_MUTED_COMMANDS or {}
    if ( !blocked[def.name] ) then return end

    local mute = self:GetRestriction(caller:SteamID64(), MARAUTH_MODERATION_KIND_MUTE)
    if ( !mute ) then return end

    if ( ( tonumber(mute.expires) or 0 ) <= 0 ) then
        return false, marauth.language:Pack("admin.server.moderation.reminder.muted.permanent")
    end

    return false, marauth.language:Pack("admin.server.moderation.reminder.muted.timed", marauth.util:FormatDuration(math.max(0, tonumber(mute.expires) - os.time())))
end

--- Brings a joining player's own state, and any warnings they missed, up to date once they can see them.
---@realm server
---@param client Player
function moderation:OnPlayerReady(client)
    if ( !IsValid(client) or client:IsBot() ) then return end

    self:RememberName(client:SteamID64(), client:SteamName())
    self:SendState(client)

    client:CreateTimer("moderation.warnings", 6, 1, function(target)
        moderation:DeliverPendingWarnings(target)
    end)
end

hook.Add("CanPlayerSendMessage", "marauth.admin.moderation.chat", function(speaker, uniqueID)
    return moderation:CanPlayerSendMessage(speaker, uniqueID)
end)

hook.Add("CanPlayerTransmitVoice", "marauth.admin.moderation.voice", function(talker)
    if ( !IsValid(talker) or !moderation:HasRestriction(talker:SteamID64(), MARAUTH_MODERATION_KIND_GAG) ) then return end

    return false
end)

hook.Add("CanPlayerRunCommand", "marauth.admin.moderation.commands", function(caller, def)
    return moderation:CanPlayerRunCommand(caller, def)
end)

hook.Add("PlayerReady", "marauth.admin.moderation.ready", function(client)
    moderation:OnPlayerReady(client)
end)

hook.Add("PlayerDisconnected", "marauth.admin.moderation.disconnected", function(client)
    if ( !IsValid(client) ) then return end

    moderation:RememberName(client:SteamID64(), client:SteamName())
end)

hook.Add("OnBanIssued", "marauth.admin.moderation.ban", function(entry, staff)
    moderation:MirrorBan(entry, staff)
end)

hook.Add("OnBanLifted", "marauth.admin.moderation.unban", function(entry, staff)
    if ( !istable(entry) or entry.kind != MARAUTH_BAN_KIND_STEAMID or !marauth.util:IsSteamID64(entry.steamID64) ) then return end

    moderation:LiftBanMirrors(entry.steamID64, staff, "Ban lifted")
end)

hook.Add("OnDatabaseTablesReady", "marauth.admin.moderation.hydrate", function()
    moderation:Hydrate()

    timer.Create("marauth.admin.moderation.sweep", math.max(5, tonumber(MARAUTH_CONFIG_MODERATION_SWEEP_INTERVAL) or 15), 0, function()
        moderation:Sweep()
    end)
end)

timer.Create("marauth.admin.moderation.platform", 2, 0, function()
    moderation:CheckPlatform()
end)
