--- Admin commands for role whitelists and blacklists. Deliberately not named `whitelist` / `unwhitelist`: the access gate already owns those aliases for the server connect roster, and the two systems answer completely different questions.
---@realm shared

-- Resolves the target's character and refuses with a sentence the caller can read. Immunity is not re-checked here: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolveTarget(caller, target)
    if ( !IsValid(target) ) then return nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, marauth.language:Pack("admin.commands.common.no_character") end

    return character
end

-- Lists every whitelist id a registered role declares, so a mistyped id reports what was actually on offer.
local function ListKnown()
    local ids = {}
    for id in pairs(marauth.whitelist:GetKnown()) do
        ids[#ids + 1] = id
    end

    if ( #ids == 0 ) then return "@admin.commands.whitelist.none" end

    table.sort(ids)

    return table.concat(ids, ", ")
end

-- Resolves a blacklist scope and validates the target id against the registry that scope names, so a sanction can never point at a faction, class or feature that does not exist.
local function ResolveScope(scope, target)
    scope = string.lower(string.Trim(tostring(scope)))

    if ( scope == MARAUTH_BLACKLIST_SCOPE_FACTION ) then
        local faction = marauth.faction:Get(target)
        if ( !istable(faction) ) then return nil, nil, marauth.language:Pack("admin.commands.blacklist.faction_missing", target) end

        return scope, faction.id, nil, faction.name or faction.id
    end

    if ( scope == MARAUTH_BLACKLIST_SCOPE_CLASS ) then
        local class = marauth.class:Get(target)
        if ( !istable(class) ) then return nil, nil, marauth.language:Pack("admin.commands.blacklist.class_missing", target) end

        return scope, class.id, nil, class.name or class.id
    end

    if ( scope == MARAUTH_BLACKLIST_SCOPE_FEATURE ) then
        local feature = marauth.blacklist.features[target]
        if ( !istable(feature) ) then return nil, nil, marauth.language:Pack("admin.commands.blacklist.feature_missing", target) end

        return scope, feature.id, nil, feature.name
    end

    return nil, nil, marauth.language:Pack("admin.commands.blacklist.scope")
end

-- ---------------------------------------------------------------------------
-- /grantwhitelist
-- ---------------------------------------------------------------------------
marauth.command:Add("grantwhitelist", {
    displayName     = "@admin.commands.grantwhitelist.name",
    description     = "@admin.commands.grantwhitelist.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",    type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.whitelist", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, whitelist)
        local character, failure = ResolveTarget(caller, target)
        if ( !character ) then return failure end

        local bSuccess, reason = marauth.whitelist:Grant(character, whitelist, caller)
        if ( !bSuccess ) then
            if ( reason == MARAUTH_WHITELIST_FAIL_UNKNOWN_ID ) then
                return marauth.language:Pack("admin.commands.grantwhitelist.unknown", tostring(whitelist), ListKnown())
            end

            if ( reason == MARAUTH_WHITELIST_FAIL_ALREADY ) then
                return marauth.language:Pack("admin.commands.grantwhitelist.already", character:GetName())
            end

            return marauth.language:Pack("admin.commands.grantwhitelist.failed", tostring(reason))
        end

        target:Notify(marauth.language:Pack("admin.commands.grantwhitelist.notify", whitelist), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.grantwhitelist.set", whitelist, character:GetName()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /revokewhitelist
-- ---------------------------------------------------------------------------
marauth.command:Add("revokewhitelist", {
    displayName = "@admin.commands.revokewhitelist.name",
    description = "@admin.commands.revokewhitelist.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",    type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.whitelist", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, whitelist)
        local character, failure = ResolveTarget(caller, target)
        if ( !character ) then return failure end

        local bSuccess, reason = marauth.whitelist:Revoke(character, whitelist, caller)
        if ( !bSuccess ) then
            if ( reason == MARAUTH_WHITELIST_FAIL_NOT_HELD ) then
                return marauth.language:Pack("admin.commands.revokewhitelist.missing", character:GetName())
            end

            return marauth.language:Pack("admin.commands.revokewhitelist.failed", tostring(reason))
        end

        return marauth.language:Pack("admin.commands.revokewhitelist.set", whitelist, character:GetName()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /whitelists
-- ---------------------------------------------------------------------------
marauth.command:Add("whitelists", {
    displayName = "@admin.commands.whitelists.name",
    description = "@admin.commands.whitelists.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local character = target:GetCharacter()
        if ( !istable(character) ) then return marauth.language:Pack("admin.commands.common.no_character") end

        local held = marauth.whitelist:GetAll(character)
        if ( #held == 0 ) then return marauth.language:Pack("admin.commands.whitelists.none", character:GetName()) end

        return marauth.language:Pack("admin.commands.whitelists.holds", character:GetName(), table.concat(held, ", "))
    end,
})

-- ---------------------------------------------------------------------------
-- /blacklist
-- ---------------------------------------------------------------------------
marauth.command:Add("blacklist", {
    displayName = "@admin.commands.blacklist.name",
    description = "@admin.commands.blacklist.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",   type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.scope",    type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.id",       type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.duration", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.reason",   type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, scope, id, duration, reason)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local resolvedScope, resolvedID, failure, label = ResolveScope(scope, string.Trim(tostring(id)))
        if ( !resolvedScope ) then return failure end

        local seconds = marauth.admin.access:ParseDuration(duration)
        if ( !seconds ) then return marauth.language:Pack("admin.commands.blacklist.duration", tostring(duration)) end

        local bSuccess, entryOrReason = marauth.blacklist:Add(target:SteamID64(), resolvedScope, resolvedID, seconds, reason, caller)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.blacklist.failed", tostring(entryOrReason)) end

        if ( seconds > 0 ) then
            return marauth.language:Pack("admin.commands.blacklist.timed", target:Nick(), resolvedScope, label, marauth.admin.access:FormatDuration(seconds)), true
        end

        return marauth.language:Pack("admin.commands.blacklist.permanent", target:Nick(), resolvedScope, label), true
    end,
})

-- ---------------------------------------------------------------------------
-- /unblacklist
-- ---------------------------------------------------------------------------
marauth.command:Add("unblacklist", {
    displayName = "@admin.commands.unblacklist.name",
    description = "@admin.commands.unblacklist.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.scope",  type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.id",     type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, scope, id)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local resolvedScope, resolvedID, failure, label = ResolveScope(scope, string.Trim(tostring(id)))
        if ( !resolvedScope ) then return failure end

        if ( !marauth.blacklist:Remove(target:SteamID64(), resolvedScope, resolvedID, caller) ) then
            return marauth.language:Pack("admin.commands.unblacklist.none", target:Nick())
        end

        return marauth.language:Pack("admin.commands.unblacklist.set", target:Nick(), resolvedScope, label)
    end,
})

-- ---------------------------------------------------------------------------
-- /blacklists
-- ---------------------------------------------------------------------------
marauth.command:Add("blacklists", {
    displayName = "@admin.commands.blacklists.name",
    description = "@admin.commands.blacklists.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        local entries = marauth.blacklist:GetAll(target:SteamID64())
        if ( #entries == 0 ) then return marauth.language:Pack("admin.commands.blacklists.none", target:Nick()) end

        local lines = { marauth.language:Pack("admin.commands.blacklists.header", target:Nick()) }
        for i = 1, #entries do
            local entry = entries[i]
            local window = entry.expires > 0 and os.date("%Y-%m-%d %H:%M", entry.expires) or "@admin.commands.common.permanent"
            local key = marauth.blacklist:IsEntryActive(entry) and "admin.commands.blacklists.entry" or "admin.commands.blacklists.expired"
            if ( entry.reason != "" ) then key = key .. ".reason" end

            lines[#lines + 1] = marauth.language:Pack(key, entry.scope, entry.target, window, entry.reason)
        end

        for i = 1, #lines do lines[i] = marauth.language:Translate(lines[i]) end

        return table.concat(lines, "\n")
    end,
})
