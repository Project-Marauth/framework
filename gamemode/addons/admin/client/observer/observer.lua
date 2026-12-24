--- Client half of observer mode: the settings, the HUD suppression, and the follow camera.
---
--- The camera is a plain `CalcView` override rather than an engine spectate mode, so the observer's body stays a normal entity the server can keep concealed and keep dragging along behind the target.
---@realm client

local observer = marauth.admin.observer

-- Every option here is gated on the observer privilege, so the whole category is absent from the Settings tab for ordinary players rather than present and inert.
-- `observer.enabled` and `observer.teleportBack` live in `shared/observer.lua` instead, because the server reads both and only registered options survive the `option.changed` push. Everything below is read on the client alone.

marauth.option:Add("observer.thirdPerson", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_OBSERVER,
    category = "@admin.shared.category.observer",
    name = "@admin.client.observer.option.thirdperson",
})

marauth.option:Add("observer.viewKey", "number", KEY_R, {
    networked = false,
    bKeybind = true,
    privilege = MARAUTH_PRIV_OBSERVER,
    category = "@admin.shared.category.observer",
    name = "@admin.client.observer.option.viewkey",
})

marauth.option:Add("observer.detachKey", "number", KEY_SPACE, {
    networked = false,
    bKeybind = true,
    privilege = MARAUTH_PRIV_OBSERVER,
    category = "@admin.shared.category.observer",
    name = "@admin.client.observer.option.detachkey",
})

-- Local view state. Seeded from the option each time a lock begins so changing the setting mid-session takes effect on the next target rather than immediately yanking the camera.
observer.viewMode = observer.viewMode or MARAUTH_OBSERVER_VIEW_THIRD

--- Whether the local player is observing.
---@realm client
---@return boolean bObserving
local function isLocalObserving()
    return IsValid(marauth.client) and observer:IsObserving(marauth.client)
end

--- Places the third-person camera behind and above the target, pulled in by a trace so it never ends up inside geometry.
---@realm client
---@param target Player
---@param angles Angle Direction the camera looks.
---@return Vector origin
local function orbitOrigin(target, angles)
    local focus = target:EyePos()
    local desired = focus - angles:Forward() * MARAUTH_OBSERVER_ORBIT_DISTANCE + angles:Up() * MARAUTH_OBSERVER_ORBIT_HEIGHT

    local trace = util.TraceHull({
        start = focus,
        endpos = desired,
        mins = Vector(-4, -4, -4),
        maxs = Vector(4, 4, 4),
        filter = { target, marauth.client },
    })

    return trace.HitPos
end

--- Drives the camera while following someone. Returns nothing when not locked on, which leaves free-flight noclip exactly as it was.
---@realm client
---@param client Player Local player.
---@param origin Vector Engine-proposed origin.
---@param angles Angle Engine-proposed angles.
---@param fov number
---@return table|nil view
function observer:CalcView(client, origin, angles, fov)
    local target = self:GetTarget(client)
    if ( !IsValid(target) ) then return nil end

    if ( self.viewMode == MARAUTH_OBSERVER_VIEW_FIRST ) then
        return {
            origin = target:EyePos(),
            angles = target:EyeAngles(),
            fov = fov,
            drawviewer = false,
        }
    end

    return {
        origin = orbitOrigin(target, angles),
        angles = angles,
        fov = fov,
        drawviewer = true,
    }
end

hook.Add("CalcView", "marauth.admin.observer.view", function(client, origin, angles, fov)
    if ( !isLocalObserving() ) then return end

    if ( istable(marauth.director) and isfunction(marauth.director.IsActive) and marauth.director:IsActive() ) then return end

    return observer:CalcView(client, origin, angles, fov)
end)

-- The framework HUD is built for a player standing in the world: a crosshair, a use prompt for whatever is under it. None of that means anything while observing, and all of it competes with the ESP for the middle of the screen.
hook.Add("ShouldDrawMarauthHUD", "marauth.admin.observer.hud", function()
    if ( !isLocalObserving() ) then return end

    return false
end)

--- Reads the two follow keybinds. Edge-triggered off a local table rather than `input.WasKeyPressed`, which only reports keys bound to a game action.
---@realm client
local keyState = {}

hook.Add("Think", "marauth.admin.observer.input", function()
    if ( !isLocalObserving() ) then
        table.Empty(keyState)
        return
    end

    if ( !IsValid(observer:GetTarget(marauth.client)) ) then return end
    if ( vgui.CursorVisible() or gui.IsGameUIVisible() ) then return end

    local viewKey = tonumber(marauth.option:Get("observer.viewKey", KEY_R)) or KEY_R
    local detachKey = tonumber(marauth.option:Get("observer.detachKey", KEY_SPACE)) or KEY_SPACE

    local bView = input.IsKeyDown(viewKey)
    if ( bView and !keyState.view ) then
        observer.viewMode = observer.viewMode == MARAUTH_OBSERVER_VIEW_THIRD and MARAUTH_OBSERVER_VIEW_FIRST or MARAUTH_OBSERVER_VIEW_THIRD
    end

    keyState.view = bView

    local bDetach = input.IsKeyDown(detachKey)
    if ( bDetach and !keyState.detach ) then
        net.Start("marauth.observer.detach")
        net.SendToServer()
    end

    keyState.detach = bDetach
end)

hook.Add("PrePlayerDraw", "marauth.admin.observer.draw", function(client)
    if ( observer:IsObserving(client) ) then return true end
end)

-- Seed the view mode from the option whenever a lock starts, so the setting is honoured without overriding a mid-session toggle.
hook.Add("EntitySyncVarChanged", "marauth.admin.observer.viewMode", function(entity, var, value)
    if ( entity != marauth.client or var != MARAUTH_OBSERVER_VAR_TARGET ) then return end
    if ( !isstring(value) or value == "" ) then return end

    observer.viewMode = marauth.option:Get("observer.thirdPerson", true) != false and MARAUTH_OBSERVER_VIEW_THIRD or MARAUTH_OBSERVER_VIEW_FIRST
end)
