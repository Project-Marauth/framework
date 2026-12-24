---@class marauth.drag
--- Server half of dragging: the gate, the hold itself and the per-tick check that ends it. A hold lives only in memory and in the two SyncVars, so nothing about it survives a character switch or a disconnect.
---@realm server
---@field active table Dragging player -> { target, character, targetCharacter } for every hold.

marauth.drag.active = marauth.drag.active or {}

local BODY_GRIP_BONE = "ValveBiped.Bip01_Spine2"

--- Whether either player is held in a pose, which owns their movement while it lasts.
---@realm server
---@param client Player
---@param target Player
---@return boolean bPosing
local function isEitherPosing(client, target)
    local posing = marauth.posing
    if ( !istable(posing) ) then return false end

    return posing:IsPosing(client) or posing:IsPosing(target)
end

--- Returns the entity a held person currently is: their unconscious body, or the player themselves.
---@realm server
---@param target Player
---@return Entity entity
function marauth.drag:GetHeldEntity(target)
    local body = marauth.ragdoll:GetBody(target)

    return IsValid(body) and body or target
end

--- Runs every gate for taking hold of someone: a conscious, unrestrained player on foot with a character and nobody else in hand, and a restrained person with a character whom nobody else holds, within `MARAUTH_CONFIG_DRAG_REACH`, plus the schema's say through `CanPlayerDragPlayer(client, target)`.
---@realm server
---@param client Player Player taking hold.
---@param body Entity The restrained person, or the unconscious body they lie in.
---@return boolean bAllowed
---@return string|nil reason Refusal for the player when bAllowed is false.
function marauth.drag:CanDrag(client, body)
    if ( !marauth.util:IsValidPlayer(client) or !marauth.inventory:CanInteract(client) ) then return false, "@drag.refuse.now" end
    if ( !istable(client:GetCharacter()) ) then return false end
    if ( marauth.frisk:IsRestrained(client) ) then return false, "@drag.refuse.restrained" end
    if ( client:InVehicle() or client:GetMoveType() != MOVETYPE_WALK ) then return false, "@drag.refuse.now" end
    if ( self.active[client] ) then return false, "@drag.refuse.busy" end

    local target = marauth.frisk:GetDetainee(body)
    if ( !IsValid(target) or target == client ) then return false, "@drag.refuse.notrestrained" end
    if ( !istable(target:GetCharacter()) ) then return false end
    if ( target:InVehicle() or isEitherPosing(client, target) ) then return false, "@drag.refuse.movethem" end
    if ( self:GetDragger(target) ) then return false, "@drag.refuse.held" end

    if ( client:EyePos():DistToSqr(body:WorldSpaceCenter()) > MARAUTH_CONFIG_DRAG_REACH * MARAUTH_CONFIG_DRAG_REACH ) then
        return false, "@drag.refuse.far"
    end

    local bAllowed, reason = hook.Run("CanPlayerDragPlayer", client, target)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@drag.refuse.default"
    end

    return true
end

--- Takes hold of a restrained person, who is told about it.
---@realm server
---@param client Player Player taking hold.
---@param body Entity The restrained person, or the unconscious body they lie in.
function marauth.drag:Start(client, body)
    local bAllowed, reason = self:CanDrag(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local target = marauth.frisk:GetDetainee(body)

    self.active[client] = {
        target = target,
        character = client:GetCharacter(),
        targetCharacter = target:GetCharacter(),
    }

    client:SetSyncVar(MARAUTH_DRAG_VAR_TARGET, target)
    target:SetSyncVar(MARAUTH_DRAG_VAR_DRAGGER, client)

    client:Notify("@drag.notice.holding")
    target:Notify("@drag.notice.held")

    hook.Run("OnPlayerDragStarted", client, target)
end

--- Ends a player's hold, telling them why when a reason is given. Either player may already be gone.
---@realm server
---@param client Player Player holding someone.
---@param reason string|nil Message for the holder.
function marauth.drag:Stop(client, reason)
    local hold = self.active[client]
    if ( !hold ) then return end

    self.active[client] = nil

    if ( IsValid(client) ) then
        client:SetSyncVar(MARAUTH_DRAG_VAR_TARGET, nil)
        if ( reason ) then client:Notify(reason) end
    end

    if ( IsValid(hold.target) ) then
        hold.target:SetSyncVar(MARAUTH_DRAG_VAR_DRAGGER, nil)
    end

    hook.Run("OnPlayerDragEnded", client, hold.target)
end

--- Whether a hold may carry on: both players are still the same characters, the dragger is on their feet and free, and the person held is still restrained and close enough.
---@realm server
---@param client Player Player holding someone.
---@param hold table Their entry in `marauth.drag.active`.
---@return boolean bKeep
---@return string|nil reason Message for the holder when bKeep is false.
function marauth.drag:CanKeep(client, hold)
    local target = hold.target
    if ( !IsValid(client) or !IsValid(target) ) then return false end
    if ( client:GetCharacter() != hold.character or target:GetCharacter() != hold.targetCharacter ) then return false end
    if ( !client:Alive() or client:IsRagdolled() or client:InVehicle() ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP or isEitherPosing(client, target) ) then return false end
    if ( marauth.frisk:IsRestrained(client) ) then return false end

    if ( marauth.frisk:GetDetainee(target) != target ) then
        return false, "@drag.lost.restraint"
    end

    local breakDistance = MARAUTH_CONFIG_DRAG_BREAK_DISTANCE
    if ( client:GetPos():DistToSqr(self:GetHeldEntity(target):GetPos()) > breakDistance * breakDistance ) then
        return false, "@drag.lost.grip"
    end

    return true
end

--- Returns the physics object a body is pulled by: its chest, or its first object on a model without the usual skeleton.
---@realm server
---@param body Entity Unconscious body.
---@return PhysObj|nil physObj
local function getBodyGrip(body)
    local bone = body:LookupBone(BODY_GRIP_BONE)
    local physBone = bone and body:TranslateBoneToPhysBone(bone)

    if ( isnumber(physBone) and physBone >= 0 ) then
        return body:GetPhysicsObjectNum(physBone)
    end

    return body:GetPhysicsObjectNum(0)
end

--- Pulls an unconscious body along by the chest, the rest of it trailing behind. A standing player is left to `FilterMove`.
---@realm server
---@param client Player Player holding someone.
---@param target Player The person held.
function marauth.drag:PullBody(client, target)
    local body = marauth.ragdoll:GetBody(target)
    if ( !IsValid(body) ) then return end

    local grip = getBodyGrip(body)
    if ( !IsValid(grip) ) then return end

    local offset = client:GetPos() + Vector(0, 0, MARAUTH_CONFIG_DRAG_BODY_LIFT) - grip:GetPos()
    local gap = offset:Length() - MARAUTH_CONFIG_DRAG_FOLLOW_DISTANCE
    if ( gap <= 0 ) then return end

    offset:Normalize()

    grip:Wake()
    grip:SetVelocity(offset * math.min(gap * MARAUTH_CONFIG_DRAG_PULL_RATE, MARAUTH_CONFIG_DRAG_BODY_SPEED))
end

--- Ends every hold that can't carry on and pulls the bodies of the rest. Holds end here rather than on separate death, disconnect and uncuff events, so anything that frees a person lets go of them too.
---@realm server
function marauth.drag:Tick()
    for client, hold in pairs(self.active) do
        local bKeep, reason = self:CanKeep(client, hold)
        if ( !bKeep ) then
            self:Stop(client, reason)
            continue
        end

        self:PullBody(client, hold.target)
    end
end

--- Registers the drag actions when the entity menu is installed. This addon loads before `entity_menu`, so `OnSchemaLoaded` is what registers them on a normal boot; calling it straight away covers a hot reload of this file.
---@realm server
local function registerActions()
    local menu = marauth.entityMenu
    if ( !istable(menu) or !isfunction(menu.RegisterAction) ) then return end

    menu:RegisterAction("drag.start", {
        Label = "@drag.action.start.label",
        description = "@drag.action.start.description",
        order = 25,
        Supports = function(_, target)
            return marauth.frisk:GetDetainee(target) != nil
        end,
        CanRun = function(client, target)
            return ( marauth.drag:CanDrag(client, target) )
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.drag:Start(client, target)
        end,
    })

    menu:RegisterAction("drag.release", {
        Label = "@drag.action.release.label",
        description = "@drag.action.release.description",
        order = 25,
        Supports = function(client, target)
            local detainee = marauth.frisk:GetDetainee(target)

            return detainee != nil and detainee == marauth.drag:GetTarget(client)
        end,
        CanRun = function(client)
            return marauth.drag.active[client] != nil
        end,
        OnRun = function(client)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            marauth.drag:Stop(client)
        end,
    })
end

hook.Add("OnSchemaLoaded", "marauth.drag.entityActions", registerActions)
registerActions()
