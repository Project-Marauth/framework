--- Stamina read API and the sprint gate. Everything here runs identically on both realms: the client reads the anchor the server last sent it, so its prediction of the level, and of whether the sprint key is allowed, matches what the server will decide.
---@realm shared

--- Returns the replicated anchor `{ value, time, rate, bExhausted }`, or nil when the server has not published one for this player yet.
---@realm shared
---@param client Player
---@return table|nil state
function marauth.stamina:GetState(client)
    local state = client:GetSyncVar(MARAUTH_STAMINA_SYNCVAR)
    if ( !istable(state) ) then return nil end

    return state
end

--- Returns the player's stamina ceiling. `GetMaxStamina(client)` may return a number to override it outright; otherwise it is the configured default scaled by the faction's `FACTION.staminaMultiplier`.
---@realm shared
---@param client Player
---@return number max
function marauth.stamina:GetMax(client)
    local override = hook.Run("GetMaxStamina", client)
    override = tonumber(override)
    if ( override and override > 0 ) then return override end

    local character = client:GetCharacter()
    local faction = istable(character) and character:GetFactionTable() or nil
    local multiplier = istable(faction) and tonumber(faction.staminaMultiplier) or nil
    if ( multiplier and multiplier > 0 ) then
        return MARAUTH_CONFIG_STAMINA_MAX * multiplier
    end

    return MARAUTH_CONFIG_STAMINA_MAX
end

--- Returns the player's current stamina, extrapolated from the last anchor and clamped into range. A player with no anchor yet reads as full.
---@realm shared
---@param client Player
---@return number stamina
function marauth.stamina:Get(client)
    local max = self:GetMax(client)

    local state = self:GetState(client)
    if ( !state ) then return max end

    local elapsed = math.max(0, CurTime() - ( tonumber(state.time) or 0 ))
    local value = ( tonumber(state.value) or max ) + ( tonumber(state.rate) or 0 ) * elapsed

    return math.Clamp(value, 0, max)
end

--- Returns the player's stamina as a 0-1 fraction of their max, which is what the bar draws.
---@realm shared
---@param client Player
---@return number fraction
function marauth.stamina:GetFraction(client)
    return self:Get(client) / self:GetMax(client)
end

--- True while the player is winded: they ran the meter dry and cannot sprint again until it climbs back past `MARAUTH_CONFIG_STAMINA_RECOVER_FRACTION`.
---@realm shared
---@param client Player
---@return boolean bExhausted
function marauth.stamina:IsExhausted(client)
    local state = self:GetState(client)
    return istable(state) and state.bExhausted == true
end

--- True when stamina does not apply to the player at all: no loaded character, a faction that sets `FACTION.bIgnoreStamina = true`, or a `ShouldUseStamina(client)` hook returning false. Ignored players sprint freely and draw no bar. A `ShouldUseStamina` hook must be shared, or the client will mispredict the sprint gate.
---@realm shared
---@param client Player
---@return boolean bIgnored
function marauth.stamina:IsIgnored(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return true end

    local faction = character:GetFactionTable()
    if ( istable(faction) and faction.bIgnoreStamina == true ) then return true end

    return hook.Run("ShouldUseStamina", client) == false
end

--- True when the player is running this instant: holding sprint, on foot, upright, out of deep water and moving clearly faster than a walk. This is the only state that drains stamina; walking, crouching, swimming, climbing and noclip never do.
---@realm shared
---@param client Player
---@return boolean bRunning
function marauth.stamina:IsRunning(client)
    if ( !client:KeyDown(IN_SPEED) ) then return false end
    if ( client:GetMoveType() != MOVETYPE_WALK ) then return false end
    if ( client:InVehicle() or client:Crouching() ) then return false end
    if ( client:WaterLevel() >= 2 ) then return false end

    local threshold = Lerp(MARAUTH_CONFIG_STAMINA_RUN_THRESHOLD, client:GetWalkSpeed(), client:GetRunSpeed())

    return client:GetVelocity():Length2DSqr() > threshold * threshold
end

--- Whether the player may hold sprint right now. False while the schema reports them as restrained through `IsPlayerRestrained(client)`, which also holds for players stamina ignores, and otherwise once the meter is empty or while winded.
---@realm shared
---@param client Player
---@return boolean bCanSprint
function marauth.stamina:CanSprint(client)
    if ( hook.Run("IsPlayerRestrained", client) == true ) then return false end
    if ( self:IsIgnored(client) ) then return true end
    if ( self:IsExhausted(client) ) then return false end

    return self:Get(client) > 0
end

--- Strips the sprint key from a command the player is not allowed to sprint with. Run from `StartCommand` on both realms, so the client predicts the walk instead of rubber-banding back from a sprint the server refused.
---@realm shared
---@param client Player
---@param command CUserCmd
function marauth.stamina:FilterCommand(client, command)
    if ( !command:KeyDown(IN_SPEED) ) then return end
    if ( self:CanSprint(client) ) then return end

    command:RemoveKey(IN_SPEED)
end

hook.Add("StartCommand", "marauth.stamina.sprintGate", function(client, command)
    marauth.stamina:FilterCommand(client, command)
end)
