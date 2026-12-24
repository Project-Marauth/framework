--- PLAYER accessors for stamina. Thin wrappers over `marauth.stamina` so call sites read `client:GetStamina()` rather than threading the service through.
---@realm shared

local PLAYER = marauth.player.meta

--- Returns the player's current stamina, from 0 to their max.
---@realm shared
---@return number stamina
function PLAYER:GetStamina()
    return marauth.stamina:Get(self)
end

--- Returns the player's stamina as a 0-1 fraction of their max.
---@realm shared
---@return number fraction
function PLAYER:GetStaminaFraction()
    return marauth.stamina:GetFraction(self)
end

--- True while the player is winded and barred from sprinting.
---@realm shared
---@return boolean bExhausted
function PLAYER:IsExhausted()
    return marauth.stamina:IsExhausted(self)
end

if ( SERVER ) then
    --- Sets the player's stamina outright. See `marauth.stamina:Set`.
    ---@realm server
    ---@param value number
    function PLAYER:SetStamina(value)
        marauth.stamina:Set(self, value)
    end

    --- Adds `delta` to the player's stamina. Negative values drain.
    ---@realm server
    ---@param delta number
    function PLAYER:ModifyStamina(delta)
        marauth.stamina:Modify(self, delta)
    end
end
