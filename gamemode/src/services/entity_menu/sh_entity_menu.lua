---@class marauth.entityMenu
marauth.entityMenu = marauth.entityMenu or {}
marauth.entityMenu.actions = marauth.entityMenu.actions or {}

--- Furthest distance, in units, from the eyes to the nearest point of an entity whose menu can be opened.
MARAUTH_ENTITY_MENU_REACH = 128

--- Registers an action with Label, Supports, CanRun, OnRun and optional GetData and BuildInput callbacks; Supports and CanRun execute on the server. An optional `modifier` (an `IN_*` key, such as `IN_WALK`) makes the action offered only while that key is held as Use is pressed, so an entity whose plain Use matters (a door) keeps it and still has a menu behind the modifier.
---@param id string Stable action identifier.
---@param definition table Action definition; order defaults to 50.
function marauth.entityMenu:RegisterAction(id, definition)
    assert(isstring(id) and #id > 0 and #id <= 64, "Invalid entity action id")
    assert(istable(definition) and isfunction(definition.Supports) and isfunction(definition.CanRun) and isfunction(definition.OnRun), "Invalid entity action")
    assert(definition.modifier == nil or isnumber(definition.modifier), "Invalid entity action modifier")

    self.actions[id] = definition
end

--- Returns whether the player is holding what an action needs to be offered: always true for an action without a `modifier`.
---@param client Player Acting player.
---@param definition table Action definition.
---@return boolean
function marauth.entityMenu:HasModifier(client, definition)
    return definition.modifier == nil or client:KeyDown(definition.modifier)
end

--- Returns whether an entity has opted into at least one registered action the player could open right now, independently of current authorization. Actions behind a `modifier` only count while it is held, so Use on the entity stays ordinary otherwise.
---@param client Player Acting player.
---@param target Entity Target entity.
---@return boolean
function marauth.entityMenu:Supports(client, target)
    if ( !IsValid(target) or target == client or target:IsWorld() ) then return false end

    for _, definition in pairs(self.actions) do
        if ( self:HasModifier(client, definition) and definition.Supports(client, target) ) then return true end
    end

    return false
end

--- Resolves helper entities to the entity whose actions they stand in for, through the `GetEntityMenuTarget` hook, so aiming at any part of a composite entity opens the same menu.
---@param target Entity Entity under the crosshair.
---@return Entity
function marauth.entityMenu:ResolveTarget(target)
    if ( !IsValid(target) ) then return target end

    local resolved = hook.Run("GetEntityMenuTarget", target)

    return IsValid(resolved) and resolved or target
end

--- Returns the entity a Use press opens the menu for: the supported entity under the crosshair, or failing that a small one the aim passes just beside, through `marauth.util:GetAimedEntity`, so an item as thin as a pencil does not need a pixel-perfect aim. Helper entities resolve through `ResolveTarget`.
---@param client Player Acting player.
---@return Entity|nil
function marauth.entityMenu:GetAimTarget(client)
    local entity = marauth.util:GetAimedEntity(client, MARAUTH_ENTITY_MENU_REACH, function(candidate)
        return self:Supports(client, self:ResolveTarget(candidate))
    end)

    return entity and self:ResolveTarget(entity)
end

--- Validates life, active characters, reach, and an unobstructed view of the target.
---@param client Player Acting player.
---@param target Entity Target entity.
---@return boolean
function marauth.entityMenu:CanReach(client, target)
    if ( !IsValid(client) or !client:IsPlayer() or !client:Alive() or !istable(client:GetCharacter()) ) then return false end
    if ( !marauth.inventory:CanInteract(client) ) then return false end
    if ( !IsValid(target) or target == client ) then return false end
    if ( target:IsPlayer() and (!target:Alive() or !istable(target:GetCharacter())) ) then return false end

    local position = target:NearestPoint(client:GetShootPos())
    if ( client:GetShootPos():DistToSqr(position) > MARAUTH_ENTITY_MENU_REACH * MARAUTH_ENTITY_MENU_REACH ) then return false end

    local trace = util.TraceLine({
        start = client:GetShootPos(),
        endpos = target:WorldSpaceCenter(),
        filter = client,
        mask = MASK_SOLID,
    })

    return !trace.Hit or trace.Entity == target or self:ResolveTarget(trace.Entity) == target
end

--- Resolves the perceived title for a target.
---@param client Player Viewing player.
---@param target Entity Target entity.
---@return string
function marauth.entityMenu:GetTitle(client, target)
    if ( target:IsPlayer() ) then return target:GetDisplayName(client, "world") end
    if ( isfunction(target.GetDisplayName) ) then return target:GetDisplayName() end

    return target.PrintName or "@entitymenu.interact"
end
