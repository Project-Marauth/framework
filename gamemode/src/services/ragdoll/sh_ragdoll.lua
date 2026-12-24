---@class marauth.ragdoll
--- Shared queries for player bodies and reversible ragdoll state.
marauth.ragdoll = marauth.ragdoll or {}

--- Returns whether an entity is a service-owned player body.
---@realm shared
---@param entity Entity
---@return boolean
function marauth.ragdoll:IsPlayerRagdoll(entity)
    return IsValid(entity) and entity:GetSyncVar("ragdoll.owner", "") != ""
end

--- Resolves a body's connected owner, including owners of death corpses.
---@realm shared
---@param entity Entity
---@return Player|nil
function marauth.ragdoll:GetOwner(entity)
    if ( !self:IsPlayerRagdoll(entity) ) then return nil end

    local owner = marauth.util:GetPlayerBySteamID64(entity:GetSyncVar("ragdoll.owner", ""))

    return IsValid(owner) and owner or nil
end

--- Resolves the active living body and verifies its ownership and attachment.
---@realm shared
---@param client Player
---@return Entity|nil
function marauth.ragdoll:GetBody(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    local index = tonumber(client:GetSyncVar("ragdoll.body", 0)) or 0
    if ( index <= 0 ) then return nil end

    local body = Entity(index)
    if ( !IsValid(body) or body:GetSyncVar("ragdoll.owner", "") != client:SteamID64() ) then return nil end
    if ( body:GetSyncVar("ragdoll.active", false) != true ) then return nil end

    return body
end

--- Returns whether a player is ragdolled, including while the body is still being replicated.
---@realm shared
---@param client Player
---@return boolean
function marauth.ragdoll:IsRagdolled(client)
    return IsValid(client) and client:IsPlayer() and client:GetSyncVar("ragdoll.reason", "") != ""
end

--- Returns seconds until timed recovery, or nil for an indefinite or inactive attachment.
---@realm shared
---@param client Player
---@return number|nil
function marauth.ragdoll:GetTimeRemaining(client)
    if ( !self:IsRagdolled(client) ) then return nil end

    local deadline = tonumber(client:GetSyncVar("ragdoll.deadline", 0)) or 0
    if ( deadline <= 0 ) then return nil end

    return math.max(0, deadline - CurTime())
end

--- Reads the body's eye orientation, falling back to its head bone or the supplied view angles.
---@realm shared
---@param body Entity
---@param fallback Angle
---@return Angle
function marauth.ragdoll:GetBodyEyeAngles(body, fallback)
    if ( !IsValid(body) ) then return fallback end

    body:SetupBones()

    local attachment = body:LookupAttachment("eyes")
    if ( isnumber(attachment) and attachment > 0 ) then
        local data = body:GetAttachment(attachment)
        if ( istable(data) and isangle(data.Ang) ) then return data.Ang end
    end

    local bone = body:LookupBone("ValveBiped.Bip01_Head1")
    if ( bone ) then
        local matrix = body:GetBoneMatrix(bone)
        if ( matrix ) then return matrix:GetAngles() end
    end

    return fallback
end

--- Resolves the eye position on a downed body, through four fallbacks in descending order of reliability. The model's own `eyes` attachment is the right answer when it has one. Failing that the head's physics object is asked directly, because on a ragdoll the physics is what actually moves and the bone matrix only follows it. `GetBonePosition` is third: on a client-side ragdoll it frequently just hands back the entity origin, which is why its result is only trusted when it differs from that. The origin plus a lying-down nudge is the last resort.
---@realm shared
---@param body Entity The ragdoll.
---@return Vector position
function marauth.ragdoll:GetBodyEyePos(body)
    if ( !IsValid(body) ) then return Vector(0, 0, 0) end

    body:SetupBones()

    local attachment = body:LookupAttachment("eyes")
    if ( isnumber(attachment) and attachment > 0 ) then
        local data = body:GetAttachment(attachment)
        if ( istable(data) and isvector(data.Pos) ) then return data.Pos end
    end

    local bone = body:LookupBone("ValveBiped.Bip01_Head1")
    if ( bone ) then
        local physBone = body:TranslateBoneToPhysBone(bone)
        if ( isnumber(physBone) and physBone >= 0 ) then
            local physics = body:GetPhysicsObjectNum(physBone)
            if ( IsValid(physics) ) then return physics:GetPos() end
        end

        local position = body:GetBonePosition(bone)
        if ( isvector(position) and position != body:GetPos() ) then return position end
    end

    return body:GetPos() + Vector(0, 0, 16)
end
