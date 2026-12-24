--- Server-driven timed-action manager. Runs a per-player "hold to progress" countdown that any system starts via `marauth.interaction:Begin(client, config)`: the duration ticks down on the server (so a client can't shorten it), movement past the cancel radius / taking damage / dying all abort it, and the client renders a pie-chart dial fed by the `interaction.start` / `interaction.end` net pair. One interaction is active per player; a fresh Begin pre-empts any in-flight one.
---@class marauth.interaction
---@field active table Active interactions keyed by SteamID64.
---@field nextID number Monotonic id source consumed by Begin.
marauth.interaction = marauth.interaction or {}

-- Active interactions keyed by SteamID64. At most one entry per player (Begin pre-empts).
marauth.interaction.active = marauth.interaction.active or {}

-- Monotonic id source. Correlates a start payload with its end / cancel so a stale client cancel (one that races a freshly-started interaction) is ignored instead of killing the new action.
marauth.interaction.nextID = marauth.interaction.nextID or 0

local function AllocateID()
    marauth.interaction.nextID = marauth.interaction.nextID + 1

    return marauth.interaction.nextID
end

--- Starts a timed action for `client`, pre-empting any in-flight interaction they already have. A `duration` of <= 0 (or a function returning such) resolves immediately. The callbacks fire with the opaque `ctx` table so a caller threads its own state (row id, target entity, ...) through without closured upvalues. Fires `CanPlayerStartInteraction(client, config)` before anything is pre-empted, return false to refuse; the call then returns nil.
---@realm server
---@param client Player
---@param config table { duration: number|fun(client:Player):number, label?: string, color?: Color, cancelOnMovement?: boolean, movementDistance?: number, onComplete?: fun(client:Player, ctx:table), onCancel?: fun(client:Player, reason:string, ctx:table), onCheck?: fun(client:Player, ctx:table):boolean, ctx?: table, id?: number }
---@return number|nil id The interaction id, or nil when the player / config is invalid.
function marauth.interaction:Begin(client, config)
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end
    if ( !istable(config) ) then return nil end
    if ( hook.Run("CanPlayerStartInteraction", client, config) == false ) then return nil end

    self:Cancel(client, MARAUTH_USE_CANCEL_REASON_PREEMPTED)

    local duration = config.duration
    if ( isfunction(duration) ) then duration = duration(client) end
    duration = math.max(0, tonumber(duration) or 0)

    local label = self:ResolveLabel(config.label)
    local color = IsColor(config.color) and config.color or MARAUTH_INTERACTION_DEFAULT_COLOR
    local moveDist = tonumber(config.movementDistance) or MARAUTH_INTERACTION_DEFAULT_MOVE_DIST
    local bCancelOnMovement = tobool(config.cancelOnMovement)
    local id = tonumber(config.id) or AllocateID()

    self.active[client:SteamID64()] = {
        id = id,
        duration = duration,
        expiresAt = CurTime() + duration,
        originPos = client:GetPos(),
        bCancelOnMovement = bCancelOnMovement,
        moveDistSqr = moveDist * moveDist,
        onComplete = config.onComplete,
        onCancel = config.onCancel,
        onCheck = config.onCheck,
        ctx = istable(config.ctx) and config.ctx or {},
        label = label,
        color = color,
    }

    local data = {
        id = id,
        duration = duration,
        label = label,
        r = color.r,
        g = color.g,
        b = color.b,
        bCancelOnMovement = bCancelOnMovement,
    }

    net.Start("marauth.interaction.start")
        net.WriteTable(data)
    net.Send(client)

    if ( duration <= 0 ) then
        self:Complete(client)
    end

    return id
end

--- Cancels `client`'s active interaction, if any. Clears state before firing `onCancel` so the callback may safely start a fresh interaction, then tells the client to end the dial with `reason`.
---@realm server
---@param client Player
---@param reason? string A MARAUTH_USE_CANCEL_REASON_* value. Defaults to MARAUTH_USE_CANCEL_REASON_CANCEL.
function marauth.interaction:Cancel(client, reason)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local steamID = client:SteamID64()
    local active = self.active[steamID]
    if ( !active ) then return end

    self.active[steamID] = nil
    reason = reason or MARAUTH_USE_CANCEL_REASON_CANCEL

    if ( isfunction(active.onCancel) ) then
        active.onCancel(client, reason, active.ctx)
    end

    net.Start("marauth.interaction.end")
        net.WriteDouble(active.id)
        net.WriteString(reason)
    net.Send(client)
end

--- Completes `client`'s active interaction: fires `onComplete` and flashes the dial green. Deliberately caller-agnostic; any validation (item still present, slot still free) belongs in the caller's `onComplete` / `onCheck`, not here. Fires `OnInteractionCompleted(client, id, label)` after `onComplete` has run.
---@realm server
---@param client Player
---@return boolean ok True when an active interaction was completed.
function marauth.interaction:Complete(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    local steamID = client:SteamID64()
    local active = self.active[steamID]
    if ( !active ) then return false end

    self.active[steamID] = nil

    if ( isfunction(active.onComplete) ) then
        active.onComplete(client, active.ctx)
    end

    hook.Run("OnInteractionCompleted", client, active.id, active.label)

    net.Start("marauth.interaction.end")
        net.WriteDouble(active.id)
        net.WriteString(MARAUTH_USE_CANCEL_REASON_COMPLETE)
    net.Send(client)

    return true
end

--- Drops `client`'s entry with no callback / net (the player is already gone) so a reconnect on the same SteamID64 doesn't inherit ghost state.
---@realm server
---@param client Player
function marauth.interaction:HandleDisconnect(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    self.active[client:SteamID64()] = nil
end

--- Per-tick pass over the active interactions: validates movement, runs the optional live check, expires timers. Cheap; iterates only active interactions (typically 0-1), not every player.
---@realm server
function marauth.interaction:Think()
    local now = CurTime()

    for steamID, entry in pairs(self.active) do
        local client = marauth.util:GetPlayerBySteamID64(steamID)
        if ( !IsValid(client) ) then
            self.active[steamID] = nil
            continue
        end

        if ( entry.bCancelOnMovement and entry.duration > 0 and client:GetPos():DistToSqr(entry.originPos) > entry.moveDistSqr ) then
            self:Cancel(client, MARAUTH_USE_CANCEL_REASON_MOVED)
            continue
        end

        if ( isfunction(entry.onCheck) and entry.onCheck(client, entry.ctx) == false ) then
            self:Cancel(client, MARAUTH_USE_CANCEL_REASON_CANCEL)
            continue
        end

        if ( now >= entry.expiresAt ) then
            self:Complete(client)
        end
    end
end

--- Handles a client-requested cancel (ESC, routed through GM:OnPauseMenuShow). Guarded by the id so a cancel that races a freshly-started interaction is ignored rather than killing the new one.
---@realm server
---@param client Player
---@param id? number Id the client believes is running.
function marauth.interaction:HandleClientCancel(client, id)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local active = self.active[client:SteamID64()]
    if ( !istable(active) ) then return end
    if ( tonumber(id) != active.id ) then return end

    self:Cancel(client, MARAUTH_USE_CANCEL_REASON_CANCEL)
end

-- Damage aborts the in-flight interaction. PlayerHurt fires for any non-zero damage, so we don't inspect the DamageInfo.
hook.Add("PlayerHurt", "marauth.interaction.cancelOnHurt", function(client)
    marauth.interaction:Cancel(client, MARAUTH_USE_CANCEL_REASON_DAMAGED)
end)

-- Death is implicitly damage, but PlayerHurt may not fire (killbinds, instant-kill triggers); belt-and-suspenders.
hook.Add("PlayerDeath", "marauth.interaction.cancelOnDeath", function(client)
    marauth.interaction:Cancel(client, MARAUTH_USE_CANCEL_REASON_DIED)
end)

hook.Add("PlayerDisconnected", "marauth.interaction.cleanup", function(client)
    marauth.interaction:HandleDisconnect(client)
end)

hook.Add("Think", "marauth.interaction.tick", function()
    marauth.interaction:Think()
end)

net.Receive("marauth.interaction.cancel", function(len, client)
    local id = net.ReadDouble()

    marauth.interaction:HandleClientCancel(client, id)
end)
