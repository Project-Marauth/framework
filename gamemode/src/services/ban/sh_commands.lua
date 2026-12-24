--- Console and chat commands for the ban service. Targets are taken as plain strings rather than `MARAUTH_TYPE.player`, because that type only resolves players who are currently connected and most of what a ban list is for is people who are not.
---@realm shared

local ban = marauth.ban

--- Writes one line to whoever ran the command, whichever realm they ran it from. `banlist` can produce far more output than a chat line can carry, so the detail goes to the console and the return value stays a one-line summary.
---@realm server
---@param caller Player|nil The command caller, or nil for the server console.
---@param line string
local function report(caller, line)
    if ( IsValid(caller) ) then
        caller:PrintMessage(HUD_PRINTCONSOLE, line)
        return
    end

    marauth.util:Print(line)
end

--- Resolves the target/duration argument pair every ban command takes.
---@realm server
---@param target string Raw target argument.
---@param duration? string Raw duration argument.
---@return string|nil steamID64
---@return number|nil seconds
---@return string|nil error Populated when either value failed to resolve.
---@return string|nil name Display name, when the target resolved through a connected player.
local function resolveTarget(target, duration)
    local steamID64, name = marauth.util:ResolveSteamID64(target)
    if ( !steamID64 ) then
        return nil, nil, marauth.language:Pack("ban.target.unresolved", target)
    end

    local seconds = marauth.util:ParseDuration(duration)
    if ( !seconds ) then
        return nil, nil, marauth.language:Pack("ban.duration.invalid", duration)
    end

    return steamID64, seconds, nil, name
end

--- Formats the reply a successful account or address ban sends back, naming the window it runs for.
---@realm server
---@param target string The banned target.
---@param seconds number
---@return string reply
local function describeBan(target, seconds)
    if ( seconds > 0 ) then
        return marauth.language:Pack("ban.banned.timed", target, marauth.util:FormatDuration(seconds))
    end

    return marauth.language:Pack("ban.banned.permanent", target)
end

marauth.command:Add("ban", {
    displayName = "@ban.command.ban.name",
    description = "@ban.command.ban.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_ADD,
    arguments   = {
        { name = "target",   type = MARAUTH_TYPE.string },
        { name = "duration", type = MARAUTH_TYPE.string, optional = true },
        { name = "reason",   type = MARAUTH_TYPE.text,   optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        local steamID64, seconds, err, name = resolveTarget(target, duration)
        if ( err ) then return err end

        local bSuccess, result = ban:Ban(MARAUTH_BAN_KIND_STEAMID, steamID64, seconds, reason, caller, { name = name })
        if ( !bSuccess ) then return isstring(result) and result or "@ban.store.failed" end

        return describeBan(steamID64, seconds)
    end,
})

marauth.command:Add("banip", {
    displayName = "@ban.command.banip.name",
    description = "@ban.command.banip.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_ADD,
    arguments   = {
        { name = "address",  type = MARAUTH_TYPE.string },
        { name = "duration", type = MARAUTH_TYPE.string, optional = true },
        { name = "reason",   type = MARAUTH_TYPE.text,   optional = true },
    },
    OnRun = function(def, caller, address, duration, reason)
        local seconds = marauth.util:ParseDuration(duration)
        if ( !seconds ) then
            return marauth.language:Pack("ban.duration.invalid", duration)
        end

        local bSuccess, result = ban:Ban(MARAUTH_BAN_KIND_IP, address, seconds, reason, caller)
        if ( !bSuccess ) then return isstring(result) and result or "@ban.store.failed" end

        return describeBan(result.target, seconds)
    end,
})

marauth.command:Add("unban", {
    displayName = "@ban.command.unban.name",
    description = "@ban.command.unban.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_REMOVE,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("ban.resolve.failed", target)
        end

        if ( ban:Unban(MARAUTH_BAN_KIND_STEAMID, steamID64, caller) == 0 ) then
            return marauth.language:Pack("ban.unban.none", steamID64)
        end

        return marauth.language:Pack("ban.unban.done", steamID64)
    end,
})

marauth.command:Add("unbanip", {
    displayName = "@ban.command.unbanip.name",
    description = "@ban.command.unbanip.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_REMOVE,
    arguments   = {
        { name = "address", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, address)
        if ( ban:Unban(MARAUTH_BAN_KIND_IP, address, caller) == 0 ) then
            return marauth.language:Pack("ban.unban.none", tostring(address))
        end

        return marauth.language:Pack("ban.unban.done", tostring(address))
    end,
})

marauth.command:Add("unbanbysource", {
    displayName = "@ban.command.unbanbysource.name",
    description = "@ban.command.unbanbysource.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_BULK,
    arguments   = {
        { name = "source", type = MARAUTH_TYPE.string },
        { name = "within", type = MARAUTH_TYPE.string, optional = true },
    },
    OnRun = function(def, caller, source, within)
        local seconds = marauth.util:ParseDuration(within)
        if ( !seconds ) then
            return marauth.language:Pack("ban.window.invalid", within)
        end

        local since = seconds > 0 and ( os.time() - seconds ) or 0
        local removed = ban:UnbanBySource(source, since, caller)
        if ( removed == 0 ) then return marauth.language:Pack("ban.source.none", source) end

        return marauth.language:Pack("ban.source.lifted", removed, source)
    end,
})

marauth.command:Add("bancheck", {
    displayName = "@ban.command.bancheck.name",
    description = "@ban.command.bancheck.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_ADD,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("ban.resolve.failed", target)
        end

        return ban:DescribeAllowance(MARAUTH_BAN_KIND_STEAMID, steamID64)
    end,
})

marauth.command:Add("banlist", {
    displayName = "@ban.command.banlist.name",
    description = "@ban.command.banlist.description",
    category    = "@ban.category.bans",
    privilege   = MARAUTH_PRIV_BAN_ADD,
    bAllowConsole = true,
    OnRun = function(def, caller)
        local entries = ban:GetActive()
        if ( #entries == 0 ) then return "@ban.list.empty" end

        report(caller, marauth.language:Get("ban.list.header", #entries))

        local untilWord = marauth.language:Get("ban.list.until")
        local byWord = marauth.language:Get("ban.list.by")

        for i = 1, #entries do
            local entry = entries[i]
            report(caller, string.format("%-10s %-20s %s %-17s %s %-20s [%s] %s",
                entry.kind, entry.target, untilWord, ban:FormatExpiry(entry), byWord, ban:GetStaffName(entry), entry.source, entry.reason))
        end

        return marauth.language:Pack("ban.list.printed", #entries)
    end,
})
