--- Server half of the usergroup system: the table, hydration, the first-boot seed, group CRUD, and assignment for both online and offline players.
---
--- Assignment deliberately has no table of its own. `players.userGroup` already exists, is already refreshed on join, and is already mirrored live by `marauth.player:PersistUserGroup`, so an offline promotion is one UPDATE on a column the rest of the framework already trusts.
---@realm server

local usergroup = marauth.usergroup

marauth.database.tables.usergroups = marauth.database.tables.usergroups or {
    key = "usergroups",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"uniqueID",  "VARCHAR(32) NOT NULL"},
        {"name",      "VARCHAR(64)"},
        {"inherits",  "VARCHAR(32) NOT NULL DEFAULT 'user'"},
        {"immunity",  "INT NOT NULL DEFAULT 0"},
        {"createdAt", "INT UNSIGNED"},
        -- JSON blob: color {r,g,b}, tag, allow{}, deny{}, limits{}, tools{allow,deny}, bProtected.
        {"data",      "TEXT"},
    },
}

usergroup.bReady = usergroup.bReady or false

--- Packs the variable-shaped half of a group into the `data` column.
---@realm server
---@param group table
---@return string json
local function encodeGroupData(group)
    local color = group:GetColor()

    return marauth.util:EncodeJSON({
        color      = { color.r, color.g, color.b },
        tag        = group.tag,
        tier       = group.tier,
        allow      = group.allow,
        deny       = group.deny,
        limits     = group.limits,
        tools      = group.tools,
        bProtected = group.bProtected,
    })
end

--- Turns a raw database row into a registered group.
---@realm server
---@param row table
---@return table|nil group
local function registerRow(row)
    if ( !istable(row) ) then return nil end

    local data = marauth.util:DecodeJSON(row.data, {})

    return usergroup:Register({
        id         = tonumber(row.id) or 0,
        uniqueID   = row.uniqueID,
        name       = row.name,
        inherits   = row.inherits,
        immunity   = tonumber(row.immunity) or 0,
        createdAt  = tonumber(row.createdAt) or 0,
        color      = data.color,
        tag        = data.tag,
        tier       = data.tier,
        allow      = data.allow,
        deny       = data.deny,
        limits     = data.limits,
        tools      = data.tools,
        bProtected = data.bProtected,
    })
end

-- ---------------------------------------------------------------------------
-- Hydration and seeding
-- ---------------------------------------------------------------------------

--- Loads every group into memory, seeding the default hierarchy when the table is empty, then rebuilds the legacy view and pushes the registry to everyone.
---@realm server
function usergroup:Hydrate()
    self.stored = {}

    local query = marauth.mysql:Select(marauth.database:Table("usergroups"))
    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[usergroup] failed to load groups: " .. tostring(result))
            return
        end

        local count = 0
        if ( istable(result) ) then
            for i = 1, #result do
                if ( registerRow(result[i]) ) then count = count + 1 end
            end
        end

        if ( count == 0 ) then
            self:Seed()
            return
        end

        self:EnsureBaseGroups()

        self:Finalize(count)
    end)

    query:Execute()
end

--- Writes the configured default hierarchy on a server booting with an empty table, then re-enters hydration through `Finalize`.
---@realm server
function usergroup:Seed()
    marauth.util:Print("[usergroup] no groups on record, seeding the default hierarchy.")

    self:Finalize(self:WriteDefaults())
end

--- Registers and inserts every entry in the configured default hierarchy. Shared by the first-boot seed and by `ResetAll`; clearing whatever was there first is the caller's job, because the two differ only in what they expect to already exist.
---@realm server
---@return number count Groups written.
function usergroup:WriteDefaults()
    local written = 0

    for uniqueID, seed in pairs(MARAUTH_CONFIG_USERGROUPS_DEFAULT) do
        local group = self:Register({
            uniqueID   = uniqueID,
            name       = seed.name,
            inherits   = seed.inherits,
            immunity   = seed.immunity,
            createdAt  = os.time(),
            color      = seed.color,
            tag        = seed.tag,
            tier       = seed.tier,
            allow      = table.Copy(seed.allow or {}),
            deny       = table.Copy(seed.deny or {}),
            limits     = table.Copy(seed.limits or {}),
            tools      = table.Copy(seed.tools or {}),
            bProtected = seed.bProtected != false,
        })

        if ( istable(group) ) then
            self:Insert(group)
            written = written + 1
        end
    end

    return written
end

--- Drops every group and rewrites the configured default hierarchy, discarding edits to the base tiers along with any group the seed does not describe. Anyone holding a group the reset removes falls back to `user`, in the database and on the live player, so a reset never leaves an account pointing at a group that is gone.
---@realm server
---@param actor? Player Staff member responsible, for the log line.
---@return boolean bSuccess
---@return string|number result Failure message, or the number of groups written on success.
function usergroup:ResetAll(actor)
    if ( !self.bReady ) then return false, "@usergroup.registry.loading" end

    local removed = {}
    for uniqueID in pairs(self.stored) do
        if ( MARAUTH_CONFIG_USERGROUPS_DEFAULT[uniqueID] ) then continue end

        removed[#removed + 1] = uniqueID
    end

    local wipe = marauth.mysql:Delete(marauth.database:Table("usergroups"))
    wipe:Execute()

    self.stored = {}

    local written = self:WriteDefaults()

    for i = 1, #removed do
        local uniqueID = removed[i]

        local reassign = marauth.mysql:Update(marauth.database:Table("players"))
        reassign:Update("userGroup", MARAUTH_USERGROUP_ID_USER)
        reassign:Where("userGroup", uniqueID)
        reassign:Execute()

        if ( istable(CAMI) and isfunction(CAMI.UnregisterUsergroup) ) then
            CAMI.UnregisterUsergroup(uniqueID, "marauth")
        end
    end

    for _, client in player.Iterator() do
        if ( self:Exists(client:GetUserGroup()) ) then continue end

        self:Assign(client:SteamID64(), MARAUTH_USERGROUP_ID_USER, actor)
    end

    marauth.util:PrintWarning("[usergroup] registry reset to the default hierarchy by " .. ( IsValid(actor) and actor:Nick() or "CONSOLE" ) .. ", removing " .. #removed .. " groups.")

    self:AfterChange()

    hook.Run("OnUsergroupsReset", removed, actor)

    return true, written
end

--- Recreates any of the three engine tiers that are absent from the registry. Called after hydration so a hand-edited or partially wiped table cannot leave the inheritance chain rootless. Seeds a schema appended with `bProtected = false` are skipped: they are a first-boot convenience, not part of the inheritance root, so deleting one has to stick.
---@realm server
function usergroup:EnsureBaseGroups()
    for uniqueID, seed in pairs(MARAUTH_CONFIG_USERGROUPS_DEFAULT) do
        if ( self:Exists(uniqueID) or seed.bProtected == false ) then continue end

        marauth.util:PrintWarning("[usergroup] base group \"" .. uniqueID .. "\" was missing and has been recreated.")

        local group = self:Register({
            uniqueID   = uniqueID,
            name       = seed.name,
            inherits   = seed.inherits,
            immunity   = seed.immunity,
            createdAt  = os.time(),
            color      = seed.color,
            tag        = seed.tag,
            bProtected = true,
        })

        if ( istable(group) ) then
            self:Insert(group)
        end
    end
end

--- Marks the registry usable, refreshes the legacy view, mirrors everything into CAMI, and syncs to every connected player.
---@realm server
---@param count number Groups loaded, for the log line.
function usergroup:Finalize(count)
    self.bReady = true
    self:RebuildLegacyTable()
    self:MirrorAllToCAMI()

    marauth.util:PrintSuccess("[usergroup] hydrated " .. count .. " groups.")

    if ( MARAUTH_CONFIG_USERGROUP_STRICT == true ) then
        local ownerOnly = self:GetOwnerOnlyPrivileges()

        if ( #ownerOnly > 0 ) then
            marauth.util:Print("[usergroup] strict mode: " .. #ownerOnly .. " staff privileges are held by the top tier alone. Run privilegeaudit to see who holds what.")
        end
    end

    hook.Run("OnUsergroupsLoaded")
    self:Broadcast()

    for _, client in player.Iterator() do
        self:ApplyStored(client)
    end
end

-- ---------------------------------------------------------------------------
-- Persistence
-- ---------------------------------------------------------------------------

--- Inserts a new group row and stamps the assigned id back onto the live record.
---@realm server
---@param group table
function usergroup:Insert(group)
    local query = marauth.mysql:Insert(marauth.database:Table("usergroups"))
    query:Insert("uniqueID",  group.uniqueID)
    query:Insert("name",      group.name)
    query:Insert("inherits",  group.inherits)
    query:Insert("immunity",  group.immunity)
    query:Insert("createdAt", group.createdAt)
    query:Insert("data",      encodeGroupData(group))

    query:Callback(function(result, status, lastInsertID)
        if ( status == false ) then
            marauth.util:PrintError("[usergroup] failed to insert \"" .. group.uniqueID .. "\": " .. tostring(result))
            return
        end

        local stored = usergroup:Get(group.uniqueID)
        if ( istable(stored) and stored.id == 0 ) then
            stored.id = tonumber(lastInsertID) or 0
        end
    end)

    query:Execute()
end

--- Writes a live group back to its row.
---@realm server
---@param group table
function usergroup:Save(group)
    if ( !istable(group) ) then return end

    if ( ( tonumber(group.id) or 0 ) < 1 ) then return end

    local query = marauth.mysql:Update(marauth.database:Table("usergroups"))
    query:Update("uniqueID",  group.uniqueID)
    query:Update("name",      group.name)
    query:Update("inherits",  group.inherits)
    query:Update("immunity",  group.immunity)
    query:Update("data",      encodeGroupData(group))
    query:Where("id", group.id)
    query:Execute()
end

-- ---------------------------------------------------------------------------
-- CRUD
-- ---------------------------------------------------------------------------

--- Whether an actor may act on a group at all: strictly above its immunity, and at or above its engine tier, so immunity set out of order cannot reach a tier the actor stands below. Console and the top tier pass everything. Shared by the panel's net guards and the chat commands so the two cannot drift apart.
---@realm server
---@param actor? Player Nil or invalid for console.
---@param group? table The group being acted on.
---@return boolean bAllowed
function usergroup:CanActorManage(actor, group)
    if ( !istable(group) ) then return false end
    if ( !IsValid(actor) ) then return true end

    local actorGroup = actor:GetUsergroupData()
    if ( !istable(actorGroup) ) then return false end
    if ( actorGroup:IsOwner() ) then return true end
    if ( group:GetImmunity() >= actorGroup:GetImmunity() ) then return false end

    return self:CompareTiers(group:GetTier(), actorGroup:GetTier()) <= 0
end

--- Creates a group, then fires `OnUsergroupCreated(group, actor)`.
---@realm server
---@param uniqueID string Proposed id; also becomes the engine usergroup name.
---@param name string Display name.
---@param inherits string Parent group id.
---@param immunity number
---@param actor? Player Staff member responsible, or nil for the console.
---@param tier? string Engine tier; defaults to the parent's.
---@return boolean bSuccess
---@return string|table reason Failure message, or the created group on success.
function usergroup:Create(uniqueID, name, inherits, immunity, actor, tier)
    if ( !self.bReady ) then return false, "@usergroup.registry.loading" end

    uniqueID = self:SanitizeID(uniqueID)
    if ( !uniqueID ) then return false, "@usergroup.create.invalid" end
    if ( self:Exists(uniqueID) ) then return false, "@usergroup.create.exists" end

    name = self:SanitizeName(name) or uniqueID

    inherits = self:SanitizeID(inherits) or MARAUTH_USERGROUP_ID_USER
    if ( !self:Exists(inherits) ) then return false, marauth.language:Pack("usergroup.create.noparent", inherits) end

    local parent = self:Get(inherits)

    local group = self:Register({
        uniqueID  = uniqueID,
        name      = name,
        inherits  = inherits,
        tier      = self:IsValidTier(tier) and tier or parent:GetTier(),
        immunity  = immunity,
        createdAt = os.time(),
        color     = parent:GetColor(),
    })

    if ( !istable(group) ) then return false, "@usergroup.create.register" end

    self:Insert(group)
    self:AfterChange()

    hook.Run("OnUsergroupCreated", group, actor)

    return true, group
end

--- Lists what moved between two privilege sets.
---@realm server
---@param before table Set held before the edit.
---@param after table Set held after the edit.
---@return table added Sorted ids now in the set.
---@return table removed Sorted ids no longer in the set.
local function diffPrivilegeSets(before, after)
    local added, removed = {}, {}

    for privilegeID in pairs(after) do
        if ( !before[privilegeID] ) then added[#added + 1] = privilegeID end
    end

    for privilegeID in pairs(before) do
        if ( !after[privilegeID] ) then removed[#removed + 1] = privilegeID end
    end

    table.sort(added)
    table.sort(removed)

    return added, removed
end

--- Applies an edit to a group. Only the fields present in `changes` are touched, so the panel can send a partial update without having to round-trip the whole record. Fires `OnUsergroupEdited(group, fields, actor)` with the sorted names of the fields supplied, and `OnUsergroupPrivilegesChanged(group, granted, revoked, denied, undenied, actor)` when the allow or deny set really moved.
---@realm server
---@param uniqueID string
---@param changes table Any of `name`, `inherits` (an empty string for no parent), `tier`, `immunity`, `color` ({r,g,b}), `tag`, `allow`, `deny`, `limits`, `tools`.
---@param actor? Player Staff member responsible, or nil for the console.
---@return boolean bSuccess
---@return string|nil reason
function usergroup:Edit(uniqueID, changes, actor)
    if ( !self.bReady ) then return false, "@usergroup.registry.loading" end
    if ( !istable(changes) ) then return false, "@usergroup.edit.nothing" end

    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return false, "@usergroup.group.none" end

    local allowBefore = group.allow or {}
    local denyBefore = group.deny or {}

    if ( changes.name != nil ) then
        local name = self:SanitizeName(changes.name)
        if ( !name ) then return false, "@usergroup.name.invalid" end

        group.name = name
    end

    if ( changes.inherits != nil ) then
        if ( changes.inherits == "" ) then
            group.inherits = ""
        else
            if ( uniqueID == MARAUTH_USERGROUP_ID_USER ) then return false, "@usergroup.edit.userparent" end

            local parent = self:SanitizeID(changes.inherits)
            if ( !parent or !self:Exists(parent) ) then return false, "@usergroup.edit.noparent" end
            if ( self:WouldCycle(uniqueID, parent) ) then return false, "@usergroup.edit.loop" end

            group.inherits = parent
        end
    end

    if ( changes.tier != nil ) then
        if ( !self:IsValidTier(changes.tier) ) then return false, "@usergroup.tier.invalid" end
        if ( self:IsValidTier(uniqueID) and changes.tier != uniqueID ) then return false, "@usergroup.edit.base" end

        if ( !self:IsValidTier(uniqueID) ) then
            group.tier = changes.tier
        end
    end

    if ( changes.immunity != nil ) then
        group.immunity = math.Clamp(math.floor(tonumber(changes.immunity) or 0), 0, 100)
    end

    if ( istable(changes.color) ) then
        group.color = Color(math.Clamp(tonumber(changes.color[1]) or 255, 0, 255), math.Clamp(tonumber(changes.color[2]) or 255, 0, 255), math.Clamp(tonumber(changes.color[3]) or 255, 0, 255))
    end

    if ( changes.tag != nil ) then
        group.tag = isstring(changes.tag) and string.sub(string.Trim(changes.tag), 1, 16) or ""
    end

    if ( istable(changes.allow) ) then group.allow = self:SanitizePrivilegeSet(changes.allow) end
    if ( istable(changes.deny) ) then group.deny = self:SanitizePrivilegeSet(changes.deny) end
    if ( istable(changes.limits) ) then group.limits = self:SanitizeLimits(changes.limits) end
    if ( istable(changes.tools) ) then group.tools = self:SanitizeTools(changes.tools) end

    self:Save(group)
    self:AfterChange()

    local fields = table.GetKeys(changes)
    table.sort(fields)

    hook.Run("OnUsergroupEdited", group, fields, actor)

    local granted, revoked = diffPrivilegeSets(allowBefore, group.allow or {})
    local denied, undenied = diffPrivilegeSets(denyBefore, group.deny or {})

    if ( #granted + #revoked + #denied + #undenied > 0 ) then
        hook.Run("OnUsergroupPrivilegesChanged", group, granted, revoked, denied, undenied, actor)
    end

    return true
end

--- Puts one group back to its configured definition: name, ladder, tier, immunity, colour, tag, every privilege verdict, sandbox limits and tool list. Panel edits persist on purpose, so this is how a group that drifted from the config is brought back in one step.
---@realm server
---@param uniqueID string
---@param actor? Player Staff member responsible, or nil for the console.
---@return boolean bSuccess
---@return string|nil reason
function usergroup:ResetToConfig(uniqueID, actor)
    local changes = self:BuildConfigChanges(uniqueID)
    if ( !changes ) then return false, marauth.language:Pack("usergroup.config.missing", tostring(uniqueID)) end

    return self:Edit(uniqueID, changes, actor)
end

--- Deletes a group and moves anyone holding it back to its parent, so a deletion never leaves accounts pointing at a group that no longer exists. Fires `OnUsergroupDeleted(uniqueID, fallback, actor)`.
---@realm server
---@param uniqueID string
---@param actor? Player Staff member responsible, or nil for the console.
---@return boolean bSuccess
---@return string|nil reason
function usergroup:Delete(uniqueID, actor)
    if ( !self.bReady ) then return false, "@usergroup.registry.loading" end

    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return false, "@usergroup.group.none" end
    if ( group.bProtected ) then return false, "@usergroup.delete.base" end

    local fallback = self:Exists(group.inherits) and group.inherits or MARAUTH_USERGROUP_ID_USER

    for _, other in pairs(self.stored) do
        if ( other.inherits != uniqueID ) then continue end

        other.inherits = fallback
        self:Save(other)
    end

    local query = marauth.mysql:Delete(marauth.database:Table("usergroups"))
    query:Where("uniqueID", uniqueID)
    query:Execute()

    self:Remove(uniqueID)

    for _, client in player.Iterator() do
        if ( client:GetUserGroup() != uniqueID ) then continue end

        self:Assign(client:SteamID64(), fallback, actor)
    end

    local reassign = marauth.mysql:Update(marauth.database:Table("players"))
    reassign:Update("userGroup", fallback)
    reassign:Where("userGroup", uniqueID)
    reassign:Execute()

    if ( istable(CAMI) and isfunction(CAMI.UnregisterUsergroup) ) then
        CAMI.UnregisterUsergroup(uniqueID, "marauth")
    end

    self:AfterChange()

    hook.Run("OnUsergroupDeleted", uniqueID, fallback, actor)

    return true
end

--- Filters an incoming privilege map down to registered ids mapped to `true`. Anything unknown or falsey is dropped rather than stored, so a set never accumulates junk keys that would then have to be matched against at resolve time.
---@realm server
---@param raw table
---@return table sanitized
function usergroup:SanitizePrivilegeSet(raw)
    local out = {}
    if ( !istable(raw) ) then return out end

    for privilegeID, value in pairs(raw) do
        if ( value != true ) then continue end
        if ( !self:IsValidPrivilege(privilegeID) ) then continue end

        out[privilegeID] = true
    end

    return out
end

--- Filters an incoming limits map down to the known categories, clamping each to a sane range. -1 means unlimited.
---@realm server
---@param raw table
---@return table sanitized
function usergroup:SanitizeLimits(raw)
    local out = {}
    if ( !istable(raw) ) then return out end

    for key, value in pairs(raw) do
        if ( !MARAUTH_USERGROUP_LIMIT_SET[key] ) then continue end

        local limit = math.floor(tonumber(value) or 0)
        if ( limit < 0 ) then limit = -1 end

        out[key] = math.min(limit, 10000)
    end

    return out
end

--- Filters an incoming tool allow/deny pair down to string keys mapped to `true`.
---@realm server
---@param raw table
---@return table sanitized
function usergroup:SanitizeTools(raw)
    local out = { allow = {}, deny = {} }
    if ( !istable(raw) ) then return out end

    for _, side in ipairs({ "allow", "deny" }) do
        if ( !istable(raw[side]) ) then continue end

        for mode, value in pairs(raw[side]) do
            if ( value != true or !isstring(mode) or mode == "" ) then continue end

            out[side][string.lower(mode)] = true
        end
    end

    return out
end

--- Refreshes everything downstream of a registry change: the legacy view, CAMI's mirror, the client mirror, and the `OnUsergroupsUpdated` signal.
---@realm server
function usergroup:AfterChange()
    self:RebuildLegacyTable()
    self:MirrorAllToCAMI()
    self:Broadcast(nil, true)

    hook.Run("OnUsergroupsUpdated")
end

-- ---------------------------------------------------------------------------
-- Assignment
-- ---------------------------------------------------------------------------

--- Asks the `CanPlayerAssignUsergroup` hook whether a staff member may move an account into a group. Only the staff entry points call this (the panel and `setgroup`); deletion and reset fallbacks are not a staff choice and do not come through here. Fires `CanPlayerAssignUsergroup(actor, steamID64, groupID)`; return false, and optionally a reason, to refuse.
---@realm server
---@param actor? Player The staff member, or nil for the console, which is never refused here.
---@param steamID64 string Target account.
---@param groupID string Group to assign.
---@return boolean bAllowed
---@return string|nil reason
function usergroup:CheckAssignable(actor, steamID64, groupID)
    if ( !IsValid(actor) ) then return true end

    local bAllowed, reason = hook.Run("CanPlayerAssignUsergroup", actor, steamID64, groupID)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@usergroup.assign.blocked"
    end

    return true
end

--- Moves an account into a group. Works whether or not the account is connected, and whether or not it has ever joined: the persisted column is always written, the engine usergroup only when there is a player to write it to. Fires `OnUsergroupAssigned(steamID64, groupID, previous, actor)`, where `previous` is nil for an account that is not connected. `OnPlayerUsergroupChanged` still reports the live change on its own, whatever made it.
---@realm server
---@param steamID64 string Target account.
---@param groupID string Group to assign.
---@param actor? Player Staff member responsible, for the log line and the immunity check the caller should already have made.
---@return boolean bSuccess
---@return string|nil reason
function usergroup:Assign(steamID64, groupID, actor)
    if ( !isstring(steamID64) or !string.match(steamID64, "^7656%d%d%d%d%d%d%d%d%d%d%d%d%d$") ) then
        return false, "@usergroup.assign.steamid"
    end

    groupID = self:SanitizeID(groupID)
    if ( !groupID or !self:Exists(groupID) ) then return false, "@usergroup.group.none" end

    local client = player.GetBySteamID64(steamID64)
    local previous = IsValid(client) and client:GetUserGroup() or nil

    if ( IsValid(client) ) then
        client:SetUserGroup(groupID)
    else
        self:PersistOffline(steamID64, groupID)
    end

    if ( istable(CAMI) ) then
        if ( IsValid(client) and isfunction(CAMI.SignalUserGroupChanged) ) then
            CAMI.SignalUserGroupChanged(client, previous or MARAUTH_USERGROUP_ID_USER, groupID, "marauth")
        elseif ( isfunction(CAMI.SignalSteamIDUserGroupChanged) ) then
            CAMI.SignalSteamIDUserGroupChanged(steamID64, MARAUTH_USERGROUP_ID_USER, groupID, "marauth")
        end
    end

    marauth.util:Print("[usergroup] " .. steamID64 .. " -> " .. groupID .. " (by " .. ( IsValid(actor) and actor:Nick() or "CONSOLE" ) .. ")")

    hook.Run("OnUsergroupAssigned", steamID64, groupID, previous, actor)

    return true
end

--- Writes the persisted group for an account that is not connected, inserting a stub row when the account has never joined so a new hire can be pre-ranked before their first connect.
---@realm server
---@param steamID64 string
---@param groupID string
function usergroup:PersistOffline(steamID64, groupID)
    local playersTable = marauth.database:Table("players")

    local query = marauth.mysql:Select(playersTable)
    query:Select("steamID64")
    query:Where("steamID64", steamID64)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[usergroup] failed to look up " .. steamID64 .. ": " .. tostring(result))
            return
        end

        if ( istable(result) and result[1] ) then
            local update = marauth.mysql:Update(playersTable)
            update:Update("userGroup", groupID)
            update:Where("steamID64", steamID64)
            update:Execute()
            return
        end

        local insert = marauth.mysql:Insert(playersTable)
        insert:Insert("steamID64", steamID64)
        insert:Insert("steamID", util.SteamIDFrom64(steamID64))
        insert:Insert("name", "")
        insert:Insert("userGroup", groupID)
        insert:Insert("firstJoin", 0)
        insert:Insert("lastJoin", 0)
        insert:Insert("totalPlaytime", 0)
        insert:Insert("data", MARAUTH_CONFIG_PLAYER_DATA_DEFAULT)
        insert:Execute()
    end)

    query:Execute()
end

--- Reads an account's persisted group back out of the database. Used on join, and by the panel's assignment browser.
---@realm server
---@param steamID64 string
---@param callback fun(groupID: string)
function usergroup:FetchStored(steamID64, callback)
    local query = marauth.mysql:Select(marauth.database:Table("players"))
    query:Select("userGroup")
    query:Where("steamID64", steamID64)

    query:Callback(function(result, status)
        if ( !isfunction(callback) ) then return end

        if ( status == false or !istable(result) or !result[1] ) then
            callback(MARAUTH_USERGROUP_ID_USER)
            return
        end

        local groupID = result[1].userGroup
        callback(isstring(groupID) and groupID != "" and groupID or MARAUTH_USERGROUP_ID_USER)
    end)

    query:Execute()
end

--- Restores a connecting player's persisted group. Skipped when another admin mod has already put them somewhere other than `user`, so marauth never stamps over a live SAM or ULX assignment on a server where both are present.
---@realm server
---@param client Player
function usergroup:ApplyStored(client)
    if ( !IsValid(client) or client:IsBot() ) then return end
    if ( !self.bReady ) then return end

    local steamID64 = client:SteamID64()

    self:FetchStored(steamID64, function(groupID)
        if ( !IsValid(client) ) then return end
        if ( !self:Exists(groupID) ) then return end

        local current = client:GetUserGroup()
        if ( current == groupID ) then return end
        if ( current != MARAUTH_USERGROUP_ID_USER ) then return end

        client:SetUserGroup(groupID)
    end)
end

--- Reads a page of known accounts for the assignment browser, newest seen first. Searching matches the cached Steam name or the id itself, so you can find a regular by name without knowing their SteamID.
---@realm server
---@param search string Free-text filter; empty matches everything.
---@param offset number Row offset for paging.
---@param callback fun(rows: table, bMore: boolean)
function usergroup:FetchKnownPlayers(search, offset, callback)
    offset = math.max(0, math.floor(tonumber(offset) or 0))

    local query = marauth.mysql:Select(marauth.database:Table("players"))
    query:Select("steamID64")
    query:Select("name")
    query:Select("userGroup")
    query:Select("lastJoin")

    search = isstring(search) and string.Trim(search) or ""
    if ( search != "" ) then
        query:WhereLike("name", "%" .. search .. "%")
    end

    query:OrderByDesc("lastJoin")

    query:Limit(MARAUTH_USERGROUP_PLAYER_PAGE + 1)
    query:Offset(offset)

    query:Callback(function(result, status)
        if ( !isfunction(callback) ) then return end

        if ( status == false or !istable(result) ) then
            callback({}, false)
            return
        end

        local bMore = #result > MARAUTH_USERGROUP_PLAYER_PAGE
        local rows = {}

        for i = 1, math.min(#result, MARAUTH_USERGROUP_PLAYER_PAGE) do
            local row = result[i]
            rows[#rows + 1] = {
                steamID64 = row.steamID64,
                name      = isstring(row.name) and row.name or "",
                userGroup = isstring(row.userGroup) and row.userGroup != "" and row.userGroup or MARAUTH_USERGROUP_ID_USER,
                lastJoin  = tonumber(row.lastJoin) or 0,
            }
        end

        callback(rows, bMore)
    end)

    query:Execute()
end

-- ---------------------------------------------------------------------------
-- Networking out
-- ---------------------------------------------------------------------------

--- Flattens the registry for the wire.
---@realm server
---@return table payload
function usergroup:SerializeAll()
    local groups = {}

    for _, group in pairs(self.stored) do
        groups[#groups + 1] = group:Serialize()
    end

    return groups
end

--- Pushes the registry to one player, or to everyone when no target is given. Unlike the access roster this goes to every player, not only staff: the scoreboard paints group names and colours for everyone.
---
--- The privilege catalog is most of the payload (about 40 KB against 6 KB of groups on a live server) and an edit never changes it, so `bGroupsOnly` leaves it out. Sending it with every privilege click put tens of kilobytes per player on the reliable channel per click, and the sync then arrived after the editor had stopped waiting for it. The catalog is the same for everyone, so it is packed once and kept in `packedPrivileges` until a privilege is registered.
---@realm server
---@param target? Player
---@param bGroupsOnly? boolean Leave the privilege catalog out; the client keeps the one it has.
function usergroup:Broadcast(target, bGroupsOnly)
    if ( IsValid(target) and !marauth.util:IsValidPlayer(target) ) then return end

    local groups = self:SerializeAll()

    if ( !self.packedPrivileges ) then
        self.packedPrivileges = util.Compress(sfs.encode(self.privileges))
    end

    net.Start("marauth.usergroup.sync")
        net.WriteBool(self.bReady == true)
        net.WriteTable(groups, true)

        net.WriteBool(bGroupsOnly != true)
        if ( bGroupsOnly != true ) then
            net.WriteUInt(#self.packedPrivileges, 16)
            net.WriteData(self.packedPrivileges, #self.packedPrivileges)
        end

    if ( IsValid(target) ) then
        net.Send(target)
    else
        net.Broadcast()
    end
end

hook.Add("OnDatabaseTablesReady", "marauth.usergroup.hydrate", function()
    marauth.usergroup:Hydrate()
end)

hook.Add("PlayerInitialSpawn", "marauth.usergroup.apply", function(client)
    marauth.usergroup:ApplyStored(client)
end)

hook.Add("PlayerReady", "marauth.usergroup.sync", function(client)
    marauth.usergroup:Broadcast(client)
end)
