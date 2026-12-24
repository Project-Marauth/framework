---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

--- Engine events whose addon and schema handlers wait for the framework's own reload pass instead of running on the engine event. The engine fires `OnReloaded` once for every changed file a push writes, often a dozen times in a few seconds, and each round ran every addon's refresh repairs again (some sending a message to every player); `PostLuaRefresh` runs once, after the pass has re-included what changed, so the handlers also see the new code.
local DEFERRED_EVENTS = {
    OnReloaded = "PostLuaRefresh",
}

--- Seconds a gated listener stays attached after its gate last said it could matter, so a state that flickers off for a frame does not detach and reattach it.
local GATE_HOLD = 1

--- Stands in for a gated listener while its gate is shut. Swapping the function under the same name keeps the listener's place in the event's order, which matters because several movement filters cap speed in ways that do not commute, and the server runs them in load order.
local function NoOp()
end

--- Gated listeners keyed by event and name, each `{ event, name, func, gate, onClose, bAttached, holdUntil }`.
marauth.util.hookGates = marauth.util.hookGates or {}

--- Attaches every function-valued member of `target` to its matching engine hook. A member of `target.hookGates` named after the same event turns its listener into a gated one (see `AddGatedHook`), called as `gate(target, client)`. For each `(event, func)` pair where `func` is a function, registers a `hook.Add` listener whose name is `marauth_<kind>_hook_<uniqueID>_<event>`, on the event itself or on its `DEFERRED_EVENTS` replacement. The listener resolves the live entry from `registry[uniqueID]` at call time, so reloading the owning table replaces the body without breaking existing registrations. Re-attaching is safe: the previous registration with the same name is removed first. A listener whose owner or handler has gone, because a reload dropped the function or the addon, removes itself the first time it is called instead of answering nothing on every call until the next restart. Sampled once rather than per member. `PrintDebug` gates internally, but the lines below are assembled at the call site whether or not it prints, and this loop runs over every member of every addon and schema table on each reload.
---@realm shared
---@param target table The object whose function members become hook listeners. Must carry `uniqueID` and `name` fields used in log messages.
---@param kind string Short identifier for the family (`"addon"`, `"schema"`, etc.). Embedded in the hook name and log output.
---@param registry table Lookup table keyed by `uniqueID`. The listener fetches the current entry from here on every call so reloads take effect immediately.
function marauth.util:AttachHooks(target, kind, registry)
    if ( !istable(target) ) then
        marauth.util:PrintError("AttachHooks: invalid " .. tostring(kind) .. " provided.")
        return
    end

    if ( !istable(registry) ) then
        marauth.util:PrintError("AttachHooks: invalid registry provided for " .. tostring(kind) .. ".")
        return
    end

    local uniqueID = target.uniqueID
    if ( !isstring(uniqueID) or uniqueID == "" ) then
        marauth.util:PrintError("AttachHooks: " .. tostring(kind) .. " is missing uniqueID.")
        return
    end

    local label = tostring(target.name or uniqueID)

    local bDebug = marauth.util:GetDeveloperMode()

    for event, func in pairs(target) do
        if ( !isfunction(func) ) then
            if ( bDebug ) then
                marauth.util:PrintDebug("Skipping non-function member \"" .. tostring(event) .. "\" in " .. kind .. " \"" .. label .. "\"")
            end

            continue
        end

        local hookName = "marauth_" .. kind .. "_hook_" .. uniqueID .. "_" .. event
        local hookEvent = DEFERRED_EVENTS[event] or event

        hook.Remove(event, hookName)
        hook.Remove(hookEvent, hookName)

        local listener = function(...)
            local entry = registry[uniqueID]
            if ( !istable(entry) ) then
                hook.Remove(hookEvent, hookName)
                marauth.util:PrintDebug(kind .. " \"" .. label .. "\" not found for hook \"" .. tostring(event) .. "\"")
                return
            end

            local handler = entry[event]
            if ( !isfunction(handler) ) then
                hook.Remove(hookEvent, hookName)
                marauth.util:PrintDebug("Function for event \"" .. tostring(event) .. "\" not found in " .. kind .. " \"" .. label .. "\"")
                return
            end

            return handler(entry, ...)
        end

        local gates = target.hookGates

        if ( istable(gates) and isfunction(gates[event]) ) then
            marauth.util:AddGatedHook(hookEvent, hookName, listener, function(client)
                local entry = registry[uniqueID]
                local gate = istable(entry) and istable(entry.hookGates) and entry.hookGates[event]

                return !isfunction(gate) or gate(entry, client)
            end)
        else
            marauth.util:RemoveGatedHook(hookEvent, hookName)
            hook.Add(hookEvent, hookName, listener)
        end

        if ( bDebug ) then
            marauth.util:PrintDebug("Attached hook for event \"" .. event .. "\" in " .. kind .. " \"" .. label .. "\"")
        end
    end
end

--- Adds a hook listener that, on the client, stays attached only while `gate` says it could do something for the local player. Meant for per-command movement hooks (`StartCommand`, `SetupMove`, `CreateMove` and the like), which the engine calls for every predicted command, a dozen times a frame on a slow client, where even a listener that returns at once costs its call. The gate runs once a frame instead, and again whenever a SyncVar of the local player changes, so a state set by the server attaches its listener before the commands that need it are predicted. A gate that turns false keeps the listener for `GATE_HOLD` more seconds, and a shut gate leaves an empty function in the listener's place rather than removing it, so the order of the event's listeners never changes. A gate that errors counts as open. On the server the listener is always attached.
---@realm shared
---@param event string Hook event.
---@param name string Listener name.
---@param func function Listener.
---@param gate fun(client: Player): boolean Whether the listener could matter to `client` now.
---@param onClose? fun(client: Player) Called when the listener is detached, to drop any state it keeps between calls.
function marauth.util:AddGatedHook(event, name, func, gate, onClose)
    if ( SERVER or !isfunction(gate) ) then
        hook.Add(event, name, func)
        return
    end

    local key = event .. " " .. name
    local entry = self.hookGates[key] or { event = event, name = name, bAttached = false, holdUntil = 0 }

    entry.func = func
    entry.gate = gate
    entry.onClose = onClose
    self.hookGates[key] = entry

    hook.Add(event, name, entry.bAttached and func or NoOp)
end

--- Removes a gated listener and its gate.
---@realm shared
---@param event string Hook event.
---@param name string Listener name.
function marauth.util:RemoveGatedHook(event, name)
    local key = event .. " " .. name
    if ( !self.hookGates[key] ) then return end

    self.hookGates[key] = nil
    hook.Remove(event, name)
end

--- Attaches the gated listeners whose gate is open for the local player and detaches the ones whose gate has been shut for `GATE_HOLD` seconds.
---@realm client
function marauth.util:UpdateHookGates()
    local client = LocalPlayer()
    if ( !IsValid(client) ) then return end

    local now = RealTime()

    for _, entry in pairs(self.hookGates) do
        local bSuccess, bOpen = pcall(entry.gate, client)

        if ( !bSuccess or bOpen ) then
            entry.holdUntil = now + GATE_HOLD

            if ( !entry.bAttached ) then
                entry.bAttached = true
                hook.Add(entry.event, entry.name, entry.func)
            end
        elseif ( entry.bAttached and now >= entry.holdUntil ) then
            entry.bAttached = false
            hook.Add(entry.event, entry.name, NoOp)

            if ( entry.onClose ) then
                entry.onClose(client)
            end
        end
    end
end

if ( CLIENT ) then
    hook.Add("Think", "marauth.util.hookGates", function()
        marauth.util:UpdateHookGates()
    end)

    hook.Add("EntitySyncVarChanged", "marauth.util.hookGates", function(entity)
        if ( entity == LocalPlayer() ) then
            marauth.util:UpdateHookGates()
        end
    end)
end
