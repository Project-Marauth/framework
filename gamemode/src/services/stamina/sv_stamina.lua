--- Server-side stamina: the authoritative tick, the mutators and the anchor publishing. The level itself is never stored as a number that ticks down; it is an anchor plus a rate, re-published only when the rate or the winded flag changes.
---@realm server

-- `CurTime()` each player last ran at, which the regeneration delay counts from. Weak-keyed so a departed player's entry goes with them.
local lastRunTimes = setmetatable({}, { __mode = "k" })

--- Returns the stamina spent per second of running. `GetStaminaDrainRate(client, rate)` may return a number to override it, which is how a schema makes a faction tire faster or slower.
---@realm server
---@param client Player
---@return number rate
function marauth.stamina:GetDrainRate(client)
    local rate = MARAUTH_CONFIG_STAMINA_DRAIN
    local override = hook.Run("GetStaminaDrainRate", client, rate)
    override = tonumber(override)

    return math.max(0, override or rate)
end

--- Returns the stamina recovered per second of rest. The base rate scales with the player's pool, so a larger pool refills in the same time as the default one. `GetStaminaRegenRate(client, rate)` may return a number to override it.
---@realm server
---@param client Player
---@return number rate
function marauth.stamina:GetRegenRate(client)
    local rate = MARAUTH_CONFIG_STAMINA_REGEN * ( self:GetMax(client) / MARAUTH_CONFIG_STAMINA_MAX )
    local override = hook.Run("GetStaminaRegenRate", client, rate)
    override = tonumber(override)

    return math.max(0, override or rate)
end

--- Publishes a fresh anchor to the owner and fires the winded transitions. Every change to the level goes through here, so the client's extrapolation always restarts from the server's own number.
---@realm server
---@param client Player
---@param value number
---@param rate number Stamina per second from now on; negative drains.
---@param bExhausted boolean
function marauth.stamina:Publish(client, value, rate, bExhausted)
    local bWasExhausted = self:IsExhausted(client)

    client:SetLocalSyncVar(MARAUTH_STAMINA_SYNCVAR, {
        value = math.Clamp(value, 0, self:GetMax(client)),
        time = CurTime(),
        rate = rate,
        bExhausted = bExhausted,
    })

    if ( bExhausted and !bWasExhausted ) then
        hook.Run("OnPlayerExhausted", client)
    elseif ( !bExhausted and bWasExhausted ) then
        hook.Run("OnPlayerRecovered", client)
    end
end

--- Sets the player's stamina outright, clamped into range, and holds it there until the next tick decides a rate. Setting it to zero winds the player.
---@realm server
---@param client Player
---@param value number
function marauth.stamina:Set(client, value)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    value = math.Clamp(tonumber(value) or 0, 0, self:GetMax(client))

    self:Publish(client, value, 0, value <= 0 or self:IsExhausted(client))
end

--- Adds `delta` to the player's stamina. Negative values drain. A drain counts as exertion, so it restarts the regeneration delay just as running does.
---@realm server
---@param client Player
---@param delta number
function marauth.stamina:Modify(client, delta)
    delta = tonumber(delta) or 0
    if ( delta == 0 ) then return end
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    if ( delta < 0 ) then
        lastRunTimes[client] = CurTime()
    end

    self:Set(client, self:Get(client) + delta)
end

--- Refills the player and clears the winded flag. Used on spawn and character load, where whatever they had before no longer applies.
---@realm server
---@param client Player
function marauth.stamina:Reset(client)
    lastRunTimes[client] = nil

    self:Publish(client, self:GetMax(client), 0, false)
end

--- Works out the rate and winded flag the player should be on right now, from the level they are at and whether they are running.
---@realm server
---@param client Player
---@param value number The player's current level.
---@param max number
---@return number rate
---@return boolean bExhausted
function marauth.stamina:Evaluate(client, value, max)
    local now = CurTime()
    local bExhausted = self:IsExhausted(client)

    if ( value <= 0 ) then
        bExhausted = true
    elseif ( bExhausted and value >= max * MARAUTH_CONFIG_STAMINA_RECOVER_FRACTION ) then
        bExhausted = false
    end

    if ( !bExhausted and self:IsRunning(client) ) then
        lastRunTimes[client] = now

        return -self:GetDrainRate(client), false
    end

    if ( value >= max ) then return 0, bExhausted end
    if ( now - ( lastRunTimes[client] or 0 ) < MARAUTH_CONFIG_STAMINA_REGEN_DELAY ) then return 0, bExhausted end

    return self:GetRegenRate(client), bExhausted
end

--- Re-evaluates one player and re-anchors them when their rate or winded flag moved. Players stamina does not apply to are kept topped up, so a faction switch never hands them a half-empty bar.
---@realm server
---@param client Player
function marauth.stamina:Think(client)
    local max = self:GetMax(client)
    local value = self:Get(client)
    local state = self:GetState(client)

    if ( self:IsIgnored(client) ) then
        if ( !state or value < max or state.bExhausted or state.rate != 0 ) then
            self:Reset(client)
        end

        return
    end

    local rate, bExhausted = self:Evaluate(client, value, max)
    if ( state and state.rate == rate and state.bExhausted == bExhausted ) then return end

    self:Publish(client, value, rate, bExhausted)
end

--- One pass over every living player. Runs on a single shared timer so the cost stays flat with population; each pass is a few comparisons per player and sends nothing unless a rate actually changed.
---@realm server
function marauth.stamina:Tick()
    for _, client in player.Iterator() do
        if ( !marauth.util:IsValidPlayer(client) or !client:Alive() ) then continue end

        self:Think(client)
    end
end

timer.Create("marauth.stamina.tick", MARAUTH_STAMINA_TICK_INTERVAL, 0, function()
    marauth.stamina:Tick()
end)

hook.Add("PlayerSpawn", "marauth.stamina.reset", function(client)
    marauth.stamina:Reset(client)
end)

hook.Add("OnCharacterLoaded", "marauth.stamina.reset", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.stamina:Reset(client)
end)
