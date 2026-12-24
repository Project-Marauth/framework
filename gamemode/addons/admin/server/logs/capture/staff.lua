--- Records what staff do with their powers: commands, observer mode, moving and freezing people, ranks, the access list, cutscenes, and the spawn menu, tools and properties.
---@realm server

local logs = marauth.admin.logs

local SPECTATE_THROTTLE = 10
local PHYSGUN_WINDOW = 10
local ACCESS_WINDOW = 5
local SPAWN_WINDOW = 10
local SPAWN_MODEL_LIMIT = 8
local TOOL_WINDOW = 10
local CUTSCENE_WINDOW = 10
local RESULT_LIMIT = 160

--- Whether a command is staff tooling rather than something every player can run.
---@realm server
---@param def table Command definition.
---@return boolean bStaff
function logs:IsStaffCommand(def)
    if ( def.bAdminOnly or def.bSuperAdminOnly ) then return true end
    if ( def.minAccess == "admin" or def.minAccess == "superadmin" ) then return true end

    local registry = marauth.usergroup
    local privilege = istable(registry) and isfunction(registry.GetPrivilege) and isstring(def.privilege) and registry:GetPrivilege(def.privilege) or nil

    return istable(privilege) and privilege.minAccess != nil and privilege.minAccess != "user"
end

--- The first player a command was aimed at among its resolved arguments.
---@realm server
---@param values table|nil
---@return Player|nil target
local function commandTarget(values)
    for _, value in pairs(values or {}) do
        if ( isentity(value) and IsValid(value) and value:IsPlayer() ) then
            return value
        end
    end
end

--- Records a staff command run, with the player it was aimed at and what it answered. Arguments other than the target are left out, because free text typed into a command can be anything.
---@realm server
---@param caller Player|nil
---@param def table
---@param values table|nil
---@param result any The handler's answer to the caller; false when it refused.
function logs:OnStaffCommandLogged(caller, def, values, result)
    if ( !istable(def) or !self:IsStaffCommand(def) ) then return end
    if ( IsValid(caller) and caller:IsBot() ) then return end

    local payload = self:StaffRecord(caller)
    payload.command = tostring(def.name)
    payload.refused = result == false or nil

    if ( isstring(result) and result != "" ) then
        payload.result = string.sub(self:ScrubText(marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, result)), 1, RESULT_LIMIT)
    end

    self:AddTarget(payload, commandTarget(values))
    self:Add("staff_action", payload)
end

--- Records someone entering observer mode, noting whether they also see the staff overlay.
---@realm server
---@param client Player
function logs:OnObserverEnteredLogged(client)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.esp = MARAUTH_PRIV_ESP != nil and client:HasPrivilege(MARAUTH_PRIV_ESP) == true
    self:Add("observer_entered", payload)
end

--- Records an observer following someone, once for each run of following the same person.
---@realm server
---@param client Player
---@param target Player
function logs:OnObserverSpectateLogged(client, target)
    if ( !self:IsHuman(client) or !self:IsHuman(target) ) then return end
    if ( !self:Throttle("observer_spectated:" .. client:SteamID64() .. ":" .. target:SteamID64(), SPECTATE_THROTTLE) ) then return end

    self:Add("observer_spectated", self:AddTarget(self:Snapshot(client), target))
end

--- Counts a staff member picking a player up with the physgun.
---@realm server
---@param client Player
---@param target Player
function logs:OnPhysgunPickupLogged(client, target)
    if ( !self:IsHuman(client) or !self:IsHuman(target) ) then return end

    local payload = self:Coalesce("physgun_player_held", client:SteamID64() .. ":" .. target:SteamID64(), PHYSGUN_WINDOW, function()
        local record = logs:AddTarget(logs:Snapshot(client), target)
        record.count = 0

        return record
    end)

    payload.count = payload.count + 1
end

--- Records staff freezing or unfreezing someone.
---@realm server
---@param actor Player|nil
---@param target Player
---@param bFrozen boolean
function logs:OnPlayerFrozenLogged(actor, target, bFrozen)
    if ( !self:IsHuman(target) ) then return end

    local payload = self:AddTarget(self:StaffRecord(actor), target)
    payload.frozen = bFrozen == true
    self:Add("player_frozen", payload)
end

--- Records staff going to someone, bringing, sending, aiming or returning them.
---@realm server
---@param actor Player|nil
---@param target Player
---@param method string
---@param destination Player|nil The player sent to, for send.
function logs:OnPlayerTeleportedLogged(actor, target, method, destination)
    if ( !self:IsHuman(target) ) then return end

    local payload = self:AddTarget(self:StaffRecord(actor), target)
    payload.method = tostring(method)

    if ( self:IsHuman(destination) ) then
        payload.destinationSteamId = destination:SteamID64()
        payload.destinationName = destination:Nick()
    end
    self:Add("player_teleported", payload)
end

--- Records an account moved between usergroups, online or not, by whoever moved it.
---@realm server
---@param steamID64 string
---@param groupID string
---@param previous string|nil
---@param actor Player|nil
function logs:OnUsergroupAssignedLogged(steamID64, groupID, previous, actor)
    local payload = self:StaffRecord(actor)
    payload.targetSteamId = steamID64
    payload.targetName = self:OnlineName(steamID64)
    payload.from = previous
    payload.to = groupID
    self:Add("usergroup_assigned", payload)
end

--- Records which privileges a usergroup gained or lost.
---@realm server
---@param group table
---@param granted table
---@param revoked table
---@param denied table
---@param undenied table
---@param actor Player|nil
function logs:OnPrivilegesLogged(group, granted, revoked, denied, undenied, actor)
    local payload = self:StaffRecord(actor)
    payload.group = group.uniqueID
    payload.granted = granted
    payload.revoked = revoked
    payload.denied = denied
    payload.undenied = undenied
    payload.count = #granted + #revoked + #denied + #undenied
    self:Add("usergroup_privileges_changed", payload)
end

--- Opens the record for one staff member's access edits, because a pasted batch writes every entry separately.
---@realm server
---@param entry table
---@param staff Player|nil
---@return table payload
function logs:OpenAccessRecord(entry, staff)
    local payload = self:StaffRecord(staff)
    payload.entryType = entry.type
    payload.count = 0
    payload.targetSteamId = entry.steamID64
    payload.targetName = entry.name != "" and entry.name or nil
    payload.reason = self:ScrubText(entry.reason)
    payload.expiresAt = entry.expires

    return payload
end

--- Counts passes and denies added to the access list.
---@realm server
---@param entry table
---@param staff Player|nil
function logs:OnAccessAddedLogged(entry, staff)
    local staffID = IsValid(staff) and staff:SteamID64() or "console"
    local payload = self:Coalesce("access_entry_added", staffID .. ":" .. tostring(entry.type), ACCESS_WINDOW, function()
        return logs:OpenAccessRecord(entry, staff)
    end)

    payload.count = payload.count + 1
end

--- Records entries removed from the access list.
---@realm server
---@param steamID64 string
---@param entryType string|nil
---@param removed number
---@param staff Player|nil
function logs:OnAccessRevokedLogged(steamID64, entryType, removed, staff)
    local payload = self:StaffRecord(staff)
    payload.targetSteamId = steamID64
    payload.targetName = self:OnlineName(steamID64)
    payload.entryType = entryType or "all"
    payload.count = removed
    self:Add("access_entry_removed", payload)
end

--- Counts a prop, ragdoll or effect spawned, which a builder does constantly, naming the first few different models so a record says what appeared as well as how many.
---@realm server
---@param client Player
---@param model string
---@param kind string
function logs:RecordModelSpawn(client, model, kind)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("prop_spawned", client:SteamID64() .. ":" .. kind, SPAWN_WINDOW, function()
        local record = logs:Snapshot(client)
        record.kind = kind
        record.count = 0
        record.models = {}

        return record
    end)

    payload.count = payload.count + 1

    local models = payload.models
    if ( !isstring(model) or #models >= SPAWN_MODEL_LIMIT or table.HasValue(models, model) ) then return end

    models[#models + 1] = model
end

--- Counts something more interesting than a prop coming out of the spawn menu.
---@realm server
---@param client Player
---@param class string
---@param kind string
function logs:RecordEntitySpawn(client, class, kind)
    if ( !self:IsHuman(client) or !isstring(class) ) then return end

    local payload = self:Coalesce("entity_spawned", client:SteamID64() .. ":" .. class, SPAWN_WINDOW, function()
        local record = logs:Snapshot(client)
        record.class = class
        record.kind = kind
        record.count = 0

        return record
    end)

    payload.count = payload.count + 1
end

--- Records an entity spawned, by its class.
---@realm server
---@param client Player
---@param entity Entity
---@param kind string
function logs:RecordSpawnedEntity(client, entity, kind)
    if ( !IsValid(entity) ) then return end

    self:RecordEntitySpawn(client, entity:GetClass(), kind)
end

--- Counts a tool gun or context-menu use.
---@realm server
---@param id string Log type id.
---@param client Player
---@param field string Payload key naming what was used.
---@param value string
---@param target Entity|nil
function logs:RecordToolUse(id, client, field, value, target)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce(id, client:SteamID64() .. ":" .. tostring(value), TOOL_WINDOW, function()
        local record = logs:Snapshot(client)
        record[field] = tostring(value)
        record.count = 0

        return record
    end)

    payload.count = payload.count + 1
    self:AddTarget(payload, target)
end

--- Counts the audience of a cutscene. A schema can play one to each player as they arrive, so one record covers everyone it reached in a window.
---@realm server
---@param id string
---@param targets table
---@param actor Player|nil
function logs:OnCutscenePlayedLogged(id, targets, actor)
    local payload = self:Coalesce("cutscene_played", tostring(id), CUTSCENE_WINDOW, function()
        local record = logs:StaffRecord(actor)
        record.cutsceneId = tostring(id)
        record.viewers = 0

        return record
    end)

    payload.viewers = payload.viewers + ( istable(targets) and #targets or 0 )
end

--- Records someone leaving observer mode.
---@realm server
---@param client Player
function logs:OnObserverExitedLogged(client)
    if ( !self:IsHuman(client) ) then return end

    self:Add("observer_exited", self:Snapshot(client))
end

--- Records a usergroup created.
---@realm server
---@param group table
---@param actor Player|nil
function logs:OnUsergroupCreatedLogged(group, actor)
    local payload = self:StaffRecord(actor)
    payload.group = group.uniqueID
    payload.inherits = group.inherits
    payload.immunity = group.immunity
    self:Add("usergroup_created", payload)
end

--- Records a usergroup edited, naming the fields that were supplied.
---@realm server
---@param group table
---@param fields table
---@param actor Player|nil
function logs:OnUsergroupEditedLogged(group, fields, actor)
    local payload = self:StaffRecord(actor)
    payload.group = group.uniqueID
    payload.changed = istable(fields) and table.concat(fields, ", ") or ""
    self:Add("usergroup_edited", payload)
end

--- Records a usergroup deleted and the group its members fell back to.
---@realm server
---@param uniqueID string
---@param fallback string
---@param actor Player|nil
function logs:OnUsergroupDeletedLogged(uniqueID, fallback, actor)
    local payload = self:StaffRecord(actor)
    payload.group = uniqueID
    payload.fallback = fallback
    self:Add("usergroup_deleted", payload)
end

--- Records the usergroup registry put back to its defaults.
---@realm server
---@param removed table Ids of the groups it removed.
---@param actor Player|nil
function logs:OnUsergroupsResetLogged(removed, actor)
    local payload = self:StaffRecord(actor)
    payload.count = istable(removed) and #removed or 0
    payload.removed = removed
    self:Add("usergroups_reset", payload)
end

--- Records a cutscene saved in the editor.
---@realm server
---@param cutscene table
---@param actor Player|nil
function logs:OnCutsceneSavedLogged(cutscene, actor)
    local payload = self:StaffRecord(actor)
    payload.cutsceneId = istable(cutscene) and cutscene.id or nil
    payload.cutsceneName = istable(cutscene) and cutscene.name or nil
    self:Add("cutscene_saved", payload)
end

--- Records a cutscene deleted.
---@realm server
---@param id string
---@param actor Player|nil
function logs:OnCutsceneDeletedLogged(id, actor)
    local payload = self:StaffRecord(actor)
    payload.cutsceneId = id
    self:Add("cutscene_deleted", payload)
end

logs:Listen("PostPlayerRunCommand", "staff.command", function(caller, def, values, result)
    logs:OnStaffCommandLogged(caller, def, values, result)
end)

logs:Listen("OnObserverEntered", "staff.observer.entered", function(client)
    logs:OnObserverEnteredLogged(client)
end)

logs:Listen("OnObserverExited", "staff.observer.exited", function(client)
    logs:OnObserverExitedLogged(client)
end)

logs:Listen("OnObserverSpectateStarted", "staff.observer.spectate", function(client, target)
    logs:OnObserverSpectateLogged(client, target)
end)

logs:Listen("OnPhysgunPlayerPickup", "staff.physgun", function(client, target)
    logs:OnPhysgunPickupLogged(client, target)
end)

logs:Listen("OnPlayerFrozenByStaff", "staff.frozen", function(actor, target, bFrozen)
    logs:OnPlayerFrozenLogged(actor, target, bFrozen)
end)

logs:Listen("OnPlayerTeleportedByStaff", "staff.teleported", function(actor, target, method, destination)
    logs:OnPlayerTeleportedLogged(actor, target, method, destination)
end)

logs:Listen("OnUsergroupAssigned", "staff.usergroup.assigned", function(steamID64, groupID, previous, actor)
    logs:OnUsergroupAssignedLogged(steamID64, groupID, previous, actor)
end)

logs:Listen("OnUsergroupCreated", "staff.usergroup.created", function(group, actor)
    logs:OnUsergroupCreatedLogged(group, actor)
end)

logs:Listen("OnUsergroupEdited", "staff.usergroup.edited", function(group, fields, actor)
    logs:OnUsergroupEditedLogged(group, fields, actor)
end)

logs:Listen("OnUsergroupPrivilegesChanged", "staff.usergroup.privileges", function(group, granted, revoked, denied, undenied, actor)
    logs:OnPrivilegesLogged(group, granted, revoked, denied, undenied, actor)
end)

logs:Listen("OnUsergroupDeleted", "staff.usergroup.deleted", function(uniqueID, fallback, actor)
    logs:OnUsergroupDeletedLogged(uniqueID, fallback, actor)
end)

logs:Listen("OnUsergroupsReset", "staff.usergroup.reset", function(removed, actor)
    logs:OnUsergroupsResetLogged(removed, actor)
end)

logs:Listen("OnAccessEntryAdded", "staff.access.added", function(entry, staff)
    logs:OnAccessAddedLogged(entry, staff)
end)

logs:Listen("OnAccessEntryRevoked", "staff.access.revoked", function(steamID64, entryType, removed, staff)
    logs:OnAccessRevokedLogged(steamID64, entryType, removed, staff)
end)

logs:Listen("PlayerSpawnedProp", "staff.spawn.prop", function(client, model)
    logs:RecordModelSpawn(client, model, "prop")
end)

logs:Listen("PlayerSpawnedRagdoll", "staff.spawn.ragdoll", function(client, model)
    logs:RecordModelSpawn(client, model, "ragdoll")
end)

logs:Listen("PlayerSpawnedEffect", "staff.spawn.effect", function(client, model)
    logs:RecordModelSpawn(client, model, "effect")
end)

logs:Listen("PlayerSpawnedSENT", "staff.spawn.sent", function(client, entity)
    logs:RecordSpawnedEntity(client, entity, "entity")
end)

logs:Listen("PlayerSpawnedNPC", "staff.spawn.npc", function(client, entity)
    logs:RecordSpawnedEntity(client, entity, "npc")
end)

logs:Listen("PlayerSpawnedVehicle", "staff.spawn.vehicle", function(client, entity)
    logs:RecordSpawnedEntity(client, entity, "vehicle")
end)

logs:Listen("PlayerSpawnedSWEP", "staff.spawn.swep", function(client, entity)
    logs:RecordSpawnedEntity(client, entity, "weapon")
end)

logs:Listen("OnPlayerGaveSWEP", "staff.spawn.given", function(client, class)
    logs:RecordEntitySpawn(client, class, "weapon")
end)

logs:Listen("OnPlayerToolUsed", "staff.tool", function(client, mode, button, entity)
    logs:RecordToolUse("tool_used", client, "tool", mode, nil)
end)

logs:Listen("OnPlayerPropertyUsed", "staff.property", function(client, property, entity)
    logs:RecordToolUse("property_used", client, "property", property, entity)
end)

logs:Listen("OnDirectorCutscenePlayed", "staff.cutscene.played", function(id, targets, actor)
    logs:OnCutscenePlayedLogged(id, targets, actor)
end)

logs:Listen("OnDirectorCutsceneSaved", "staff.cutscene.saved", function(cutscene, actor)
    logs:OnCutsceneSavedLogged(cutscene, actor)
end)

logs:Listen("OnDirectorCutsceneDeleted", "staff.cutscene.deleted", function(id, actor)
    logs:OnCutsceneDeletedLogged(id, actor)
end)
