local ENTITY = FindMetaTable("Entity")

--- Returns whether the entity is in a locked state. Reads the internal engine variable that tracks lock state: `m_bLocked` for doors, vehicles and other lockable props.
---@realm shared
---@return boolean bLocked True if the entity is locked.
function ENTITY:IsLocked()
    return self:GetInternalVariable("m_bLocked") == true
end

ENTITY.FireInternal = ENTITY.FireInternal or ENTITY.Fire

--- Fires an entity input, running the `EntityFire` hook before delegating to the engine's native `Fire`.
---@realm shared
---@param event string Input name to fire.
---@param delay? number Delay in seconds before the input fires.
---@param ... any Additional arguments forwarded to the input.
function ENTITY:Fire(event, param, delay, ...)
    hook.Run("EntityFire", self, param, event, delay, ...)

    self:FireInternal(event, param, delay, ...)
end

local ENTITY_DOOR_CLASES = {
    ["func_door"] = true,
    ["func_door_rotating"] = true,
    ["prop_door_rotating"] = true,
}

function ENTITY:IsDoor()
    return ENTITY_DOOR_CLASES[self:GetClass()] == true or string.find(self:GetClass(), "door", 1, true) != nil
end

function ENTITY:GetDoorPartner(bGetParent)
    if ( !self:IsDoor() ) then return NULL end

    local owner = self:GetInternalVariable("m_hOwnerEntity")
    if ( IsValid(owner) and owner:IsDoor() ) then
        return owner
    end

    if ( bGetParent == nil ) then bGetParent = false end

    if ( bGetParent and IsValid(self.doorParent) ) then
        return self.doorParent
    end

    if ( bGetParent ) then
        for k, v in ents.Iterator() do
            if ( IsValid(v) and v:IsDoor() and v:GetInternalVariable("m_hOwnerEntity") == self ) then
                v.doorParent = self
                return v
            end
        end
    end

    return NULL
end

--- Creates a player-scoped timer that auto-cancels (and runs `callbackFail`) if the player becomes invalid.
---@realm shared
---@param identifier string Unique suffix for the timer name.
---@param delay number Seconds between repetitions.
---@param repetition number Number of repetitions (0 = infinite).
---@param callback function Invoked as `callback(client)` each tick.
---@param callbackFail? function Invoked once when the player is no longer valid.
function ENTITY:CreateTimer(identifier, delay, repetition, callback, callbackFail)
    local timerID = "marauth.timer." .. ( self:IsPlayer() and self:SteamID64() or self:EntIndex() ) .. "." .. identifier
    timer.Create(timerID, delay, repetition, function()
        if ( !IsValid(self) ) then
            timer.Remove(timerID)

            if ( isfunction(callbackFail) ) then
                callbackFail()
            end

            return
        end

        callback(self)
    end)
end

--- Removes a player-scoped timer previously created with `CreateTimer`.
---@realm shared
---@param identifier string The identifier passed to `CreateTimer`.
function ENTITY:RemoveTimer(identifier)
    timer.Remove("marauth.timer." .. ( self:IsPlayer() and self:SteamID64() or self:EntIndex() ) .. "." .. identifier)
end
