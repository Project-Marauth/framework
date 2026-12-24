--- Server-only hooks that authorise spawnmenu-driven entity creation. Every "PlayerSpawn*" hook re-checks admin so a faked client console command can't slip past the concommand gate.
---@realm server
local ADDON = ADDON

--- Whether a player may spawn a category of thing, and whether they are still under their group's limit for it. Singleplayer passes outright so solo building is never gated.
---
--- The limit is read off the player's usergroup rather than the stock `sbox_max*` convars, so two groups on the same server can carry different ceilings. A group that sets no limit falls through to `Player:CheckLimit`, which is a stub that always allows, so that category is unlimited.
---@realm server
---@param client Player The player attempting to spawn.
---@param privilegeID string Privilege gating this category.
---@param limitKey? string Limit category to count against, when one applies.
---@return boolean bAllowed True if the spawn should be permitted.
local function SpawnGate(client, privilegeID, limitKey)
    if ( game.SinglePlayer() ) then return true end
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !client:HasPrivilege(privilegeID) ) then return false end

    if ( !isstring(limitKey) ) then return true end

    local group = client:GetUsergroupData()
    local limit = istable(group) and group:GetLimit(limitKey) or nil

    if ( limit == nil ) then return client:CheckLimit(limitKey) end
    if ( limit < 0 ) then return true end

    if ( client:GetCount(limitKey) >= limit ) then
        client:LimitHit(limitKey)
        return false
    end

    return true
end

-- Every `PlayerSpawn*` hook re-checks server-side, so a faked client console command cannot slip past the concommand gate. `AddCount` / `AddCleanup` still run in the `PlayerSpawned*` hooks below so the cleanup library can wipe entities and the counts above stay honest.
function ADDON:PlayerSpawnObject(client)  return SpawnGate(client, MARAUTH_PRIV_SPAWN_PROP) end
function ADDON:PlayerSpawnProp(client)    return SpawnGate(client, MARAUTH_PRIV_SPAWN_PROP, "props") end
function ADDON:PlayerSpawnRagdoll(client) return SpawnGate(client, MARAUTH_PRIV_SPAWN_RAGDOLL, "ragdolls") end
function ADDON:PlayerSpawnEffect(client)  return SpawnGate(client, MARAUTH_PRIV_SPAWN_EFFECT, "effects") end
function ADDON:PlayerSpawnVehicle(client) return SpawnGate(client, MARAUTH_PRIV_SPAWN_VEHICLE, "vehicles") end
function ADDON:PlayerSpawnSWEP(client)    return SpawnGate(client, MARAUTH_PRIV_SPAWN_SWEP) end
function ADDON:PlayerGiveSWEP(client)     return SpawnGate(client, MARAUTH_PRIV_SPAWN_SWEP) end
function ADDON:PlayerSpawnSENT(client)    return SpawnGate(client, MARAUTH_PRIV_SPAWN_SENT, "sents") end
function ADDON:PlayerSpawnNPC(client)     return SpawnGate(client, MARAUTH_PRIV_SPAWN_NPC, "npcs") end

function ADDON:PlayerSpawnedRagdoll(client, model, ent)
    client:AddCount("ragdolls", ent)
end

function ADDON:PlayerSpawnedProp(client, model, ent)
    client:AddCount("props", ent)
end

function ADDON:PlayerSpawnedEffect(client, model, ent)
    client:AddCount("effects", ent)
end

function ADDON:PlayerSpawnedVehicle(client, ent)
    client:AddCount("vehicles", ent)
end

function ADDON:PlayerSpawnedNPC(client, ent)
    client:AddCount("npcs", ent)
end

function ADDON:PlayerSpawnedSENT(client, ent)
    client:AddCount("sents", ent)
end

function ADDON:PlayerSpawnedSWEP(client, ent)
    client:AddCount("sents", ent)
end

--- Blocks freezing of persistent entities while map persistence is enabled.
---@realm server
---@param weapon Entity The physgun weapon.
---@param phys PhysObj The physics object being frozen.
---@param ent Entity The entity being frozen.
---@param client Player The player operating the physgun.
---@return boolean|nil False to deny the freeze, nil to allow.
function ADDON:OnPhysgunFreeze(weapon, phys, ent, client)
    if ( marauth.builder and !marauth.builder:CanMove(client, ent) ) then return false end

    if ( ent:GetPersistent() and GetConVarString("sbox_persist"):Trim() != "" ) then return false end
end

--- Unfreezes all of the player's frozen objects on physgun reload and reports the count back to the client.
---@realm server
---@param weapon Entity The physgun weapon.
---@param client Player The player reloading the physgun.
function ADDON:OnPhysgunReload(weapon, client)
    local num = client:PhysgunUnfreeze()
    if ( num > 0 ) then
        client:SendLua(string.format("hook.Run('OnUnfrozeObjects', %d)", num))
    end
end

--- Prevents unfreezing persistent entities while map persistence is enabled.
---@realm server
---@param client Player The player attempting to unfreeze.
---@param entity Entity The entity being unfrozen.
---@param physobject PhysObj The physics object being unfrozen.
---@return boolean True to allow the unfreeze, false to deny it.
function ADDON:CanPlayerUnfreeze(client, entity, physobject)
    if ( marauth.builder and !marauth.builder:CanMove(client, entity) ) then return false end

    if ( entity:GetPersistent() and GetConVarString("sbox_persist"):Trim() != "" ) then return false end

    return true
end

function ADDON:PlayerUnfrozeObject(client, entity, physobject)
    local effectdata = EffectData()
    effectdata:SetOrigin(physobject:GetPos())
    effectdata:SetEntity(entity)
    util.Effect("phys_unfreeze", effectdata, true, true)
end

function ADDON:PlayerFrozeObject(client, entity, physobject)
    if ( DisablePropCreateEffect ) then return end

    local effectdata = EffectData()
    effectdata:SetOrigin(physobject:GetPos())
    effectdata:SetEntity(entity)
    util.Effect("phys_freeze", effectdata, true, true)
end

--- Re-points undo and cleanup tracking from a spawned entity to its ragdoll replacement.
---@realm server
---@param entity Entity The original entity being replaced.
---@param ragdoll Entity The ragdoll that replaces it.
function ADDON:CreateEntityRagdoll(entity, ragdoll)
    undo.ReplaceEntity(entity, ragdoll)
    cleanup.ReplaceEntity(entity, ragdoll)
end

--- Routes Source-engine button presses into the numpad library. Sandbox wires this in `gamemode/player.lua`; without it the camera / wheel / thruster / hoverball / button stools' keybinds silently never fire because their `numpad.OnDown` registrations never receive a press event.
---@realm server
---@param client Player The player who pressed the button.
---@param button number The button code that was pressed.
function ADDON:PlayerButtonDown(client, button)
    numpad.Activate(client, button)
end

--- Routes Source-engine button releases into the numpad library.
---@realm server
---@param client Player The player who released the button.
---@param button number The button code that was released.
function ADDON:PlayerButtonUp(client, button)
    numpad.Deactivate(client, button)
end
