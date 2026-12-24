--- Cutting a corpse open. Two one-shot actions a schema hangs its rules on: harvesting strips gear a body must be cut free of before it can be searched, and mutilation butchers the body for whatever the schema says it yields. The framework knows nothing about blades, factions or meat; every decision is a hook, and the schema answers them.
---@realm server

--- Returns a body's server-side identity, captured when it became a corpse.
---@realm server
---@param body Entity
---@return table|nil identity
function marauth.deathDrops:GetIdentity(body)
    local data = self.bodies[body]

    return istable(data) and data.identity or nil
end

--- Whether a corpse must be harvested before anyone can search it, as the schema decides through `ShouldBodyRequireHarvest(body, identity)`.
---@realm server
---@param body Entity
---@return boolean
function marauth.deathDrops:RequiresHarvest(body)
    if ( self:GetBodyState(body) != MARAUTH_DEATHDROPS_STATE_CORPSE ) then return false end

    return hook.Run("ShouldBodyRequireHarvest", body, self:GetIdentity(body)) == true
end

--- Whether a corpse has had its gear cut free.
---@realm server
---@param body Entity
---@return boolean
function marauth.deathDrops:IsHarvested(body)
    local data = self.bodies[body]

    return istable(data) and data.bHarvested == true
end

--- Whether a corpse has already been butchered.
---@realm server
---@param body Entity
---@return boolean
function marauth.deathDrops:IsMutilated(body)
    local data = self.bodies[body]

    return istable(data) and data.bMutilated == true
end

--- Shared gate for both cuts: a corpse within reach that the schema lets this player work on.
---@realm server
---@param client Player
---@param body Entity
---@param hookName string `CanPlayerHarvestBody` or `CanPlayerMutilateBody`.
---@return boolean bAllowed
---@return string|nil reason
function marauth.deathDrops:CanCut(client, body, hookName)
    if ( !marauth.util:IsValidPlayer(client) or !marauth.inventory:CanInteract(client) ) then return false, "@deathdrops.reason.busy" end
    if ( !istable(client:GetCharacter()) ) then return false end
    if ( self:GetBodyState(body) != MARAUTH_DEATHDROPS_STATE_CORPSE ) then return false, "@deathdrops.reason.nothingcut" end

    if ( client:EyePos():DistToSqr(body:GetPos()) > MARAUTH_CONFIG_DEATHDROPS_DISTANCE * MARAUTH_CONFIG_DEATHDROPS_DISTANCE ) then
        return false, "@deathdrops.reason.far"
    end

    local bAllowed, reason = hook.Run(hookName, client, body, self:GetIdentity(body))
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@deathdrops.reason.refused"
    end

    return true
end

--- Whether a player may harvest a body right now: it needs harvesting, has not been, and the schema allows it.
---@realm server
---@param client Player
---@param body Entity
---@return boolean bAllowed
---@return string|nil reason
function marauth.deathDrops:CanHarvest(client, body)
    if ( !self:RequiresHarvest(body) ) then return false, "@deathdrops.reason.nothingfree" end
    if ( self:IsHarvested(body) ) then return false, "@deathdrops.reason.taken" end

    return self:CanCut(client, body, "CanPlayerHarvestBody")
end

--- Whether a player may mutilate a body right now: once per corpse, and only where the schema allows it.
---@realm server
---@param client Player
---@param body Entity
---@return boolean bAllowed
---@return string|nil reason
function marauth.deathDrops:CanMutilate(client, body)
    if ( self:IsMutilated(body) ) then return false, "@deathdrops.reason.nothingleft" end
    if ( hook.Run("CanBodyBeMutilated", body, self:GetIdentity(body)) == false ) then return false, "That body cannot be butchered." end

    return self:CanCut(client, body, "CanPlayerMutilateBody")
end

--- Starts one of the two cuts as a timed interaction that is re-checked every tick.
---@realm server
---@param client Player
---@param body Entity
---@param duration number
---@param label string
---@param Check fun(client: Player, body: Entity): boolean
---@param Complete fun(client: Player, body: Entity)
function marauth.deathDrops:BeginCut(client, body, duration, label, Check, Complete)
    local bAllowed, reason = Check(self, client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    marauth.interaction:Begin(client, {
        duration = duration,
        label = label,
        color = MARAUTH_COLOR_GRAY,
        cancelOnMovement = true,
        ctx = { body = body },
        onCheck = function(cutter, ctx)
            return IsValid(ctx.body) and Check(marauth.deathDrops, cutter, ctx.body) == true
        end,
        onComplete = function(cutter, ctx)
            Complete(marauth.deathDrops, cutter, ctx.body)
        end,
    })
end

--- Starts cutting a body's gear free.
---@realm server
---@param client Player
---@param body Entity
function marauth.deathDrops:BeginHarvest(client, body)
    self:BeginCut(client, body, MARAUTH_CONFIG_DEATHDROPS_HARVEST_TIME, "@deathdrops.action.cutting", self.CanHarvest, self.CompleteHarvest)
end

--- Marks a body harvested, lets the schema hand out whatever came off it, and starts searching the body straight away, so nobody takes the salvage for everything the body holds. The search starts a tick later, once the harvest interaction has finished ending.
---@realm server
---@param client Player
---@param body Entity
function marauth.deathDrops:CompleteHarvest(client, body)
    local bAllowed, reason = self:CanHarvest(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local data = self:Track(body, marauth.ragdoll:GetOwner(body))
    if ( !istable(data) ) then return end

    data.bHarvested = true
    hook.Run("OnBodyHarvested", client, body, data.identity)

    client:CreateTimer("deathDrops.searchAfterHarvest", 0, 1, function(searcher)
        if ( !IsValid(body) ) then return end

        marauth.deathDrops:BeginSearch(searcher, body)
    end)
end

--- Starts butchering a body.
---@realm server
---@param client Player
---@param body Entity
function marauth.deathDrops:BeginMutilate(client, body)
    self:BeginCut(client, body, MARAUTH_CONFIG_DEATHDROPS_MUTILATE_TIME, "@deathdrops.action.butchering", self.CanMutilate, self.CompleteMutilate)
end

--- Marks a body butchered and gives the schema's yield to the butcher. Whatever does not fit the backpack is lost, and the butcher is told so.
---@realm server
---@param client Player
---@param body Entity
function marauth.deathDrops:CompleteMutilate(client, body)
    local bAllowed, reason = self:CanMutilate(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local data = self:Track(body, marauth.ragdoll:GetOwner(body))
    if ( !istable(data) ) then return end

    data.bMutilated = true

    local yield = hook.Run("GetBodyMutilationYield", client, body, data.identity)
    local bLost = false
    for _, entry in ipairs(istable(yield) and yield or {}) do
        if ( !isstring(entry.class) ) then continue end

        local bGiven = client:GiveItem(entry.class, tonumber(entry.count) or 1)
        bLost = bLost or !bGiven
    end

    if ( bLost ) then
        client:Notify("@deathdrops.reason.noroom", MARAUTH_TYPE_ALERT)
    end

    hook.Run("OnBodyMutilated", client, body, data.identity, yield)
end
