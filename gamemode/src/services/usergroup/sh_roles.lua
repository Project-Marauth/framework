--- Role privileges: gating which factions and classes an account may take.
---
--- Only roles that ask to be gated get a privilege. A citizen faction should stay open to everyone, so the opt-in is explicit: set `FACTION.privilege = true` (or a string to name it yourself), or give a `CLASS.whitelistId`. Everything else resolves as freely available, exactly as before.
---@realm shared

--- The privilege id for a faction or class. Deterministic rather than stored, so a role and its privilege can never drift apart.
---@realm shared
---@param kind string Either `"faction"` or `"class"`.
---@param roleID string The role's registry id.
---@return string privilegeID
function marauth.usergroup:RolePrivilege(kind, roleID)
    local prefix = kind == "class" and MARAUTH_PRIV_PREFIX_CLASS or MARAUTH_PRIV_PREFIX_FACTION

    return prefix .. tostring(roleID)
end

--- Whether a role definition wants to be privilege-gated, and under which privilege.
---@realm shared
---@param kind string Either `"faction"` or `"class"`.
---@param definition table Faction or class definition.
---@return string|nil privilegeID Nil when the role is open to everyone.
function marauth.usergroup:GetRolePrivilege(kind, definition)
    if ( !istable(definition) ) then return nil end

    if ( isstring(definition.privilege) and definition.privilege != "" ) then return definition.privilege end
    if ( isstring(definition.whitelistId) and definition.whitelistId != "" ) then return self:RolePrivilege(kind, definition.whitelistId) end
    if ( definition.privilege == true ) then return self:RolePrivilege(kind, definition.id or definition.uniqueID or definition.index) end

    return nil
end

--- Whether a player may take a role. Open roles always pass, so this is safe to call unconditionally on any join path.
---@realm shared
---@param client Player
---@param kind string Either `"faction"` or `"class"`.
---@param definition table Faction or class definition.
---@return boolean bAllowed
function marauth.usergroup:CanUseRole(client, kind, definition)
    local privilegeID = self:GetRolePrivilege(kind, definition)
    if ( !privilegeID ) then return true end

    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return client:HasPrivilege(privilegeID)
end

--- Registers a privilege for every gated faction and class the schema declared. Runs on `OnSchemaLoaded`, by which point both registries are populated.
---@realm shared
function marauth.usergroup:RegisterRolePrivileges()
    local registries = {
        { kind = "faction", registry = marauth.faction, label = "@usergroup.role.faction", word = "@usergroup.role.faction.word" },
        { kind = "class",   registry = marauth.class,   label = "@usergroup.role.class", word = "@usergroup.role.class.word" },
    }

    for i = 1, #registries do
        local entry = registries[i]
        if ( !istable(entry.registry) or !isfunction(entry.registry.GetAll) ) then continue end

        local definitions = entry.registry:GetAll()
        if ( !istable(definitions) ) then continue end

        for _, definition in pairs(definitions) do
            local privilegeID = self:GetRolePrivilege(entry.kind, definition)
            if ( !privilegeID ) then continue end

            self:RegisterPrivilege(privilegeID, {
                name        = marauth.language:Pack("usergroup.role.name", entry.label, definition.name or definition.id or privilegeID),
                description = marauth.language:Pack("usergroup.role.description", definition.name or definition.id or "@usergroup.role.fallback", entry.word),
                category    = MARAUTH_PRIV_CATEGORY_ROLES,
            })
        end
    end
end

hook.Add("OnSchemaLoaded", "marauth.usergroup.roles", function()
    marauth.usergroup:RegisterRolePrivileges()
end)
