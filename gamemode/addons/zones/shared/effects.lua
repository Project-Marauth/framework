marauth.zone                  = marauth.zone or {}

---@class marauth.zone.effects
---@field handlers table<string, table> Registered effect handlers keyed by effect identifier.
--- Registry and dispatcher for zone effect handlers (OnEnter/OnExit/OnStay).
marauth.zone.effects          = marauth.zone.effects or {}
marauth.zone.effects.handlers = marauth.zone.effects.handlers or {}

--- Register an effect handler invoked when zones with matching effect declarations transition for a player. Handler may declare OnEnter/OnExit/OnStay and an optional numeric `interval` (seconds) used to throttle OnStay calls.
---@realm shared
---@param id string Effect identifier (matches `effects[i].id` in zone definitions).
---@param handler table Handler table with optional OnEnter, OnExit, OnStay, and numeric interval fields.
function marauth.zone.effects:Register(id, handler)
    if ( !isstring(id) or id == "" or !istable(handler) ) then
        marauth.util:PrintWarning("[Zone.Effects] bad register")
        return
    end

    self.handlers[id] = handler
end

--- Retrieve a registered effect handler by identifier.
---@realm shared
---@param id string Effect identifier.
---@return table|nil handler The registered handler, or nil if none is registered.
function marauth.zone.effects:Get(id)
    return self.handlers[id]
end

--- Dispatch a phase to every effect declared on a zone.
---@realm shared
---@param phase string One of "OnEnter", "OnExit", or "OnStay".
---@param client Player The player the effect applies to.
---@param zone table Zone definition.
---@param dt? number Optional delta passed to OnStay (seconds in zone).
function marauth.zone.effects:Run(phase, client, zone, dt)
    if ( !IsValid(client) or !zone ) then return end

    local effects = zone.effects
    if ( !effects ) then return end

    for i = 1, #effects do
        self:RunDeclaration(phase, client, zone, effects[i], dt)
    end
end

--- Dispatch a phase to one effect declaration, throttling OnStay by the handler's `interval`.
---@realm shared
---@param phase string One of "OnEnter", "OnExit", or "OnStay".
---@param client Player The player the effect applies to.
---@param zone table Zone the declaration belongs to.
---@param decl table Effect declaration, with its `id`.
---@param dt? number Optional delta passed to OnStay (seconds in zone).
function marauth.zone.effects:RunDeclaration(phase, client, zone, decl, dt)
    local h = self.handlers[decl.id]
    if ( !h or !h[phase] ) then return end

    if ( phase == "OnStay" ) then
        local interval = h.interval or 0
        if ( interval > 0 ) then
            local state = marauth.zone.playerState[client:SteamID64()]
            if ( !state ) then return end

            state.hookState[decl.id] = state.hookState[decl.id] or { lastRan = 0 }
            local now = CurTime()
            if ( (now - state.hookState[decl.id].lastRan) < interval ) then return end

            state.hookState[decl.id].lastRan = now
        end
    end

    local ok, err = pcall(h[phase], client, zone, decl, dt or 0)
    if ( !ok ) then
        marauth.util:PrintWarning("[Zone.Effects] " .. decl.id .. "/" .. phase .. ": " .. tostring(err))
    end
end
