marauth.ragdoll = marauth.ragdoll or {}
marauth.ragdoll.deaths = marauth.ragdoll.deaths or {}
marauth.ragdoll.forwarding = marauth.ragdoll.forwarding or {}

--- Routes damage from an attached body through its owning system or through normal player damage. The engine's impact damage is narrowed by `FilterImpactDamage` before the owning system sees it, and a forwarded bullet is scaled for the hitgroup it struck by `ScaleBulletDamage`.
---@realm server
---@param target Entity
---@param dmginfo CTakeDamageInfo
---@return boolean|nil
function marauth.ragdoll:HandleDamage(target, dmginfo)
    local client = self:GetOwner(target)
    if ( !IsValid(client) ) then return end

    local entry = self.active[client:SteamID64()]
    if ( !entry or entry.body != target ) then return end
    if ( self.forwarding[client] ) then return true end
    if ( dmginfo:IsDamageType(DMG_CRUSH) and !self:FilterImpactDamage(entry, dmginfo) ) then return true end
    if ( hook.Run("PlayerRagdollTakeDamage", client, target, dmginfo, entry.reason) != nil ) then return true end
    if ( dmginfo:IsBulletDamage() and self:ScaleBulletDamage(client, target, dmginfo) ) then return true end

    self.forwarding[client] = true
    local bSuccess, message = pcall(client.TakeDamageInfo, client, dmginfo)
    self.forwarding[client] = nil
    if ( !bSuccess ) then marauth.util:PrintWarning(message) end

    return true
end

--- Handles body removal using saved associations, which remain readable while the entity is invalid.
---@realm server
---@param entity Entity
function marauth.ragdoll:OnEntityRemoved(entity)
    local steamID64 = entity.marauthOwner
    if ( !isstring(steamID64) ) then return end

    if ( self.corpses[steamID64] == entity ) then self.corpses[steamID64] = nil end

    local entry = self.active[steamID64]
    if ( !entry or entry.body != entity ) then return end

    local client = marauth.util:GetPlayerBySteamID64(steamID64)
    if ( !IsValid(client) ) then
        self.active[steamID64] = nil
        return
    end

    self:Release(client)
    self:RestorePlayer(client, entry)

    if ( client:Alive() ) then
        local position = self:FindRestorePosition(client, entry.safePosition) or entry.safePosition
        client:SetPos(position)
    end

    local bHandled = hook.Run("OnPlayerRagdollRemoved", client, entity, entry.reason)
    if ( bHandled != true and client:Alive() ) then self:RestoreWeapons(client, entry) end
end

--- Clears an old attachment before the new spawn receives its loadout.
---@realm server
---@param client Player
function marauth.ragdoll:HandleSpawn(client)
    self:Reset(client)
    self.deaths[client:SteamID64()] = nil
    if ( MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_SPAWN ) then self:Remove(client) end
end

--- Leaves abandoned living bodies with the owning system's lifetime unless disconnect cleanup is enabled.
---@realm server
---@param client Player
function marauth.ragdoll:HandleDisconnect(client)
    local entry = self:Release(client)
    if ( entry and IsValid(entry.body) ) then
        local lifetime = hook.Run("GetPlayerRagdollOrphanLifetime", client, entry.reason)
        if ( !isnumber(lifetime) ) then lifetime = MARAUTH_CONFIG_RAGDOLL_LIFETIME end

        if ( lifetime > 0 ) then
            self:SetLifetime(entry.body, lifetime)
        else
            self:Remove(client)
        end
    end

    if ( MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_DISCONNECT ) then self:Remove(client) end
    self.deaths[client:SteamID64()] = nil
end

--- Prevents map cleanup from creating replacement bodies or restoring old loadouts during teardown.
---@realm server
function marauth.ragdoll:BeforeCleanup()
    self.bCleaning = true

    for _, client in player.Iterator() do
        local entry = self.active[client:SteamID64()]
        if ( !entry ) then continue end

        self:Release(client)
        self:RestorePlayer(client, entry)
        client:SetPos(entry.safePosition)
        local bHandled = hook.Run("OnPlayerRagdollRemoved", client, entry.body, entry.reason)
        if ( bHandled != true and client:Alive() ) then self:RestoreWeapons(client, entry) end
    end
end

--- Releases map cleanup suppression after all old bodies are removed.
---@realm server
function marauth.ragdoll:AfterCleanup()
    self:Clear()
    self.bCleaning = nil
end

--- Suppresses movement and physical actions while preserving free look.
---@realm server
---@param client Player
---@param cmd CUserCmd
function marauth.ragdoll:SuppressCommand(client, cmd)
    if ( !self:MaintainPlayer(client) ) then return end

    cmd:ClearMovement()
    cmd:RemoveKey(IN_ATTACK + IN_ATTACK2 + IN_JUMP + IN_DUCK + IN_SPEED + IN_USE + IN_RELOAD)
end

--- Blocks actions requiring an upright player.
---@realm server
---@param client Player
---@return boolean|nil
function marauth.ragdoll:CanAct(client)
    if ( self:IsRagdolled(client) ) then return false end
end

--- Blocks weapon switches while a body owns the player's loadout.
---@realm server
---@param client Player
---@return boolean|nil
function marauth.ragdoll:BlockWeaponSwitch(client)
    if ( self:IsRagdolled(client) ) then return true end
end

--- Keeps a living body visible between follow updates.
---@realm server
---@param client Player
function marauth.ragdoll:SetupVisibility(client)
    local body = self:GetBody(client)
    if ( IsValid(body) ) then AddOriginToPVS(body:GetPos()) end
end

hook.Add("DoPlayerDeath", "marauth.ragdoll.Death", function(client, attacker, dmginfo)
    marauth.ragdoll:MakeCorpse(client, dmginfo)
end)

hook.Add("PlayerSilentDeath", "marauth.ragdoll.SilentDeath", function(client)
    marauth.ragdoll:Reset(client)
end)

hook.Add("PlayerSpawn", "marauth.ragdoll.Spawn", function(client)
    marauth.ragdoll:HandleSpawn(client)
end)

hook.Add("PreCharacterUnloaded", "marauth.ragdoll.Character", function(client)
    marauth.ragdoll:Reset(client)
end)

hook.Add("OnCharacterSet", "marauth.ragdoll.Character", function(client)
    marauth.ragdoll:Reset(client)
end)

hook.Add("PlayerDisconnected", "marauth.ragdoll.Disconnect", function(client)
    marauth.ragdoll:HandleDisconnect(client)
end)

hook.Add("EntityRemoved", "marauth.ragdoll.Removed", function(entity)
    marauth.ragdoll:OnEntityRemoved(entity)
end)

hook.Add("EntityTakeDamage", "marauth.ragdoll.Damage", function(target, dmginfo)
    return marauth.ragdoll:HandleDamage(target, dmginfo)
end)

hook.Add("Tick", "marauth.ragdoll.Velocity", function()
    marauth.ragdoll:SampleBodyVelocities()
end)

hook.Add("PhysgunDrop", "marauth.ragdoll.Drop", function(client, entity)
    marauth.ragdoll:HandleBodyDrop(entity)
end)

hook.Add("StartCommand", "marauth.ragdoll.Command", function(client, cmd)
    marauth.ragdoll:SuppressCommand(client, cmd)
end)

hook.Add("PlayerPostThink", "marauth.ragdoll.Suppress", function(client)
    marauth.ragdoll:MaintainPlayer(client)
end)

hook.Add("PlayerNoClip", "marauth.ragdoll.NoClip", function(client)
    return marauth.ragdoll:CanAct(client)
end)

hook.Add("PlayerSwitchWeapon", "marauth.ragdoll.Weapon", function(client)
    return marauth.ragdoll:BlockWeaponSwitch(client)
end)

hook.Add("PlayerUse", "marauth.ragdoll.Use", function(client)
    return marauth.ragdoll:CanAct(client)
end)

hook.Add("CanPlayerPerformItemAction", "marauth.ragdoll.Inventory", function(client)
    return marauth.ragdoll:CanAct(client)
end)

hook.Add("SetupPlayerVisibility", "marauth.ragdoll.Visibility", function(client)
    marauth.ragdoll:SetupVisibility(client)
end)

hook.Add("PreCleanupMap", "marauth.ragdoll.Cleanup", function()
    marauth.ragdoll:BeforeCleanup()
end)

hook.Add("PostCleanupMap", "marauth.ragdoll.Cleanup", function()
    marauth.ragdoll:AfterCleanup()
end)
