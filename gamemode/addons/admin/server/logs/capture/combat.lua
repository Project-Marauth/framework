--- Records fighting and being hurt. Damage is the one signal that fires on every hit, so it only ever adds to a running total between two people, written once the exchange goes quiet.
---@realm server

local logs = marauth.admin.logs

local DAMAGE_WINDOW = 5
local NPC_KILL_WINDOW = 10
local RAGDOLL_THROTTLE = 10
local SEARCH_THROTTLE = 10
local FALL_THROTTLE = 10
local DRAG_THROTTLE = 30

--- Records a death, naming the victim and whoever killed them, which also files it on the killer's history.
---@realm server
---@param victim Player
---@param inflictor Entity
---@param attacker Entity
function logs:OnPlayerDeathLogged(victim, inflictor, attacker)
    if ( !self:IsHuman(victim) ) then return end

    if ( attacker == victim ) then
        local payload = self:Snapshot(victim)
        payload.suicide = true
        self:Add("death", payload)
        return
    end

    local payload = self:AddAttacker(self:Snapshot(victim), attacker)

    if ( IsValid(inflictor) and inflictor != attacker and !inflictor:IsPlayer() ) then
        payload.weapon = inflictor:GetClass()
    elseif ( IsValid(attacker) and attacker:IsPlayer() and IsValid(attacker:GetActiveWeapon()) ) then
        payload.weapon = attacker:GetActiveWeapon():GetClass()
    end

    self:Add("death", payload)
end

--- Opens the running damage total from one person to another.
---@realm server
---@param attacker Player
---@param victim Player
---@return table payload
function logs:OpenDamageRecord(attacker, victim)
    local payload = self:AddTarget(self:Snapshot(attacker), victim)
    payload.damage = 0
    payload.hits = 0

    return payload
end

--- Adds a landed hit to the running total between two people.
---@realm server
---@param target Entity
---@param dmginfo CTakeDamageInfo
---@param bTaken boolean Whether the damage landed.
function logs:OnDamageLogged(target, dmginfo, bTaken)
    if ( !bTaken or !self:IsHuman(target) ) then return end

    local attacker = dmginfo:GetAttacker()
    if ( attacker == target or !self:IsHuman(attacker) ) then return end

    local damage = math.Round(dmginfo:GetDamage())
    if ( damage <= 0 ) then return end

    local key = attacker:SteamID64() .. ":" .. target:SteamID64()
    local payload = self:Coalesce("pvp_damage", key, DAMAGE_WINDOW, function()
        return logs:OpenDamageRecord(attacker, target)
    end)

    payload.damage = payload.damage + damage
    payload.hits = payload.hits + 1
end

--- Counts an NPC killed by a player.
---@realm server
---@param npc Entity
---@param attacker Entity
function logs:OnNPCKilledLogged(npc, attacker)
    if ( !IsValid(npc) or !self:IsHuman(attacker) ) then return end

    local class = npc:GetClass()
    local payload = self:Coalesce("npc_killed", attacker:SteamID64(), NPC_KILL_WINDOW, function()
        local record = logs:Snapshot(attacker)
        record.npcClass = class
        record.count = 0

        return record
    end)

    payload.count = payload.count + 1
end

--- Records a player going down, naming whoever put them there.
---@realm server
---@param client Player
---@param body Entity
---@param dmginfo? CTakeDamageInfo
---@param seconds number Bleedout length.
function logs:OnPlayerDownedLogged(client, body, dmginfo, seconds)
    if ( !self:IsHuman(client) ) then return end

    local attacker = dmginfo and dmginfo.GetAttacker and dmginfo:GetAttacker() or nil
    local payload = self:AddAttacker(self:Snapshot(client), attacker != client and attacker or nil)
    payload.bleedoutSeconds = tonumber(seconds)
    self:Add("player_downed", payload)
end

--- Records a downed player dying, telling a finishing blow from a bleedout.
---@realm server
---@param client Player
---@param attacker Entity|nil
---@param bExecuted boolean
function logs:OnNearDeathExpiredLogged(client, attacker, bExecuted)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:AddAttacker(self:Snapshot(client), attacker != client and attacker or nil)
    payload.executed = bExecuted == true
    self:Add("near_death_ended", payload)
end

--- Records medical help given to a downed player, from the medic's side so it reads on both histories.
---@realm server
---@param id string Log type id.
---@param client Player The casualty.
---@param medic Player|nil
---@param definition table|nil Item used.
function logs:RecordTreatment(id, client, medic, definition)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:AddTarget(self:StaffRecord(medic), client)

    if ( istable(definition) ) then
        self:AddItem(payload, definition, 1)
    end

    self:Add(id, payload)
end

--- Records a knock into a ragdoll. The near-death body is left out, because going down has its own record.
---@realm server
---@param client Player
---@param body Entity
---@param reason string
function logs:OnPlayerRagdolledLogged(client, body, reason)
    if ( reason == "nearDeath" or !self:IsHuman(client) ) then return end
    if ( !self:Throttle("player_ragdolled:" .. client:SteamID64(), RAGDOLL_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    payload.reason = tostring(reason)
    self:Add("player_ragdolled", payload)
end

--- Records a search of a body, filed on the history of whoever it belongs to.
---@realm server
---@param client Player
---@param body Entity
---@param record table Storage record opened on the body.
function logs:OnBodySearchedLogged(client, body, record)
    if ( !self:IsHuman(client) ) then return end
    if ( !self:Throttle("corpse_searched:" .. client:SteamID64() .. ":" .. record:GetID(), SEARCH_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    self:AddTarget(payload, marauth.ragdoll:GetOwner(body))
    payload.recordId = record:GetID()
    self:Add("corpse_searched", payload)
end

--- Records a landing that hurt.
---@realm server
---@param client Player
---@param damage number
---@param speed number Speed on landing.
function logs:OnFallDamageLogged(client, damage, speed)
    if ( !self:IsHuman(client) ) then return end
    if ( !self:Throttle("fall_damage:" .. client:SteamID64(), FALL_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    payload.damage = math.Round(tonumber(damage) or 0)
    payload.speed = math.Round(tonumber(speed) or 0)
    self:Add("fall_damage", payload)
end

--- Records someone taking hold of a restrained person to pull them along.
---@realm server
---@param client Player
---@param target Player
function logs:OnDragStartedLogged(client, target)
    if ( !self:IsHuman(client) or !self:IsHuman(target) ) then return end
    if ( !self:Throttle("player_dragged:" .. client:SteamID64() .. ":" .. target:SteamID64(), DRAG_THROTTLE) ) then return end

    self:Add("player_dragged", self:AddTarget(self:Snapshot(client), target))
end

logs:Listen("PlayerDeath", "combat.death", function(victim, inflictor, attacker)
    logs:OnPlayerDeathLogged(victim, inflictor, attacker)
end)

logs:Listen("PostEntityTakeDamage", "combat.damage", function(target, dmginfo, bTaken)
    logs:OnDamageLogged(target, dmginfo, bTaken)
end)

logs:Listen("OnNPCKilled", "combat.npc", function(npc, attacker)
    logs:OnNPCKilledLogged(npc, attacker)
end)

logs:Listen("OnPlayerNearDeath", "combat.downed", function(client, body, dmginfo, seconds)
    logs:OnPlayerDownedLogged(client, body, dmginfo, seconds)
end)

logs:Listen("OnPlayerNearDeathExpired", "combat.expired", function(client, attacker, bExecuted)
    logs:OnNearDeathExpiredLogged(client, attacker, bExecuted)
end)

logs:Listen("OnPlayerStabilised", "combat.stabilised", function(client, medic, definition)
    logs:RecordTreatment("player_stabilised", client, medic, definition)
end)

logs:Listen("OnPlayerRevived", "combat.revived", function(client, medic, definition)
    logs:RecordTreatment("player_revived", client, medic, definition)
end)

logs:Listen("OnPlayerRagdolled", "combat.ragdolled", function(client, body, reason)
    logs:OnPlayerRagdolledLogged(client, body, reason)
end)

logs:Listen("OnPlayerSearchedBody", "combat.searched", function(client, body, record)
    logs:OnBodySearchedLogged(client, body, record)
end)

logs:Listen("OnPlayerFallDamage", "combat.fall", function(client, damage, speed)
    logs:OnFallDamageLogged(client, damage, speed)
end)

logs:Listen("OnPlayerDragStarted", "combat.drag", function(client, target)
    logs:OnDragStartedLogged(client, target)
end)
