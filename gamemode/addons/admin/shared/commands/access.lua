--- Console and chat commands for the access gate. Targets are taken as plain strings rather than `MARAUTH_TYPE.player`, because that type only resolves players who are currently connected and the whole point of a whitelist is adding people before they ever join.
---@realm shared

local access = marauth.admin.access

--- Writes one line to whoever ran the command, whichever realm they ran it from. `accesslist` can produce far more output than a chat line can carry, so the detail goes to the console and the return value stays a one-line summary.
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

--- Resolves the shared target/duration/reason argument trio the add and deny commands both take.
---@realm server
---@param target string Raw target argument.
---@param duration? string Raw duration argument.
---@return string|nil steamID64
---@return number|nil seconds
---@return string|nil error Populated when either value failed to resolve.
local function resolveTarget(target, duration)
    local steamID64, name = access:ResolveSteamID64(target)
    if ( !steamID64 ) then
        return nil, nil, marauth.language:Pack("admin.commands.access.resolve", tostring(target))
    end

    local seconds = access:ParseDuration(duration)
    if ( !seconds ) then
        return nil, nil, marauth.language:Pack("admin.commands.access.duration", tostring(duration))
    end

    return steamID64, seconds, nil, name
end

marauth.command:Add("accessadd", {
    displayName = "@admin.commands.accessadd.name",
    description = "@admin.commands.accessadd.description",
    aliases     = { "whitelist" },
    category    = "@admin.shared.category.access",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string, optional = true },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text,   optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        local steamID64, seconds, err, name = resolveTarget(target, duration)
        if ( err ) then return err end

        if ( !access:Grant(steamID64, seconds, reason, caller, name) ) then
            return marauth.language:Pack("admin.commands.access.store_failed")
        end

        if ( seconds > 0 ) then
            return marauth.language:Pack("admin.commands.accessadd.timed", steamID64, access:FormatDuration(seconds))
        end

        return marauth.language:Pack("admin.commands.accessadd.permanent", steamID64)
    end,
})

marauth.command:Add("accessdeny", {
    displayName = "@admin.commands.accessdeny.name",
    description = "@admin.commands.accessdeny.description",
    aliases     = { "blacklist" },
    category    = "@admin.shared.category.access",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string, optional = true },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text,   optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        local steamID64, seconds, err, name = resolveTarget(target, duration)
        if ( err ) then return err end

        if ( !access:Deny(steamID64, seconds, reason, caller, name) ) then
            return marauth.language:Pack("admin.commands.access.store_failed")
        end

        if ( seconds > 0 ) then
            return marauth.language:Pack("admin.commands.accessdeny.timed", steamID64, access:FormatDuration(seconds))
        end

        return marauth.language:Pack("admin.commands.accessdeny.permanent", steamID64)
    end,
})

marauth.command:Add("accessremove", {
    displayName = "@admin.commands.accessremove.name",
    description = "@admin.commands.accessremove.description",
    aliases     = { "unwhitelist" },
    category    = "@admin.shared.category.access",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = access:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("admin.commands.common.resolve_steamid", tostring(target))
        end

        local removed = access:Revoke(steamID64, nil, caller)
        if ( removed == 0 ) then
            if ( access:IsPlaytester(steamID64) ) then
                return marauth.language:Pack("admin.commands.accessremove.playtester")
            end

            return marauth.language:Pack("admin.commands.accessremove.none", steamID64)
        end

        local key = access:IsPlaytester(steamID64) and "admin.commands.accessremove.removed_playtester" or "admin.commands.accessremove.removed"

        return marauth.language:PackPlural(key, removed, steamID64)
    end,
})

marauth.command:Add("accesslist", {
    displayName = "@admin.commands.accesslist.name",
    description = "@admin.commands.accesslist.description",
    category    = "@admin.shared.category.access",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.filter", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, filter)
        local roster = access:GetRoster()
        local needle = isstring(filter) and string.lower(string.Trim(filter)) or ""
        local shown = 0

        report(caller, marauth.language:Get("admin.commands.accesslist.header", marauth.language:Get(access:IsEnforcing() and "admin.commands.accesslist.on" or "admin.commands.accesslist.off")))

        for i = 1, #roster do
            local entry = roster[i]
            local haystack = string.lower(entry.steamID64 .. " " .. entry.name .. " " .. entry.reason)

            if ( needle != "" and !string.find(haystack, needle, 1, true) ) then continue end

            local state = access:IsEntryActive(entry) and string.upper(entry.type) or marauth.language:Get("admin.commands.access.expired")
            report(caller, marauth.language:Get("admin.commands.accesslist.row", string.format("%-8s", state), entry.steamID64, string.format("%-24s", entry.name != "" and entry.name or "-"), access:FormatExpiry(entry), entry.addedBy, entry.reason))

            shown = shown + 1
        end

        report(caller, marauth.language:GetPlural("admin.commands.accesslist.total", #roster, shown))

        return marauth.language:GetPlural("admin.commands.accesslist.listed", shown)
    end,
})

marauth.command:Add("accesscheck", {
    displayName = "@admin.commands.accesscheck.name",
    description = "@admin.commands.accesscheck.description",
    category    = "@admin.shared.category.access",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = access:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("admin.commands.common.resolve_steamid", tostring(target))
        end

        local bAllowed, reason, entry = access:Evaluate(steamID64)
        if ( bAllowed ) then
            return marauth.language:Pack("admin.commands.accesscheck.allowed", steamID64, access:DescribeAllowance(steamID64))
        end

        return marauth.language:Pack("admin.commands.accesscheck.rejected", steamID64, tostring(reason), access:GetMessage(reason, entry))
    end,
})

marauth.command:Add("accesstoggle", {
    displayName = "@admin.commands.accesstoggle.name",
    description = "@admin.commands.accesstoggle.description",
    category    = "@admin.shared.category.access",
    bSuperAdminOnly = true,
    arguments   = {
        { name = "@admin.commands.arg.state", type = MARAUTH_TYPE.bool, optional = true },
    },
    OnRun = function(def, caller, state)
        local bEnforce = state
        if ( bEnforce == nil ) then
            bEnforce = !access:IsEnforcing()
        end

        local bEnforcing, kicked = access:SetEnforcing(bEnforce, caller)

        local base = bEnforcing and "admin.commands.accesstoggle.closed" or "admin.commands.accesstoggle.open"
        if ( kicked > 0 ) then
            return marauth.language:Pack(base .. "_kicked." .. ( kicked == 1 and "one" or "other" ), kicked)
        end

        return marauth.language:Pack(base)
    end,
})

if ( SERVER ) then
    -- Chat commands only reach the server through a player, so the server console and RCON could not manage the roster at all. Each access command is also a real console command that runs through `marauth.command:Run`, which keeps privilege checks for players and lets the console through as the recovery path.
    local CONSOLE_COMMANDS = { "accessadd", "accessdeny", "accessremove", "accesslist", "accesscheck", "accesstoggle" }

    --- Runs one access command from a console line and writes the outcome back to whoever typed it.
    ---@realm server
    ---@param caller Player|nil The player whose console ran it, or nil for the server console and RCON.
    ---@param name string Command name.
    ---@param rawArgs string Raw argument string as the engine received it.
    local function runFromConsole(caller, name, rawArgs)
        local bSuccess, result = marauth.command:Run(caller, name, rawArgs or "")
        if ( result == nil ) then return end

        local text = marauth.language:Translate(tostring(result))
        if ( !bSuccess ) then
            text = name .. ": " .. text
        end

        local lines = string.Explode("\n", text)
        for i = 1, #lines do
            report(caller, lines[i])
        end
    end

    for i = 1, #CONSOLE_COMMANDS do
        local name = CONSOLE_COMMANDS[i]
        local def = marauth.command.registry[name]
        local help = istable(def) and marauth.language:Translate(def.description) or nil

        concommand.Add(name, function(caller, _, _, rawArgs)
            runFromConsole(caller, name, rawArgs)
        end, nil, help)
    end
end
