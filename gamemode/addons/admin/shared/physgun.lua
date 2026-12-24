---@class marauth.admin.physgun
--- Staff physgun on players: pick a player up, carry them, drop or freeze them in place. The engine physgun never grabs players here; the hold is driven from Lua so it can honour the usergroup hierarchy, reach through walls and draw its own beam and outline.
---
--- Server state lives in `server/physgun/physgun.lua` and the engine glue in `server/physgun/hooks.lua`; the beam, outline and scroll-wheel guard are `client/physgun.lua`. This file is the vocabulary both realms share.
---@realm shared
marauth.admin = marauth.admin or {}
marauth.admin.physgun = marauth.admin.physgun or {}

local physgun = marauth.admin.physgun

-- Replicated on the holder as `{ target = Player, point = Vector }`, `point` being the grabbed spot relative to the target's origin. Nil while nothing is held.
MARAUTH_PHYSGUN_VAR_HOLD = "physgun.hold"

-- Picking players up at all, freezing them with right click, and reaching or dragging them through world geometry are three separate grants, so a trial moderator can carry players without being able to pin them inside a wall.
MARAUTH_PRIV_PHYSGUN_PLAYERS = "admin.physgun.players"
MARAUTH_PRIV_PHYSGUN_FREEZE  = "admin.physgun.freeze"
MARAUTH_PRIV_PHYSGUN_WALLS   = "admin.physgun.walls"

-- Closest a held player can be pulled towards the holder, so the scroll wheel can never reel someone into the holder's own body.
MARAUTH_PHYSGUN_MIN_DISTANCE = 48

-- Range used when the `physgun_maxrange` convar is missing.
MARAUTH_PHYSGUN_DEFAULT_RANGE = 4096

-- How far a player's box is grown for the through-wall pick ray. Without it a target nobody can see has to be hit pixel-perfect.
MARAUTH_PHYSGUN_PICK_TOLERANCE = 6

-- One scroll notch moves the held player by this fraction of the current distance, never less than the minimum step, so the wheel stays usable both up close and across a map.
MARAUTH_PHYSGUN_WHEEL_STEP     = 0.1
MARAUTH_PHYSGUN_WHEEL_MIN_STEP = 8

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_PHYSGUN_PLAYERS, {
        name        = "@admin.shared.privilege.physgun.players.name",
        description = "@admin.shared.privilege.physgun.players.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "admin",
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_PHYSGUN_FREEZE, {
        name        = "@admin.shared.privilege.physgun.freeze.name",
        description = "@admin.shared.privilege.physgun.freeze.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "admin",
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_PHYSGUN_WALLS, {
        name        = "@admin.shared.privilege.physgun.walls.name",
        description = "@admin.shared.privilege.physgun.walls.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "admin",
    })
end

--- Whether a weapon is the physics gun.
---@realm shared
---@param weapon Entity|nil
---@return boolean bPhysgun
function physgun:IsPhysgun(weapon)
    return IsValid(weapon) and weapon:GetClass() == "weapon_physgun"
end

--- Furthest a player can be grabbed from, following the engine physgun's own range.
---@realm shared
---@return number range
function physgun:GetRange()
    local convar = GetConVar("physgun_maxrange")
    if ( !convar ) then return MARAUTH_PHYSGUN_DEFAULT_RANGE end

    return math.max(convar:GetFloat(), MARAUTH_PHYSGUN_MIN_DISTANCE)
end

--- The player a holder is carrying, and where on them they were grabbed.
---@realm shared
---@param client Player The holder.
---@return Player|nil target
---@return Vector|nil point Grabbed spot relative to the target's origin.
function physgun:GetHeld(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil end

    local hold = client:GetSyncVar(MARAUTH_PHYSGUN_VAR_HOLD)
    if ( !istable(hold) or !IsValid(hold.target) ) then return nil end

    return hold.target, isvector(hold.point) and hold.point or vector_origin
end

--- The player currently carrying a target, if any.
---@realm shared
---@param target Player
---@return Player|nil holder
function physgun:GetHolder(target)
    if ( !IsValid(target) ) then return nil end

    for _, client in player.Iterator() do
        if ( self:GetHeld(client) == target ) then return client end
    end

    return nil
end

--- Whether a player may pick a target up. Rank is the strict immunity rule every other admin action uses, so a moderator can never carry another moderator. Schemas can veto through the `CanPhysgunPlayer` hook.
---@realm shared
---@param client Player The would-be holder.
---@param target Player The player being grabbed.
---@return boolean bAllowed
function physgun:CanHold(client, target)
    if ( !IsValid(client) or !IsValid(target) or !target:IsPlayer() ) then return false end
    if ( client == target ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN) or !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN_PLAYERS) ) then return false end
    if ( !client:CanTarget(target) ) then return false end
    if ( !target:Alive() or target:InVehicle() ) then return false end
    if ( marauth.ragdoll:IsRagdolled(target) ) then return false end

    local holder = self:GetHolder(target)
    if ( IsValid(holder) and holder != client ) then return false end

    return hook.Run("CanPhysgunPlayer", client, target) != false
end

--- Keeps the engine physgun from grabbing anything else while a player is held, which it would otherwise do the moment the ray crosses a prop.
---@realm shared
---@param client Player
---@return boolean|nil bAllowed False while holding a player.
local function blockPickupWhileHolding(client)
    if ( physgun:GetHeld(client) ) then return false end
end

hook.Add("PhysgunPickup", "marauth.admin.physgun.exclusive", blockPickupWhileHolding)
