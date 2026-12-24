--- Console and chat commands for the anti-cheat. Targets are taken as plain strings rather than `MARAUTH_TYPE.player`, because that type only resolves players who are currently connected and most of what these commands are for concerns accounts that are not.
---@realm shared

local anticheat = marauth.anticheat

--- Writes one line to whoever ran the command, whichever realm they ran it from.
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

marauth.command:Add("actoggle", {
    displayName = "@anticheat.command.actoggle.name",
    description = "@anticheat.command.actoggle.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_MANAGE,
    arguments   = {
        { name = "enabled", type = MARAUTH_TYPE.bool, optional = true },
    },
    OnRun = function(def, caller, enabled)
        if ( enabled == nil ) then
            enabled = !anticheat:IsEnforcing()
        end

        local bEnforcing = anticheat:SetEnforcing(enabled, caller)

        return bEnforcing and "@anticheat.enforce.on" or "@anticheat.enforce.off"
    end,
})

marauth.command:Add("acflags", {
    displayName = "@anticheat.command.acflags.name",
    description = "@anticheat.command.acflags.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_VIEW,
    bAllowConsole = true,
    OnRun = function(def, caller)
        local flags = anticheat:GetFlagList()
        if ( #flags == 0 ) then return "@anticheat.flags.none" end

        report(caller, "--- Anti-cheat flags (" .. #flags .. ") ---")

        for i = 1, #flags do
            local flag = flags[i]
            report(caller, string.format("%-14s %-20s %s", anticheat:GetFlagLabel(flag.kind), flag.steamID64, flag.reason))
        end

        return marauth.language:PackPlural("anticheat.flags.printed", #flags)
    end,
})

marauth.command:Add("acexempt", {
    displayName = "@anticheat.command.acexempt.name",
    description = "@anticheat.command.acexempt.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_MANAGE,
    arguments   = {
        { name = "target",  type = MARAUTH_TYPE.string },
        { name = "exempt",  type = MARAUTH_TYPE.bool, optional = true },
    },
    OnRun = function(def, caller, target, exempt)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("anticheat.resolve.failed", tostring(target))
        end

        if ( exempt == nil ) then
            exempt = !anticheat:GetAccount(steamID64).bExempt
        end

        anticheat:SetExempt(steamID64, exempt, caller)

        return marauth.language:Pack(exempt and "anticheat.exempt.on" or "anticheat.exempt.off", steamID64)
    end,
})

marauth.command:Add("aclink", {
    displayName = "@anticheat.command.aclink.name",
    description = "@anticheat.command.aclink.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_MANAGE,
    arguments   = {
        { name = "first",  type = MARAUTH_TYPE.string },
        { name = "second", type = MARAUTH_TYPE.string },
        { name = "reason", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, first, second, reason)
        local idA = marauth.util:ResolveSteamID64(first)
        local idB = marauth.util:ResolveSteamID64(second)

        if ( !idA or !idB ) then return "@anticheat.accounts.unreadable" end
        if ( !anticheat:Link(idA, idB, caller, reason) ) then return "@anticheat.link.failed" end

        return marauth.language:Pack("anticheat.link.done", idA, idB)
    end,
})

marauth.command:Add("acunlink", {
    displayName = "@anticheat.command.acunlink.name",
    description = "@anticheat.command.acunlink.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_MANAGE,
    arguments   = {
        { name = "first",  type = MARAUTH_TYPE.string },
        { name = "second", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, first, second)
        local idA = marauth.util:ResolveSteamID64(first)
        local idB = marauth.util:ResolveSteamID64(second)

        if ( !idA or !idB ) then return "@anticheat.accounts.unreadable" end
        if ( !anticheat:Unlink(idA, idB) ) then return "@anticheat.unlink.none" end

        return marauth.language:Pack("anticheat.unlink.done", idA, idB)
    end,
})

marauth.command:Add("accheck", {
    displayName = "@anticheat.command.accheck.name",
    description = "@anticheat.command.accheck.description",
    category    = "@anticheat.command.category",
    privilege   = MARAUTH_PRIV_ANTICHEAT_VIEW,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("anticheat.resolve.failed", tostring(target))
        end

        local account = anticheat:GetAccount(steamID64)

        report(caller, "--- " .. steamID64 .. " ---")
        report(caller, "Risk score:     " .. account.riskScore)
        report(caller, "Exempt:         " .. tostring(account.bExempt))
        report(caller, "Shared machine: " .. tostring(account.bSharedMachine))
        report(caller, "Licence owner:  " .. ( account.ownerID64 != "" and account.ownerID64 or "not family shared" ))
        report(caller, "Proxy addresses seen: " .. table.Count(account.vpnAddresses))

        anticheat:GetDevices(steamID64, function(nonces)
            report(caller, "Machines on record: " .. #nonces)
        end)

        return marauth.language:Pack("anticheat.account.printed", steamID64)
    end,
})
