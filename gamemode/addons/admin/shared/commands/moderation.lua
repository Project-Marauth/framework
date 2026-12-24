--- Chat and console commands for the moderation tools. Targets are plain strings rather than `MARAUTH_TYPE.player`, because a mute, a gag, an OOC timeout, a warning or a note can all be issued against somebody who is not connected; immunity is checked by `marauth.admin.moderation:Issue` for online and offline targets alike. Bans keep the ban service's own `ban` and `unban` commands.
---
--- Every command here sets `bNoActivity`, because the moderation service writes its own line in the staff feed whichever way an action was taken.
---@realm shared

local moderation = marauth.admin.moderation

--- Resolves a target argument into an account: any SteamID spelling, a profile link, or the name of somebody connected.
---@realm server
---@param target string
---@return string|nil steamID64
---@return string|nil name
---@return string|nil error
local function resolveTarget(target)
    if ( istable(marauth.admin.access) and isfunction(marauth.admin.access.NormalizeInput) ) then
        local steamID64 = marauth.admin.access:NormalizeInput(target)
        if ( marauth.util:IsSteamID64(steamID64) ) then
            local online = player.GetBySteamID64(steamID64)

            return steamID64, IsValid(online) and online:SteamName() or moderation:GetKnownName(steamID64)
        end
    end

    local steamID64 = marauth.util:ResolveSteamID64(target)
    if ( !steamID64 ) then
        return nil, nil, marauth.language:Pack("admin.commands.moderation.not_found", tostring(target))
    end

    local online = player.GetBySteamID64(steamID64)

    return steamID64, IsValid(online) and online:SteamName() or moderation:GetKnownName(steamID64)
end

--- Tells a caller how an action that answered later went.
---@realm server
---@param caller Player|nil
---@param bSuccess boolean
---@param message string
local function replyLater(caller, bSuccess, message)
    if ( IsValid(caller) ) then
        caller:Notify(message, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR, 7)
        return
    end

    marauth.util:Print(marauth.language:Translate(message))
end

--- Runs the issuing half every sanction command shares.
---@realm server
---@param kind string
---@param caller Player|nil
---@param target string
---@param duration? string
---@param reason? string
---@return string feedback
local function issue(kind, caller, target, duration, reason)
    local steamID64, name, err = resolveTarget(target)
    if ( err ) then return err end

    local seconds = 0
    if ( moderation:IsRestriction(kind) ) then
        seconds = marauth.util:ParseDuration(duration)
        if ( !seconds ) then
            return marauth.language:Pack("admin.commands.moderation.duration", tostring(duration))
        end
    end

    local bSuccess, result = moderation:Issue(kind, steamID64, seconds, reason, caller, { name = name })
    if ( !bSuccess ) then return isstring(result) and result or marauth.language:Pack("admin.commands.moderation.refused") end

    return moderation:DescribeResult(kind, name or steamID64, seconds)
end

--- Runs the lifting half the restriction commands share. Lifting a restriction the website issued waits on the website, so the answer can arrive after the command has returned.
---@realm server
---@param kind string
---@param caller Player|nil
---@param target string
---@param reason? string
---@return string|nil feedback
local function lift(kind, caller, target, reason)
    local steamID64, _, err = resolveTarget(target)
    if ( err ) then return err end

    local feedback = nil
    local bReturned = false

    moderation:LiftKind(steamID64, kind, caller, reason, function(bSuccess, message)
        if ( bReturned ) then
            replyLater(caller, bSuccess, message)
            return
        end

        feedback = message
    end)

    bReturned = true

    return feedback
end

marauth.command:Add("warn", {
    displayName = "@admin.commands.warn.name",
    description = "@admin.commands.warn.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_WARN,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, reason)
        return issue(MARAUTH_MODERATION_KIND_WARN, caller, target, nil, reason)
    end,
})

marauth.command:Add("kick", {
    displayName = "@admin.commands.kick.name",
    description = "@admin.commands.kick.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_KICK,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, reason)
        return issue(MARAUTH_MODERATION_KIND_KICK, caller, target, nil, reason)
    end,
})

marauth.command:Add("mute", {
    displayName = "@admin.commands.mute.name",
    description = "@admin.commands.mute.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_MUTE,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        return issue(MARAUTH_MODERATION_KIND_MUTE, caller, target, duration, reason)
    end,
})

marauth.command:Add("unmute", {
    displayName = "@admin.commands.unmute.name",
    description = "@admin.commands.unmute.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_MUTE,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, reason)
        return lift(MARAUTH_MODERATION_KIND_MUTE, caller, target, reason)
    end,
})

marauth.command:Add("gag", {
    displayName = "@admin.commands.gag.name",
    description = "@admin.commands.gag.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_GAG,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        return issue(MARAUTH_MODERATION_KIND_GAG, caller, target, duration, reason)
    end,
})

marauth.command:Add("ungag", {
    displayName = "@admin.commands.ungag.name",
    description = "@admin.commands.ungag.description",
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_GAG,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, reason)
        return lift(MARAUTH_MODERATION_KIND_GAG, caller, target, reason)
    end,
})

marauth.command:Add("ooctimeout", {
    displayName = "@admin.commands.ooctimeout.name",
    description = "@admin.commands.ooctimeout.description",
    aliases     = { "oocban", "ooctime" },
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_OOC,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, duration, reason)
        return issue(MARAUTH_MODERATION_KIND_OOC, caller, target, duration, reason)
    end,
})

marauth.command:Add("unooctimeout", {
    displayName = "@admin.commands.unooctimeout.name",
    description = "@admin.commands.unooctimeout.description",
    aliases     = { "unoocban" },
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_OOC,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, reason)
        return lift(MARAUTH_MODERATION_KIND_OOC, caller, target, reason)
    end,
})

marauth.command:Add("note", {
    displayName = "@admin.commands.note.name",
    description = "@admin.commands.note.description",
    aliases     = { "addnote" },
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_MODERATION_NOTE,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.note",   type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, note)
        return issue(MARAUTH_MODERATION_KIND_NOTE, caller, target, nil, note)
    end,
})

marauth.command:Add("records", {
    displayName = "@admin.commands.records.name",
    description = "@admin.commands.records.description",
    aliases     = { "profile", "lookup" },
    category    = "@admin.shared.category.moderation",
    privilege   = MARAUTH_PRIV_RECORDS_VIEW,
    bAllowConsole = false,
    bIgnoreImmunity = true,
    bNoActivity = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.string, optional = true },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.records.menu") end

        local steamID64 = ""
        if ( isstring(target) and target != "" ) then
            local resolved, _, err = resolveTarget(target)
            if ( err ) then return err end

            steamID64 = resolved
        end

        net.Start("marauth.records.open")
            net.WriteString(steamID64)
        net.Send(caller)
    end,
})
