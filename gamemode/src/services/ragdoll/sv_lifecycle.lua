---@class marauth.ragdoll.Options
---@field reason? string Owning system; defaults to "generic".
---@field duration? number Seconds until recovery; zero or omitted means indefinite.
---@field dmginfo? CTakeDamageInfo Initial impact.

marauth.ragdoll = marauth.ragdoll or {}
marauth.ragdoll.active = marauth.ragdoll.active or {}
marauth.ragdoll.recoveries = marauth.ragdoll.recoveries or {}

--- Replaces the lifetime of a body without leaving an uncancellable delayed removal.
---@realm server
---@param body Entity
---@param seconds number Zero disables expiry.
function marauth.ragdoll:SetLifetime(body, seconds)
    if ( !IsValid(body) ) then return end

    local id = "marauth.ragdoll.lifetime." .. body:EntIndex()
    timer.Remove(id)

    body:CallOnRemove("marauth.ragdoll.lifetime", function()
        timer.Remove(id)
    end)

    if ( !isnumber(seconds) or seconds <= 0 ) then return end

    timer.Create(id, seconds, 1, function()
        if ( IsValid(body) ) then body:Remove() end
    end)
end

--- Finds an unoccupied standing position near an origin, excluding the player's own body.
---@realm server
---@param client Player
---@param origin Vector
---@param body? Entity
---@return Vector|nil
function marauth.ragdoll:FindRestorePosition(client, origin, body)
    local mins, maxs = client:GetHull()
    local filter = { client }
    if ( IsValid(body) ) then filter[#filter + 1] = body end

    for _, height in ipairs({ 8, 24, 48 }) do
        for _, offset in ipairs({ vector_origin, Vector(32, 0, 0), Vector(-32, 0, 0), Vector(0, 32, 0), Vector(0, -32, 0) }) do
            local position = origin + offset + Vector(0, 0, height)
            local trace = util.TraceHull({
                start = position,
                endpos = position,
                mins = mins,
                maxs = maxs,
                filter = filter,
                mask = MASK_PLAYERSOLID,
            })

            if ( !trace.Hit and !trace.StartSolid and util.IsInWorld(position) ) then return position end
        end
    end
end

--- Captures physical state and weapons once, then takes the living player out of play.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:SuppressPlayer(client, entry)
    entry.restore = {
        moveType = client:GetMoveType(),
        collisionGroup = client:GetCollisionGroup(),
        solid = client:GetSolid(),
        bNotSolid = bit.band(client:GetSolidFlags(), FSOLID_NOT_SOLID) != 0,
        bNoDraw = client:GetNoDraw(),
        bNoShadow = client:IsEffectActive(EF_NOSHADOW),
        bNoTarget = client:IsFlagSet(FL_NOTARGET),
    }
    entry.position = client:GetPos()
    entry.safePosition = client:GetPos()
    entry.character = client:GetCharacter()
    entry.weapons = {}
    entry.ammo = client:GetAmmo()

    local active = client:GetActiveWeapon()
    entry.activeWeapon = IsValid(active) and active:GetClass() or nil

    for _, weapon in ipairs(client:GetWeapons()) do
        entry.weapons[#entry.weapons + 1] = {
            class = weapon:GetClass(),
            clip1 = weapon:Clip1(),
            clip2 = weapon:Clip2(),
        }
    end

    if ( istable(entry.character) ) then entry.character:CaptureWeaponClips() end

    client:StripWeapons()
    self:ApplySuppression(client)
    client:SetWeaponRaised(false)
end

--- Applies the physical constraints of a living attachment without replacing its restoration snapshot or weapons.
---@realm server
---@param client Player
function marauth.ragdoll:ApplySuppression(client)
    if ( !client:GetNoDraw() ) then client:SetNoDraw(true) end
    if ( !client:IsEffectActive(EF_NOSHADOW) ) then client:DrawShadow(false) end
    if ( bit.band(client:GetSolidFlags(), FSOLID_NOT_SOLID) == 0 ) then client:SetNotSolid(true) end
    if ( client:GetCollisionGroup() != COLLISION_GROUP_WORLD ) then client:SetCollisionGroup(COLLISION_GROUP_WORLD) end
    if ( client:GetMoveType() != MOVETYPE_NONE ) then client:SetMoveType(MOVETYPE_NONE) end
    if ( !client:IsFlagSet(FL_NOTARGET) ) then client:SetNoTarget(true) end
end

--- Maintains suppression only while the same living player owns an active body.
---@realm server
---@param client Player
---@return boolean bAttached
function marauth.ragdoll:MaintainPlayer(client)
    if ( !IsValid(client) or !client:IsPlayer() or !client:Alive() ) then return false end

    local entry = self.active[client:SteamID64()]
    if ( !entry or !IsValid(entry.body) ) then return false end

    self:ApplySuppression(client)

    return true
end

--- Restores the physical snapshot without moving the player or giving weapons.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:RestorePlayer(client, entry)
    local restore = entry.restore
    client:SetNoDraw(restore.bNoDraw)
    client:DrawShadow(!restore.bNoShadow)
    client:SetSolid(restore.solid)
    client:SetNotSolid(restore.bNotSolid)
    client:SetCollisionGroup(restore.collisionGroup)
    client:SetMoveType(restore.moveType)
    client:SetNoTarget(restore.bNoTarget)
end

--- Reapplies saved clips and reserve ammunition only while this recovery still owns the player's loadout.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:ApplyWeaponSnapshot(client, entry)
    if ( self.recoveries[client:SteamID64()] != entry or !client:Alive() ) then return end
    if ( client:GetCharacter() != entry.character or self:IsRagdolled(client) ) then return end

    for _, saved in ipairs(entry.weapons) do
        local weapon = client:GetWeapon(saved.class)
        if ( !IsValid(weapon) or entry.restoredWeapons[saved.class] != weapon ) then continue end

        weapon:SetClip1(saved.clip1)
        weapon:SetClip2(saved.clip2)
    end

    client:RemoveAllAmmo()

    for ammoType, count in pairs(entry.ammo) do
        client:SetAmmo(count, ammoType)
    end
end

--- Returns saved weapons without respawning or reapplying a character loadout.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:RestoreWeapons(client, entry)
    self.recoveries[client:SteamID64()] = entry
    entry.restoredWeapons = {}

    for _, saved in ipairs(entry.weapons) do
        local weapon = client:GetWeapon(saved.class)
        if ( !IsValid(weapon) ) then weapon = client:Give(saved.class, true) end
        entry.restoredWeapons[saved.class] = weapon
    end

    self:ApplyWeaponSnapshot(client, entry)
    if ( entry.activeWeapon and client:HasWeapon(entry.activeWeapon) ) then client:SelectWeapon(entry.activeWeapon) end

    client:CreateTimer("ragdoll.weapons", 0, 1, function(player)
        marauth.ragdoll:ApplyWeaponSnapshot(player, entry)

        if ( marauth.ragdoll.recoveries[player:SteamID64()] == entry ) then
            marauth.ragdoll.recoveries[player:SteamID64()] = nil
        end
    end)
end

--- Follows a living body and records a safe fallback for unexpected removal.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:FollowBody(client, entry)
    if ( self.active[client:SteamID64()] != entry or !IsValid(entry.body) ) then return end
    if ( !self:MaintainPlayer(client) ) then return end

    entry.position = entry.body:GetPos()
    local safe = self:FindRestorePosition(client, entry.position, entry.body)
    if ( safe ) then entry.safePosition = safe end
    client:SetPos(entry.position)
end

--- Attaches a living player to a body; repeat calls update policy without replacing the body or snapshot. A new attachment fires `OnPlayerRagdolled(client, body, reason)`, and is first offered to `CanPlayerRagdoll(client, reason, options)`, return false to refuse (the call returns nil).
---@realm server
---@param client Player
---@param options? marauth.ragdoll.Options
---@return Entity|nil
function marauth.ragdoll:Ragdoll(client, options)
    if ( !IsValid(client) or !client:IsPlayer() or !client:Alive() ) then return nil end
    if ( options != nil and !istable(options) ) then return nil end

    options = options or {}
    local steamID64 = client:SteamID64()
    local entry = self.active[steamID64]
    local reason = isstring(options.reason) and options.reason != "" and options.reason or "generic"

    if ( entry and hook.Run("CanChangePlayerRagdollReason", client, entry.reason, reason) == false ) then return nil end
    if ( !entry and hook.Run("CanPlayerRagdoll", client, reason, options) == false ) then return nil end

    local bAttached = !entry

    if ( !entry ) then
        if ( client:InVehicle() ) then return nil end

        local body = self:Create(client, options.dmginfo, 0)
        if ( !IsValid(body) ) then return nil end

        client:LeaveSequence()

        if ( !IsValid(client) or !client:Alive() ) then
            SafeRemoveEntity(body)
            return nil
        end

        entry = { body = body }
        self:SuppressPlayer(client, entry)
        self.active[steamID64] = entry
        self:WatchImpacts(client, entry)
        self.recoveries[steamID64] = nil
        client:RemoveTimer("ragdoll.weapons")
        marauth.interaction:Cancel(client, MARAUTH_USE_CANCEL_REASON_DIED)
    end

    entry.reason = reason
    entry.recovery = {}
    local recovery = entry.recovery
    entry.body:SetSyncVar("ragdoll.active", true)
    client:SetSyncVar("ragdoll.body", entry.body:EntIndex())
    client:SetSyncVar("ragdoll.reason", reason)
    self:SetLifetime(entry.body, 0)
    client:RemoveTimer("ragdoll.recover")
    local duration = isnumber(options.duration) and math.max(0, options.duration) or 0
    client:SetSyncVar("ragdoll.deadline", duration > 0 and CurTime() + duration or 0)

    client:CreateTimer("ragdoll.follow", 0.25, 0, function(player)
        marauth.ragdoll:FollowBody(player, entry)
    end)

    if ( isnumber(options.duration) and options.duration > 0 ) then
        client:CreateTimer("ragdoll.recover", options.duration, 1, function(player)
            marauth.ragdoll:RecoverTimed(player, entry, recovery)
        end)
    end

    self:MaintainPlayer(client)

    if ( bAttached ) then
        hook.Run("OnPlayerRagdolled", client, entry.body, reason)
    end

    return entry.body
end

--- Retries timed recovery while space is obstructed and the original request still owns the attachment.
---@realm server
---@param client Player
---@param entry table
---@param recovery table
function marauth.ragdoll:RecoverTimed(client, entry, recovery)
    if ( self.active[client:SteamID64()] != entry or entry.recovery != recovery ) then return end
    if ( self:Restore(client) ) then return end

    client:CreateTimer("ragdoll.recover", 0.5, 1, function(player)
        marauth.ragdoll:RecoverTimed(player, entry, recovery)
    end)
end

--- Clears attachment state before any body removal or lifecycle notification can reenter the service.
---@realm server
---@param client Player
---@return table|nil
function marauth.ragdoll:Release(client)
    local steamID64 = client:SteamID64()
    local entry = self.active[steamID64]
    self.active[steamID64] = nil
    self.recoveries[steamID64] = nil
    client:RemoveTimer("ragdoll.follow")
    client:RemoveTimer("ragdoll.recover")
    client:RemoveTimer("ragdoll.weapons")
    client:SetSyncVar("ragdoll.body", 0)
    client:SetSyncVar("ragdoll.reason", "")
    client:SetSyncVar("ragdoll.deadline", 0)

    if ( entry and IsValid(entry.body) ) then
        entry.body:SetSyncVar("ragdoll.active", false)
    end

    if ( entry ) then hook.Run("OnPlayerRagdollReleased", client, entry.body, entry.reason) end

    return entry
end

--- Recovers a living player if there is space to stand; blocked recovery leaves all state intact.
---@realm server
---@param client Player
---@return boolean
function marauth.ragdoll:Restore(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end

    local entry = self.active[client:SteamID64()]
    if ( !entry or !IsValid(entry.body) ) then return false end
    if ( hook.Run("CanPlayerRestoreRagdoll", client, entry.body, entry.reason) == false ) then return false end

    local position = self:FindRestorePosition(client, entry.body:GetPos(), entry.body)
    if ( !position ) then return false end

    local velocity = entry.body:GetVelocity()
    self:Release(client)
    self:RestorePlayer(client, entry)
    client:SetPos(position)
    client:SetLocalVelocity(velocity)
    self:RestoreWeapons(client, entry)
    self:Remove(client)
    hook.Run("OnPlayerRagdollRestored", client, entry.reason)

    return true
end

--- Promotes an existing living body in place or creates the corpse for an ordinary death.
---@realm server
---@param client Player
---@param dmginfo? CTakeDamageInfo
---@return Entity|nil
function marauth.ragdoll:MakeCorpse(client, dmginfo)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    if ( self.bCleaning ) then return nil end

    local steamID64 = client:SteamID64()
    local entry = self.active[steamID64]
    if ( self.deaths[steamID64] ) then return self:Get(client) end

    self.deaths[steamID64] = true

    if ( !entry ) then
        self:Release(client)
        local body = self:Create(client, dmginfo)
        if ( IsValid(body) ) then hook.Run("OnPlayerCorpseFinalized", client, body, dmginfo) end
        return body
    end

    local body = entry.body
    self:Release(client)
    self:RestorePlayer(client, entry)

    if ( !IsValid(body) ) then
        body = self:Create(client, dmginfo)
        if ( IsValid(body) ) then hook.Run("OnPlayerCorpseFinalized", client, body, dmginfo) end
        return body
    end

    self:SetLifetime(body, MARAUTH_CONFIG_RAGDOLL_LIFETIME)
    hook.Run("OnPlayerRagdollBecameCorpse", client, body, entry.reason, dmginfo)
    hook.Run("OnPlayerCorpseFinalized", client, body, dmginfo)

    return body
end

--- Discards a living attachment without restoring weapons or changing the player's position.
---@realm server
---@param client Player
function marauth.ragdoll:Reset(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end

    local entry = self:Release(client)
    if ( !entry ) then return end

    self:RestorePlayer(client, entry)
    self:Remove(client)
end
