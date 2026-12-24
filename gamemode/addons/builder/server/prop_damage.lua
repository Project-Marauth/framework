local BUILDER = marauth.builder

local RESPAWN_RETRY_DELAY = 5

local PHYSICS_PROP_CLASSES = {
    prop_physics = true,
    prop_physics_multiplayer = true,
}

--- Returns the authored damage settings of a placed physics prop, read from the layout rather than the live entity so an edit applies at once.
---@param entity Entity
---@return table|nil config The record's `config`: `bUnbreakable`, `health` and `respawnTime`.
---@return table|nil record
function BUILDER:GetPropDamageSettings(entity)
    if ( !IsValid(entity) or !entity.marauthBuilderID or !PHYSICS_PROP_CLASSES[entity:GetClass()] ) then
        return
    end

    local record = self.layout and self.layout.placements[entity.marauthBuilderID]
    if ( !record or !istable(record.config) ) then
        return
    end

    return record.config, record
end

--- Gives a freshly spawned placed prop its authored health. A health of 0 leaves the model's own break behaviour untouched.
---@param entity Entity
---@param record table
function BUILDER:ApplyPropHealth(entity, record)
    if ( !IsValid(entity) or !PHYSICS_PROP_CLASSES[entity:GetClass()] or !istable(record.config) ) then
        return
    end

    local health = tonumber(record.config.health) or 0
    if ( health <= 0 ) then
        return
    end

    entity:SetMaxHealth(health)
    entity:SetHealth(health)
end

--- Swallows all damage to unbreakable props and runs authored health itself, breaking the prop when it runs out. The engine never sees damage to a prop with authored health, so a model that is normally indestructible can still be broken.
---@param entity Entity
---@param dmginfo CTakeDamageInfo
---@return boolean|nil bBlock
function BUILDER:HandlePropDamage(entity, dmginfo)
    local config = self:GetPropDamageSettings(entity)
    if ( !config ) then
        return
    end

    if ( config.bUnbreakable ) then
        return true
    end

    local health = tonumber(config.health) or 0
    if ( health <= 0 ) then
        return
    end

    if ( entity.bMarauthBuilderBroken ) then
        return true
    end

    local remaining = entity:Health() - dmginfo:GetDamage()
    entity:SetHealth(math.max(0, math.ceil(remaining)))

    if ( remaining <= 0 ) then
        local attacker = dmginfo:GetAttacker()
        entity.bMarauthBuilderBroken = true
        entity:Fire("Break", "", 0, IsValid(attacker) and attacker or nil)
    end

    return true
end

--- Returns the timer that brings one broken placement back.
---@param id string
---@return string
local function RespawnTimerName(id)
    return "marauth.builder.prop_respawn:" .. tostring(id)
end

--- Schedules a broken placed prop to come back after its authored respawn time. Props without one stay broken until the layout is next restored.
---@param entity Entity
function BUILDER:QueuePropRespawn(entity)
    local config, record = self:GetPropDamageSettings(entity)
    local delay = config and tonumber(config.respawnTime) or 0
    if ( delay <= 0 ) then
        return
    end

    local id = record.id
    timer.Create(RespawnTimerName(id), delay, 1, function()
        self:RespawnProp(id)
    end)
end

--- Returns whether a living player or NPC stands inside a prop's bounds, where spawning it would trap them.
---@param entity Entity
---@return boolean
function BUILDER:IsPropRespawnBlocked(entity)
    local mins, maxs = entity:WorldSpaceAABB()

    for _, other in ipairs(ents.FindInBox(mins, maxs)) do
        if ( other:IsPlayer() and other:Alive() or other:IsNPC() ) then
            return true
        end
    end

    return false
end

--- Brings back a broken placement from its authored record, as long as it is still in the layout, on an enabled layer and not already standing. A spawn blocked by someone in the way retries a few seconds later. Constraints and parenting that touched the prop are rebuilt with it.
---@param id string
function BUILDER:RespawnProp(id)
    local record = self.layout and self.layout.placements[id]
    if ( !record or record.kind == "spawn" or IsValid(self.entities[id]) or !self:IsLayerEnabled(record.layer) ) then
        return
    end

    local bPrevious = self.bRestoring
    self.bRestoring = true

    local bSuccess, entity = pcall(self.SpawnRecord, self, record)
    if ( !bSuccess ) then
        self.bRestoring = bPrevious
        self.restoreErrors = self.restoreErrors or {}
        self.restoreErrors[id] = tostring(entity)
        marauth.util:PrintWarning("[Build Mode] Could not respawn a broken prop: " .. tostring(entity))
        return
    end

    if ( IsValid(entity) and self:IsPropRespawnBlocked(entity) ) then
        entity:Remove()
        self.entities[id] = nil
        self.bRestoring = bPrevious

        timer.Create(RespawnTimerName(id), RESPAWN_RETRY_DELAY, 1, function()
            self:RespawnProp(id)
        end)

        return
    end

    if ( self.restoreErrors ) then
        self.restoreErrors[id] = nil
    end

    self:RestoreConstraints({ placements = self.layout.placements, constraints = self.layout.constraints }, { [id] = true })
    self.bRestoring = bPrevious
end
