local PLAYER = FindMetaTable("Player")

--- True while the player is incapacitated on the floor, stabilised or not. Note that a downed player is still `Alive()` as far as the engine is concerned, so anything gating on liveness (chat, needs, damage) has to test this as well.
---@realm shared
---@return boolean bNearDeath
function PLAYER:IsNearDeath()
    return marauth.nearDeath:IsDown(self)
end

--- True while the player is down with the bleedout clock still running.
---@realm shared
---@return boolean bUnstable
function PLAYER:IsUnstable()
    return marauth.nearDeath:IsUnstable(self)
end

--- True while the player has been stabilised but not yet raised.
---@realm shared
---@return boolean bStabilised
function PLAYER:IsStabilised()
    return marauth.nearDeath:IsStabilised(self)
end

--- True while the player is genuinely dead and serving the respawn wait.
---@realm shared
---@return boolean bDeceased
function PLAYER:IsDeceased()
    return marauth.nearDeath:IsDeceased(self)
end

--- Returns the ragdoll the player is currently down on, or nil when they are on their feet.
---@realm shared
---@return Entity|nil body
function PLAYER:GetNearDeathBody()
    return marauth.nearDeath:GetBody(self)
end

--- Seconds left before the bleedout clock (or the respawn wait) expires.
---@realm shared
---@return number seconds
function PLAYER:GetNearDeathTimeRemaining()
    return marauth.nearDeath:GetTimeRemaining(self)
end
