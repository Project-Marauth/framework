local ADDON = ADDON
local WHEEL = marauth.actionwheel

---@realm client
function ADDON:Think()
    WHEEL:ThinkInput()
end

---@realm client
function ADDON:HUDPaint()
    WHEEL:Paint()
end

--- Feeds mouse movement to the wheel and keeps the view still while it is open.
---@realm client
---@param cmd CUserCmd
---@param x number
---@param y number
---@return boolean|nil bHandled
function ADDON:InputMouseApply(cmd, x, y)
    if ( !WHEEL:IsOpen() ) then return end

    WHEEL:MoveCursor(x, y)

    return true
end

--- Returns the cycle direction for a scroll wheel button code, or nil for any other button.
---@realm client
---@param button number
---@return number|nil direction
local function GetScrollDirection(button)
    if ( button == MOUSE_WHEEL_UP ) then return -1 end
    if ( button == MOUSE_WHEEL_DOWN ) then return 1 end
end

--- Cycles from an unbound scroll wheel. A bound wheel cycles in `PlayerBindPress` instead, because this hook comes from the user command's button state, which misses notches that press and release between two ticks.
---@realm client
---@param client Player
---@param button number
function ADDON:PlayerButtonDown(client, button)
    if ( !WHEEL:IsOpen() ) then return end
    if ( !IsFirstTimePredicted() ) then return end

    local direction = GetScrollDirection(button)
    if ( !direction ) then return end

    local binding = input.LookupKeyBinding(button)
    if ( binding and binding != "" ) then return end

    WHEEL:Cycle(direction)
end

--- Takes the scroll wheel and mouse buttons while the wheel is open: every scroll notch cycles once on its press edge whatever it is bound to and the bind is swallowed on press and release so the weapon switch stays quiet, left click plays, right click closes.
---@realm client
---@param client Player
---@param bind string
---@param bPressed boolean
---@param button number
---@return boolean|nil bHandled
function ADDON:PlayerBindPress(client, bind, bPressed, button)
    if ( !WHEEL:IsOpen() ) then return end

    local direction = GetScrollDirection(button)
    if ( direction ) then
        if ( bPressed ) then WHEEL:Cycle(direction) end
        return true
    elseif ( string.find(bind, "invnext", 1, true) or string.find(bind, "invprev", 1, true) ) then
        return true
    elseif ( bind == "+attack" ) then
        if ( bPressed ) then WHEEL:Close(true) end
        return true
    elseif ( bind == "+attack2" ) then
        if ( bPressed ) then WHEEL:Close(false) end
        return true
    end
end

--- Keeps the weapon selector off the scroll wheel and mouse buttons while the wheel is open.
---@realm client
---@return boolean|nil bIgnore
function ADDON:ShouldWeaponSelectIgnoreBind()
    if ( WHEEL:IsOpen() ) then return true end
end

--- Hides the framework crosshair under the wheel.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawCrosshair()
    if ( WHEEL:IsOpen() ) then return false end
end

--- Tells the server once the client has joined whether the player switched weapon stances off.
---@realm client
function ADDON:InitPostEntity()
    WHEEL:SendStancesEnabled()
end
