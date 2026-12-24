marauth.production.actions = marauth.production.actions or {}

--- Checks a reservation, active character, operator policy and current station requirements.
---@param client Player
---@param context table
---@return boolean
function marauth.production:Check(client, context)
    if ( !IsValid(client) or !istable(context) or !istable(context.policy) ) then
        return false
    end

    local policy = context.policy

    return policy.actions[context.station] == context and context.client == client
        and client:GetCharacter() == context.character and IsValid(context.station)
        and policy.CanOperate(client, context.station) and policy.CanStart(client, context.station)
end

--- Releases a reservation before calling its schema-owned cleanup.
---@param context table
---@return boolean
function marauth.production:Release(context)
    if ( !context or !context.policy or context.policy.actions[context.station] != context ) then
        return false
    end

    context.policy.actions[context.station] = nil
    self.actions[context] = nil

    if ( context.policy.OnReleased ) then
        context.policy.OnReleased(context)
    end

    return true
end

--- Starts a neutral timed station action with schema-owned eligibility, effects and output.
---@param client Player
---@param station Entity
---@param policy table
---@param context table
---@param duration number
---@param label string
---@return boolean
function marauth.production:Begin(client, station, policy, context, duration, label)
    if ( !IsValid(client) or !IsValid(station) or !istable(policy) or !istable(context) ) then
        return false
    end

    if ( !istable(policy.actions) or !isfunction(policy.CanOperate) or !isfunction(policy.CanStart) or !isfunction(policy.OnComplete) ) then
        return false
    end

    if ( !isnumber(duration) or duration != duration or duration < 0 or duration == math.huge ) then
        return false
    end

    if ( !policy.CanOperate(client, station) or !policy.CanStart(client, station) ) then
        return false
    end

    local existing = policy.actions[station]
    if ( existing ) then
        local active = IsValid(existing.client) and marauth.interaction.active[existing.client:SteamID64()]
        if ( active and active.ctx == existing ) then
            return false
        end

        self:Release(existing)
    end

    context.client = client
    context.station = station
    context.character = client:GetCharacter()
    context.policy = policy
    policy.actions[station] = context
    self.actions[context] = true

    local id = marauth.interaction:Begin(client, {
        duration = duration,
        label = label,
        cancelOnMovement = true,
        ctx = context,
        onCheck = function(actor, current)
            if ( !marauth.production:Check(actor, current) ) then
                return false
            end

            if ( current.policy.OnProgress ) then
                current.policy.OnProgress(current)
            end

            return true
        end,
        onCancel = function(actor, reason, current)
            if ( marauth.production:Release(current) and current.policy.OnCancelled ) then
                current.policy.OnCancelled(current, reason)
            end
        end,
        onComplete = function(actor, current)
            local bValid = marauth.production:Check(actor, current)

            if ( !marauth.production:Release(current) ) then
                return
            end

            if ( bValid ) then
                current.policy.OnComplete(actor, current.station, current)
            elseif ( current.policy.OnCancelled ) then
                current.policy.OnCancelled(current, "Completion validation failed")
            end
        end,
    })

    if ( !id ) then
        self:Release(context)
        return false
    end

    if ( policy.actions[station] == context and policy.OnStarted ) then
        policy.OnStarted(context, duration, label)
    end

    return true
end

--- Cancels a reservation without disturbing another interaction owned by its operator.
---@param context table
function marauth.production:Cancel(context)
    if ( !self:Release(context) ) then
        return
    end

    local client = context.client
    local active = IsValid(client) and marauth.interaction.active[client:SteamID64()]
    if ( active and active.ctx == context ) then
        marauth.interaction:Cancel(client)
    end
end
