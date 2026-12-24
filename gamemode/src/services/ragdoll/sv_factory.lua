---@class marauth.ragdoll
--- Player body factory. Builds a `prop_ragdoll` that reproduces the exact state a player was in when they died (model, skin, bodygroups, materials, colour, flexes, bone manipulations, animation pose, per-bone pose and velocity) and tracks one corpse per player.
---@realm server
---@field corpses table SteamID64 -> corpse entity, for every player corpse currently in the world.
marauth.ragdoll = marauth.ragdoll or {}
marauth.ragdoll.corpses = marauth.ragdoll.corpses or {}

local VECTOR_ONE = Vector(1, 1, 1)

--- Copies the flex (face pose) state of one entity onto another. Split out from `CopyAppearance` because spawning the ragdoll resets its flex state, so this has to run again afterwards.
---@realm server
---@param source Entity Entity to read the flexes from.
---@param target Entity Entity receiving them.
function marauth.ragdoll:CopyFlexes(source, target)
    if ( !IsValid(source) or !IsValid(target) ) then return end

    target:SetFlexScale(source:GetFlexScale())

    for i = 0, source:GetFlexNum() - 1 do
        local weight = source:GetFlexWeight(i)
        if ( weight != 0 ) then
            target:SetFlexWeight(i, weight)
        end
    end
end

--- Copies every per-bone manipulation (scale, position, angle, jiggle) from one entity to another. Both must share a model for the indices to line up. Only non-default manipulations are written so untouched skeletons stay untouched.
---@realm server
---@param source Entity Entity to read the manipulations from.
---@param target Entity Entity receiving them.
function marauth.ragdoll:CopyBoneManipulations(source, target)
    if ( !IsValid(source) or !IsValid(target) ) then return end

    for i = 0, source:GetBoneCount() - 1 do
        local scale = source:GetManipulateBoneScale(i)
        if ( scale != VECTOR_ONE ) then
            target:ManipulateBoneScale(i, scale)
        end

        local position = source:GetManipulateBonePosition(i)
        if ( position != vector_origin ) then
            target:ManipulateBonePosition(i, position)
        end

        local angles = source:GetManipulateBoneAngles(i)
        if ( angles != angle_zero ) then
            target:ManipulateBoneAngles(i, angles)
        end

        local jiggle = source:GetManipulateBoneJiggle(i)
        if ( jiggle != 0 ) then
            target:ManipulateBoneJiggle(i, jiggle)
        end
    end
end

--- Mirrors every visual property of `source` onto `target`: skin, all bodygroups, model scale, colour and render mode, material and submaterial overrides, playermodel colour, flexes, and bone manipulations. Meant to run before `Spawn` so the engine builds the ragdoll from the same studio state the player was rendered with.
---@realm server
---@param source Entity Entity to read the appearance from (usually the dying player).
---@param target Entity Entity receiving the appearance (usually the corpse).
function marauth.ragdoll:CopyAppearance(source, target)
    if ( !IsValid(source) or !IsValid(target) ) then return end

    target:SetSkin(source:GetSkin())

    for i = 0, source:GetNumBodyGroups() - 1 do
        target:SetBodygroup(i, source:GetBodygroup(i))
    end

    local scale = source:GetModelScale()
    if ( scale != 1 ) then
        target:SetModelScale(scale, 0)
    end

    target:SetColor(source:GetColor())
    target:SetRenderMode(source:GetRenderMode())

    local material = source:GetMaterial()
    if ( material != "" ) then
        target:SetMaterial(material)
    end

    local materials = source:GetMaterials()
    for i = 1, math.min(#materials, 32) do
        local subMaterial = source:GetSubMaterial(i - 1)
        if ( subMaterial != "" ) then
            target:SetSubMaterial(i - 1, subMaterial)
        end
    end

    if ( isfunction(source.GetPlayerColor) and isfunction(target.GetPlayerColor) ) then
        target:SetPlayerColor(source:GetPlayerColor())
    end

    local proxyColors = isfunction(source.GetSyncVar) and source:GetSyncVar(MARAUTH_APPEARANCE_SYNCVAR_PROXY_COLORS) or nil
    if ( istable(proxyColors) and isfunction(target.SetSyncVar) ) then
        target:SetSyncVar(MARAUTH_APPEARANCE_SYNCVAR_PROXY_COLORS, proxyColors)
    end

    self:CopyBoneManipulations(source, target)
    self:CopyFlexes(source, target)
end

--- Poses `target`'s physics bones to match `source`'s current skeleton and hands every bone the same velocity, so the corpse starts exactly where the player's animation left it instead of snapping to a T-pose at the entity origin.
---@realm server
---@param source Entity Entity to read the skeleton from (usually the dying player).
---@param target Entity Ragdoll to pose. Must already be spawned.
---@param velocity? Vector Velocity applied to every physics bone. Defaults to no velocity.
function marauth.ragdoll:CopyPose(source, target, velocity)
    if ( !IsValid(source) or !IsValid(target) ) then return end

    velocity = velocity or vector_origin

    for i = 0, target:GetPhysicsObjectCount() - 1 do
        local physObj = target:GetPhysicsObjectNum(i)
        if ( !IsValid(physObj) ) then continue end

        local bone = target:TranslatePhysBoneToBone(i)
        if ( isnumber(bone) and bone >= 0 ) then
            local matrix = source:GetBoneMatrix(bone)
            if ( matrix ) then
                physObj:SetPos(matrix:GetTranslation())
                physObj:SetAngles(matrix:GetAngles())
            else
                local position, angles = source:GetBonePosition(bone)
                if ( position ) then
                    physObj:SetPos(position)
                    physObj:SetAngles(angles or angle_zero)
                end
            end
        end

        physObj:SetVelocity(velocity)
        physObj:Wake()
    end
end

--- Returns the physics object of `ragdoll` closest to a world position. Used to land the killing blow's force on the bone that was actually hit.
---@realm server
---@param ragdoll Entity The ragdoll to search.
---@param position Vector World position to measure against.
---@return PhysObj|nil physObj Nearest physics object, or nil when the ragdoll has none.
---@return number|nil index Physics bone index of that object.
function marauth.ragdoll:GetClosestPhysicsObject(ragdoll, position)
    if ( !IsValid(ragdoll) ) then return nil end

    local closest, closestIndex, closestDistance

    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physObj = ragdoll:GetPhysicsObjectNum(i)
        if ( !IsValid(physObj) ) then continue end

        local distance = physObj:GetPos():DistToSqr(position)
        if ( !closestDistance or distance < closestDistance ) then
            closest = physObj
            closestIndex = i
            closestDistance = distance
        end
    end

    return closest, closestIndex
end

--- Applies the killing blow's damage force to the corpse, offset at the hit position so the body spins the way the shot pushed it. No-op when the damage carried no force or `MARAUTH_CONFIG_RAGDOLL_FORCE_SCALE` is 0.
---@realm server
---@param ragdoll Entity The corpse.
---@param dmginfo? CTakeDamageInfo Damage that killed the player.
function marauth.ragdoll:ApplyDamageForce(ragdoll, dmginfo)
    if ( !IsValid(ragdoll) or dmginfo == nil ) then return end

    local scale = MARAUTH_CONFIG_RAGDOLL_FORCE_SCALE or 1
    if ( scale == 0 ) then return end

    local force = dmginfo:GetDamageForce()
    if ( force:IsZero() ) then return end

    local position = dmginfo:GetDamagePosition()
    local physObj = position:IsZero() and ragdoll:GetPhysicsObject() or self:GetClosestPhysicsObject(ragdoll, position)
    if ( !IsValid(physObj) ) then return end

    if ( position:IsZero() ) then
        position = physObj:GetPos()
    end

    physObj:ApplyForceOffset(force * scale, position)
end

--- Builds the corpse for a player. Replaces any corpse they already own (mirroring `Player:CreateRagdoll`), reproduces their appearance and pose, carries their velocity plus the killing blow's force, and schedules removal after `MARAUTH_CONFIG_RAGDOLL_LIFETIME`. Fires `OnPlayerRagdollCreated` once the corpse is live.
---@realm server
---@param client Player Player that died.
---@param dmginfo? CTakeDamageInfo Damage that killed them, used for the death punch.
---@param lifetime? number Seconds before automatic removal. Defaults to `MARAUTH_CONFIG_RAGDOLL_LIFETIME`; pass 0 when the caller owns removal itself (a downed body outlives any fixed lifetime).
---@return Entity|nil ragdoll The spawned corpse, or nil when the player has no ragdoll-capable model.
function marauth.ragdoll:Create(client, dmginfo, lifetime)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    local active = self:GetBody(client)
    if ( IsValid(active) ) then return active end

    local model = client:GetModel()
    if ( !isstring(model) or model == "" or !util.IsValidRagdoll(model) ) then
        marauth.util:PrintWarning("[ragdoll] Create: \"" .. tostring(model) .. "\" is not a ragdoll-capable model, no corpse spawned for " .. client:SteamName())
        return nil
    end

    local ragdoll = ents.Create("prop_ragdoll")
    if ( !IsValid(ragdoll) ) then
        marauth.util:PrintWarning("[ragdoll] Create: ents.Create returned an invalid entity")
        return nil
    end

    ragdoll:SetModel(model)
    ragdoll:SetPos(client:GetPos())
    ragdoll:SetAngles(Angle(0, client:EyeAngles().y, 0))

    self:CopyAppearance(client, ragdoll)

    local sequence = client:GetSequence()
    if ( isnumber(sequence) and sequence >= 0 ) then
        ragdoll:SetSequence(sequence)
        ragdoll:SetCycle(client:GetCycle())
        ragdoll:SetPlaybackRate(0)
    end

    ragdoll:Spawn()
    if ( !IsValid(ragdoll) ) then return nil end

    ragdoll:Activate()
    ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)

    self:CopyFlexes(client, ragdoll)

    self:CopyPose(client, ragdoll, client:GetVelocity() * (MARAUTH_CONFIG_RAGDOLL_VELOCITY_SCALE or 1))
    self:ApplyDamageForce(ragdoll, dmginfo)

    self:Remove(client)

    local steamID64 = client:SteamID64()
    ragdoll.marauthOwner = steamID64
    self.corpses[steamID64] = ragdoll

    ragdoll:SetSyncVar("ragdoll.owner", steamID64)
    ragdoll:SetSyncVar("ragdoll.name", client:GetName())

    if ( !isnumber(lifetime) ) then lifetime = MARAUTH_CONFIG_RAGDOLL_LIFETIME or 0 end
    self:SetLifetime(ragdoll, lifetime)

    hook.Run("OnPlayerRagdollCreated", client, ragdoll, dmginfo)

    return ragdoll
end

--- Returns the corpse a player currently owns.
---@realm server
---@param client Player Player to look up.
---@return Entity|nil ragdoll The corpse, or nil when they have none in the world.
function marauth.ragdoll:Get(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    return self:GetBySteamID64(client:SteamID64())
end

--- Returns the corpse owned by a SteamID64, so a disconnected player's body can still be resolved. Prunes the registry entry when the corpse is gone.
---@realm server
---@param steamID64 string SteamID64 of the owner.
---@return Entity|nil ragdoll The corpse, or nil when there is none.
function marauth.ragdoll:GetBySteamID64(steamID64)
    local ragdoll = self.corpses[steamID64]
    if ( !IsValid(ragdoll) ) then
        self.corpses[steamID64] = nil
        return nil
    end

    return ragdoll
end

--- Removes the corpse a player owns, if any.
---@realm server
---@param client Player Owner whose corpse should be removed.
function marauth.ragdoll:Remove(client)
    local ragdoll = self:Get(client)
    if ( !IsValid(ragdoll) ) then return end

    self.corpses[client:SteamID64()] = nil
    SafeRemoveEntity(ragdoll)
end

--- Removes every tracked corpse and empties the registry. Also the safe way to drop entries left over from a map cleanup, where the entities are already gone.
---@realm server
function marauth.ragdoll:Clear()
    local bCleaning = self.bCleaning
    self.bCleaning = true
    local corpses = self.corpses
    self.corpses = {}

    for _, ragdoll in pairs(corpses) do
        SafeRemoveEntity(ragdoll)
    end

    self.bCleaning = bCleaning
end
