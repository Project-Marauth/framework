--- Blacklist reads and the feature registry. Entries are held against a SteamID64, cached server-side in full and mirrored to each player for their own entries only, so a client can grey out a feature it is barred from without learning anything about anyone else.
---@realm shared

--- Registers a feature id that can be blacklisted. Purely descriptive: it gives the admin tooling a list to offer and `IsFeatureBlocked` something to validate against, while the system that owns the feature does the actual refusing.
---@realm shared
---@param id string Feature id (lower_snake_case, e.g. `"voice"`).
---@param name string Human-readable label.
---@return boolean success
function marauth.blacklist:RegisterFeature(id, name)
    if ( !isstring(id) or id == "" ) then return false end

    self.features[id] = {
        id   = id,
        name = isstring(name) and name or id,
    }

    return true
end

--- Every registered feature, sorted by id so the list is stable across boots.
---@realm shared
---@return table features Array of `{ id, name }`.
function marauth.blacklist:GetFeatures()
    local results = {}
    for _, feature in pairs(self.features) do
        results[#results + 1] = feature
    end

    table.sort(results, function(a, b) return a.id < b.id end)

    return results
end

--- Whether an entry is still in force. A zero expiry is permanent, which is the default a staff member gets by not typing a duration.
---@realm shared
---@param entry table|nil
---@return boolean bActive
function marauth.blacklist:IsEntryActive(entry)
    if ( !istable(entry) ) then return false end

    local expires = tonumber(entry.expires) or 0
    if ( expires <= 0 ) then return true end

    return expires > os.time()
end

--- Every active entry held against a player. On the server this reads the full cache; on the client it can only answer for the local player, whose own entries are mirrored to them, and returns nothing for anyone else.
---@realm shared
---@param client Player
---@return table entries
function marauth.blacklist:GetFor(client)
    if ( !IsValid(client) ) then return {} end

    local source = nil
    if ( SERVER ) then
        source = self.entries[client:SteamID64()]
    elseif ( client == LocalPlayer() ) then
        source = self.own
    end

    if ( !istable(source) ) then return {} end

    local results = {}
    for i = 1, #source do
        if ( self:IsEntryActive(source[i]) ) then
            results[#results + 1] = source[i]
        end
    end

    return results
end

--- Whether a player is barred from something. `scope` is one of the `MARAUTH_BLACKLIST_SCOPE_*` constants and `target` is the faction id, class id or feature id it applies to.
---@realm shared
---@param client Player
---@param scope string
---@param target string
---@return boolean bBlocked
---@return table|nil entry The entry that matched, for a reason message.
function marauth.blacklist:Is(client, scope, target)
    if ( !isstring(scope) or !isstring(target) or target == "" ) then return false end

    local entries = self:GetFor(client)
    for i = 1, #entries do
        local entry = entries[i]
        if ( entry.scope == scope and entry.target == target ) then return true, entry end
    end

    return false
end

--- Whether a player is barred from a registered feature. Sugar over `Is` for the systems that consult this from unrelated code (voice, chat, the toolgun) and should not have to know the scope constants.
---@realm shared
---@param client Player
---@param featureID string
---@return boolean bBlocked
---@return table|nil entry
function marauth.blacklist:IsFeatureBlocked(client, featureID)
    return self:Is(client, MARAUTH_BLACKLIST_SCOPE_FEATURE, featureID)
end
