--- Whitelist reads and the id registry. Grants are per character and live in `character.data` under the `MARAUTH_DATA_WHITELIST_PREFIX` keys; the mutators are server-only and live in `sv_whitelist.lua`.
---@realm shared

--- Whether the whitelist gate is enforced at all. Read at call time rather than cached, so flipping `MARAUTH_CONFIG_WHITELIST_ENABLED` takes effect live. With it off every role reads as open, which is the correct state for a schema that has not authored its gates yet.
---@realm shared
---@return boolean bEnabled
function marauth.whitelist:IsEnabled()
    return MARAUTH_CONFIG_WHITELIST_ENABLED == true
end

--- The whitelist id a role demands, or nil when it is open to everyone. Matches the field `marauth.usergroup:GetRolePrivilege` reads, so a role never has to declare its gate twice.
---@realm shared
---@param definition table Faction or class definition.
---@return string|nil whitelistID
function marauth.whitelist:GetRequired(definition)
    if ( !istable(definition) ) then return nil end

    local whitelistID = definition.whitelistId
    if ( !isstring(whitelistID) or whitelistID == "" ) then return nil end

    return whitelistID
end

--- Whether a character holds a whitelist. Two routes count: a grant on the character itself, and the account-wide `role.<kind>.<id>` privilege the usergroup layer already mints for every gated role. The privilege route is what a permanent staff or event group uses; the grant is what an exam or an admin hands to one character.
---@realm shared
---@param character CHARACTER
---@param whitelistID string
---@param kind? string `"class"` (default) or `"faction"`, deciding which privilege prefix the fallback checks.
---@return boolean bHas
function marauth.whitelist:Has(character, whitelistID, kind)
    if ( !isstring(whitelistID) or whitelistID == "" ) then return false end
    if ( !istable(character) ) then return false end

    if ( character:GetStoredSyncVar(MARAUTH_DATA_WHITELIST_PREFIX .. whitelistID, false) == true ) then return true end

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return false end

    return client:HasPrivilege(marauth.usergroup:RolePrivilege(kind or "class", whitelistID))
end

--- Whether a character may take a role, considering only the whitelist gate. An open role always passes, and so does every role while the gate is switched off, so this is safe to call unconditionally on any join path.
---@realm shared
---@param character CHARACTER
---@param kind string `"faction"` or `"class"`.
---@param definition table Faction or class definition.
---@return boolean bAllowed
---@return string|nil whitelistID The id that was missing, when denied.
function marauth.whitelist:CanUseRole(character, kind, definition)
    local whitelistID = self:GetRequired(definition)
    if ( !whitelistID ) then return true end
    if ( !self:IsEnabled() ) then return true end

    if ( self:Has(character, whitelistID, kind) ) then return true end

    return false, whitelistID
end

--- Every whitelist id a character holds through a grant. Privilege-backed access is deliberately absent: this answers "what was granted to this character", which is what an admin panel lists and a revoke acts on.
---@realm shared
---@param character CHARACTER
---@return table ids Array of whitelist ids.
function marauth.whitelist:GetAll(character)
    local results = {}
    if ( !istable(character) or !istable(character.data) ) then return results end

    local prefix = MARAUTH_DATA_WHITELIST_PREFIX
    local length = string.len(prefix)

    for key, value in pairs(character.data) do
        if ( value != true ) then continue end
        if ( string.sub(key, 1, length) != prefix ) then continue end

        results[#results + 1] = string.sub(key, length + 1)
    end

    table.sort(results)

    return results
end

--- The registered roles behind every known whitelist id, as `{ id, kind, roleID, name }`. This is what validates a grant and what an admin dropdown lists, so an id that no role declares can never be handed out.
---@realm shared
---@return table known
function marauth.whitelist:GetKnown()
    return self.known
end

--- Whether an id is declared by some registered role.
---@realm shared
---@param whitelistID string
---@return boolean bValid
function marauth.whitelist:IsValidID(whitelistID)
    if ( !isstring(whitelistID) ) then return false end

    return istable(self.known[whitelistID])
end

--- Rebuilds the id registry from the faction and class registries. Runs on schema load, by which point both are populated, and mirrors how `marauth.usergroup:RegisterRolePrivileges` discovers the same roles.
---@realm shared
function marauth.whitelist:RebuildKnown()
    self.known = {}

    local registries = {
        { kind = "faction", registry = marauth.faction },
        { kind = "class",   registry = marauth.class },
    }

    for i = 1, #registries do
        local entry = registries[i]
        if ( !istable(entry.registry) or !isfunction(entry.registry.GetAll) ) then continue end

        local definitions = entry.registry:GetAll()
        if ( !istable(definitions) ) then continue end

        for _, definition in pairs(definitions) do
            local whitelistID = self:GetRequired(definition)
            if ( !whitelistID ) then continue end

            self.known[whitelistID] = {
                id     = whitelistID,
                kind   = entry.kind,
                roleID = definition.id,
                name   = definition.name or definition.id,
            }
        end
    end
end

hook.Add("OnSchemaLoaded", "marauth.whitelist.known", function()
    marauth.whitelist:RebuildKnown()
end)
