--- Console and chat commands for usergroups. Targets are plain strings rather than `MARAUTH_TYPE.player`, because that type only resolves connected players and half the point of the system is being able to rank someone who is not online.
---
--- Named to sort last in this directory on purpose: the include sweep runs files alphabetically, and `marauth.command:Add` registers a privilege for each command as it goes, so this has to run after `sh_privileges.lua` has defined the registry it registers into.
---@realm shared

--- Writes one line to whoever ran the command, whichever realm they ran it from. Listings can be far longer than a chat line carries, so detail goes to the console and the return value stays a one-line summary.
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

--- The caller's immunity. Console and the top tier outrank everyone: the console is what keeps a locked-out server recoverable from RCON, and the top tier is meant to manage anything, its own group included.
---@realm server
---@param caller Player|nil
---@return number immunity
local function callerImmunity(caller)
    if ( !IsValid(caller) ) then return math.huge end

    local group = caller:GetUsergroupData()
    if ( istable(group) and group:IsOwner() ) then return math.huge end

    return caller:GetImmunity()
end

marauth.command:Add("setgroup", {
    displayName = "@usergroup.command.setgroup.name",
    description = "@usergroup.command.setgroup.description",
    aliases     = { "setrank", "setusergroup" },
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_ASSIGN_USERGROUPS,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.string },
        { name = "group",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, groupID)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("usergroup.resolve.failed", target)
        end

        local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(groupID) or "")
        if ( !istable(group) ) then
            return marauth.language:Pack("usergroup.group.missing", groupID)
        end

        if ( !marauth.usergroup:CanActorManage(caller, group) ) then
            return "@usergroup.assign.ceiling"
        end

        local client = player.GetBySteamID64(steamID64)
        if ( IsValid(client) and IsValid(caller) and !caller:CanTarget(client) ) then
            return marauth.language:Pack("usergroup.target.outranks", client:Nick())
        end

        local bPermitted, permitReason = marauth.usergroup:CheckAssignable(caller, steamID64, group.uniqueID)
        if ( !bPermitted ) then return permitReason end

        local bSuccess, reason = marauth.usergroup:Assign(steamID64, group.uniqueID, caller)
        if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.assign.failed" end

        return marauth.language:Pack("usergroup.assign.done", IsValid(client) and client:Nick() or steamID64, group.uniqueID)
    end,
})

marauth.command:Add("getgroup", {
    displayName = "@usergroup.command.getgroup.name",
    description = "@usergroup.command.getgroup.description",
    aliases     = { "getrank" },
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_ASSIGN_USERGROUPS,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target)
        local steamID64 = marauth.util:ResolveSteamID64(target)
        if ( !steamID64 ) then
            return marauth.language:Pack("usergroup.resolve.failed", target)
        end

        local client = player.GetBySteamID64(steamID64)
        if ( IsValid(client) ) then
            local group = client:GetUsergroupData()
            return marauth.language:Pack("usergroup.getgroup.online", client:Nick(), client:GetUserGroup(), istable(group) and group:GetImmunity() or 0)
        end

        marauth.usergroup:FetchStored(steamID64, function(groupID)
            report(caller, marauth.language:Get("usergroup.getgroup.offline", steamID64, groupID))
        end)

        return marauth.language:Pack("usergroup.getgroup.lookup", steamID64)
    end,
})

marauth.command:Add("groupadd", {
    displayName = "@usergroup.command.groupadd.name",
    description = "@usergroup.command.groupadd.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "id",       type = MARAUTH_TYPE.string },
        { name = "name",     type = MARAUTH_TYPE.string, optional = true },
        { name = "inherits", type = MARAUTH_TYPE.string, optional = true },
        { name = "immunity", type = MARAUTH_TYPE.number, optional = true, min = 0, max = 100 },
    },
    OnRun = function(def, caller, uniqueID, name, inherits, immunity)
        immunity = math.Clamp(math.floor(tonumber(immunity) or 0), 0, 100)
        if ( immunity >= callerImmunity(caller) ) then
            return "@usergroup.create.ceiling"
        end

        local parent = marauth.usergroup:Get(marauth.usergroup:SanitizeID(inherits or MARAUTH_USERGROUP_ID_USER) or "")
        if ( istable(parent) and !marauth.usergroup:CanActorManage(caller, parent) ) then
            return "@usergroup.create.parent"
        end

        local bSuccess, result = marauth.usergroup:Create(uniqueID, name or uniqueID, inherits or MARAUTH_USERGROUP_ID_USER, immunity, caller)
        if ( !bSuccess ) then return isstring(result) and result or "@usergroup.create.failed" end

        return marauth.language:Pack("usergroup.create.done", result.uniqueID, result.inherits, result.immunity)
    end,
})

marauth.command:Add("groupremove", {
    displayName = "@usergroup.command.groupremove.name",
    description = "@usergroup.command.groupremove.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "id", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID)
        local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(uniqueID) or "")
        if ( !istable(group) ) then return "@usergroup.group.none" end

        if ( !marauth.usergroup:CanActorManage(caller, group) ) then
            return "@usergroup.delete.ceiling"
        end

        local bSuccess, reason = marauth.usergroup:Delete(group.uniqueID, caller)
        if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.delete.failed" end

        return marauth.language:Pack("usergroup.delete.done", group.uniqueID)
    end,
})

marauth.command:Add("groupreset", {
    displayName = "@usergroup.command.groupreset.name",
    description = "@usergroup.command.groupreset.description",
    aliases     = { "resetgroups" },
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "confirm", type = MARAUTH_TYPE.string, optional = true },
    },
    OnRun = function(def, caller, confirm)
        if ( !isstring(confirm) or string.lower(string.Trim(confirm)) != "confirm" ) then
            return "@usergroup.reset.confirm"
        end

        for _, group in pairs(marauth.usergroup:GetAll()) do
            if ( marauth.usergroup:CanActorManage(caller, group) ) then continue end

            return marauth.language:Pack("usergroup.reset.outranks", group.uniqueID)
        end

        local bSuccess, result = marauth.usergroup:ResetAll(caller)
        if ( !bSuccess ) then return isstring(result) and result or "@usergroup.reset.failed" end

        return marauth.language:Pack("usergroup.reset.done", result)
    end,
})

marauth.command:Add("grouplist", {
    displayName = "@usergroup.command.grouplist.name",
    description = "@usergroup.command.grouplist.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_ASSIGN_USERGROUPS,
    OnRun = function(def, caller)
        local groups = marauth.usergroup:GetSorted()

        report(caller, marauth.language:Get("usergroup.list.header"))

        for i = 1, #groups do
            local group = groups[i]
            report(caller, string.format("%-22s %-24s %s %-10s %s %-4d %s %s%s", group.uniqueID, group.name, marauth.language:Get("usergroup.list.tier"), group:GetTier(), marauth.language:Get("usergroup.list.immunity"), group:GetImmunity(), marauth.language:Get("usergroup.list.inherits"), group.inherits != "" and group.inherits or "-", group.bProtected and ( "  " .. marauth.language:Get("usergroup.list.protected") ) or ""))
        end

        report(caller, marauth.language:Get("usergroup.list.footer", #groups))

        return marauth.language:Pack("usergroup.list.printed", #groups)
    end,
})

marauth.command:Add("privilegelist", {
    displayName = "@usergroup.command.privilegelist.name",
    description = "@usergroup.command.privilegelist.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_ASSIGN_USERGROUPS,
    arguments   = {
        { name = "filter", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, filter)
        local privileges = marauth.usergroup:GetPrivileges(true)
        local needle = isstring(filter) and string.lower(string.Trim(filter)) or ""
        local shown = 0

        report(caller, marauth.language:Get("usergroup.privilegelist.header"))

        for i = 1, #privileges do
            local privilege = privileges[i]
            local category = marauth.language:Translate(marauth.usergroup:GetPrivilegeCategory(privilege))
            local name = marauth.language:Translate(privilege.name)
            if ( needle != "" and !string.find(string.lower(privilege.id .. " " .. name .. " " .. category), needle, 1, true) ) then continue end

            report(caller, string.format("%-20s %-40s %-11s %s", category, privilege.id, privilege.minAccess, name))
            shown = shown + 1
        end

        report(caller, marauth.language:Get("usergroup.privilegelist.footer", shown, #privileges))

        return marauth.language:Pack("usergroup.privilegelist.printed", shown)
    end,
})

marauth.command:Add("privilegeaudit", {
    displayName = "@usergroup.command.privilegeaudit.name",
    description = "@usergroup.command.privilegeaudit.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_ASSIGN_USERGROUPS,
    arguments   = {
        { name = "filter", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, filter)
        local privileges = marauth.usergroup:GetPrivileges(true)
        local needle = isstring(filter) and string.lower(string.Trim(filter)) or ""
        local shown, ownerOnly = 0, 0
        local lastCategory = nil

        report(caller, marauth.language:Get("usergroup.audit.header", MARAUTH_CONFIG_USERGROUP_STRICT == true and "@usergroup.audit.strict" or ""))

        for i = 1, #privileges do
            local privilege = privileges[i]
            if ( privilege.minAccess == MARAUTH_USERGROUP_ID_USER ) then continue end

            local category = marauth.language:Translate(marauth.usergroup:GetPrivilegeCategory(privilege))
            local name = marauth.language:Translate(privilege.name)
            if ( needle != "" and !string.find(string.lower(privilege.id .. " " .. name .. " " .. category), needle, 1, true) ) then continue end

            if ( category != lastCategory ) then
                report(caller, marauth.language:Get("usergroup.audit.category", category))
                lastCategory = category
            end

            local holders = marauth.usergroup:GetHolders(privilege.id)
            local names = {}

            for j = 1, math.min(#holders, 4) do
                names[j] = holders[j].name
            end

            if ( #holders > 4 ) then
                names[#names + 1] = marauth.language:Get("usergroup.audit.more", #holders - 4)
            end

            if ( #holders == 0 ) then
                ownerOnly = ownerOnly + 1
            end

            report(caller, string.format("  %-40s %s", privilege.id, #holders == 0 and marauth.language:Get("usergroup.audit.toponly") or table.concat(names, ", ")))
            shown = shown + 1
        end

        report(caller, marauth.language:Get("usergroup.audit.footer", shown, ownerOnly))

        return marauth.language:Pack("usergroup.audit.printed", shown)
    end,
})

marauth.command:Add("grouptier", {
    displayName = "@usergroup.command.grouptier.name",
    description = "@usergroup.command.grouptier.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group", type = MARAUTH_TYPE.string },
        { name = "tier",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID, tier)
        local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(uniqueID) or "")
        if ( !istable(group) ) then return "@usergroup.group.none" end

        tier = string.lower(string.Trim(tostring(tier or "")))
        if ( !marauth.usergroup:IsValidTier(tier) ) then return "@usergroup.tier.invalid" end

        if ( !marauth.usergroup:CanActorManage(caller, group) ) then
            return "@usergroup.edit.ceiling"
        end

        if ( IsValid(caller) ) then
            local actorGroup = caller:GetUsergroupData()
            local bOwner = istable(actorGroup) and actorGroup:IsOwner()

            if ( !bOwner and ( tier == MARAUTH_USERGROUP_ID_SUPERADMIN or !istable(actorGroup) or marauth.usergroup:CompareTiers(tier, actorGroup:GetTier()) > 0 ) ) then
                return "@usergroup.tier.ceiling"
            end
        end

        local bSuccess, reason = marauth.usergroup:Edit(group.uniqueID, { tier = tier }, caller)
        if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.edit.failed" end

        return marauth.language:Pack("usergroup.tier.set", group.uniqueID, "@usergroup.tier." .. tier)
    end,
})

marauth.command:Add("groupresetconfig", {
    displayName = "@usergroup.command.groupresetconfig.name",
    description = "@usergroup.command.groupresetconfig.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID)
        local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(uniqueID) or "")
        if ( !istable(group) ) then return "@usergroup.group.none" end

        local changes = marauth.usergroup:BuildConfigChanges(group.uniqueID)
        if ( !changes ) then return marauth.language:Pack("usergroup.config.missing", group.uniqueID) end

        local ceiling = callerImmunity(caller)
        if ( !marauth.usergroup:CanActorManage(caller, group) or changes.immunity >= ceiling ) then
            return "@usergroup.reset.config.ceiling"
        end

        local bSuccess, reason = marauth.usergroup:ResetToConfig(group.uniqueID, caller)
        if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.reset.config.failed" end

        return marauth.language:Pack("usergroup.reset.config.done", group.uniqueID)
    end,
})

--- Shared body for the three set-editing commands, which differ only in which set they touch.
---@realm server
---@param caller Player|nil
---@param uniqueID string Group id.
---@param privilegeID string Privilege or wildcard.
---@param mode string One of `allow`, `deny`, `clear`.
---@return string message
local function editSet(caller, uniqueID, privilegeID, mode)
    local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(uniqueID) or "")
    if ( !istable(group) ) then return "@usergroup.group.none" end

    if ( !marauth.usergroup:CanActorManage(caller, group) ) then
        return "@usergroup.edit.ceiling"
    end

    if ( !isstring(privilegeID) or privilegeID == "" ) then return "@usergroup.set.name" end

    if ( !marauth.usergroup:IsValidPrivilege(privilegeID) ) then
        return marauth.language:Pack("usergroup.set.unknown", privilegeID)
    end

    if ( mode == "allow" and IsValid(caller) and !caller:HasPrivilege(privilegeID) ) then
        return "@usergroup.set.grant"
    end

    local allow = table.Copy(group.allow)
    local deny = table.Copy(group.deny)

    allow[privilegeID] = nil
    deny[privilegeID] = nil

    if ( mode == "allow" ) then allow[privilegeID] = true end
    if ( mode == "deny" ) then deny[privilegeID] = true end

    local bSuccess, reason = marauth.usergroup:Edit(group.uniqueID, { allow = allow, deny = deny }, caller)
    if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.edit.failed" end

    if ( mode == "clear" ) then
        return marauth.language:Pack("usergroup.set.cleared", privilegeID, group.uniqueID)
    end

    return marauth.language:Pack(mode == "allow" and "usergroup.set.granted" or "usergroup.set.denied", privilegeID, group.uniqueID)
end

marauth.command:Add("groupallow", {
    displayName = "@usergroup.command.groupallow.name",
    description = "@usergroup.command.groupallow.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group",     type = MARAUTH_TYPE.string },
        { name = "privilege", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID, privilegeID)
        return editSet(caller, uniqueID, privilegeID, "allow")
    end,
})

marauth.command:Add("groupdeny", {
    displayName = "@usergroup.command.groupdeny.name",
    description = "@usergroup.command.groupdeny.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group",     type = MARAUTH_TYPE.string },
        { name = "privilege", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID, privilegeID)
        return editSet(caller, uniqueID, privilegeID, "deny")
    end,
})

marauth.command:Add("groupclear", {
    displayName = "@usergroup.command.groupclear.name",
    description = "@usergroup.command.groupclear.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group",     type = MARAUTH_TYPE.string },
        { name = "privilege", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, uniqueID, privilegeID)
        return editSet(caller, uniqueID, privilegeID, "clear")
    end,
})

marauth.command:Add("groupimmunity", {
    displayName = "@usergroup.command.groupimmunity.name",
    description = "@usergroup.command.groupimmunity.description",
    category    = "@usergroup.command.category",
    privilege   = MARAUTH_PRIV_MANAGE_USERGROUPS,
    arguments   = {
        { name = "group", type = MARAUTH_TYPE.string },
        { name = "value", type = MARAUTH_TYPE.number, min = 0, max = 100 },
    },
    OnRun = function(def, caller, uniqueID, value)
        local group = marauth.usergroup:Get(marauth.usergroup:SanitizeID(uniqueID) or "")
        if ( !istable(group) ) then return "@usergroup.group.none" end

        local immunity = math.Clamp(math.floor(tonumber(value) or 0), 0, 100)
        local ceiling = callerImmunity(caller)

        if ( !marauth.usergroup:CanActorManage(caller, group) or immunity >= ceiling ) then
            return "@usergroup.immunity.ceiling"
        end

        local bSuccess, reason = marauth.usergroup:Edit(group.uniqueID, { immunity = immunity }, caller)
        if ( !bSuccess ) then return isstring(reason) and reason or "@usergroup.edit.failed" end

        return marauth.language:Pack("usergroup.immunity.set", group.uniqueID, immunity)
    end,
})
