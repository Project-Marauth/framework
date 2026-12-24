local ADDON = ADDON

-- Binds the column consumes. `slotN` is matched separately since the row number is part of the bind name. Anything not listed here reaches the engine untouched.
local SELECT_BINDS = {
    ["invnext"] = "next",
    ["invprev"] = "prev",
    ["+attack"] = "confirm",
    ["+attack2"] = "cancel",
    ["cancelselect"] = "cancel"
}

--- Suppresses the engine's weapon selection, which this addon replaces. Left alone while the option is off so turning it off restores the stock HUD element.
---@realm client
---@param name string The HUD element name being drawn.
---@return boolean|nil bShouldDraw False to suppress the element, nil to leave it unchanged.
function ADDON:HUDShouldDraw(name)
    if ( name != "CHudWeaponSelection" ) then return end
    if ( !marauth.weaponselect:IsEnabled() ) then return end

    return false
end

--- Advances the column's timeout and fade.
---@realm client
function ADDON:Think()
    marauth.weaponselect:Think()
end

--- Draws the column, routed through the player's chosen HUD shader.
---@realm client
function ADDON:HUDPaintShaded()
    marauth.weaponselect:Draw()
end

--- Routes the selection binds into the column. Every consumed bind is swallowed so the engine's own selection never activates behind the replacement; confirm and cancel are only taken while the column is open, leaving them as the player's normal attack the rest of the time. A `ShouldWeaponSelectIgnoreBind` hook returning true leaves the bind to the next `PlayerBindPress` hook, for modes that take over the wheel.
---@realm client
---@param client Player The local player.
---@param bind string The bind being pressed, lower case.
---@param pressed boolean True on press, false on release.
---@return boolean|nil bBlock True to swallow the bind, nil to let it through.
function ADDON:PlayerBindPress(client, bind, pressed)
    if ( client != marauth.client ) then return end
    if ( hook.Run("ShouldWeaponSelectIgnoreBind", client, bind) == true ) then return end

    local action = SELECT_BINDS[bind]
    local slotIndex

    if ( !action ) then
        slotIndex = tonumber(string.match(bind, "^slot(%d+)$"))
        if ( !slotIndex ) then return end
    end

    --- Credits to Helix for this logic
    local currentWeapon = client:GetActiveWeapon()
    local bValid = IsValid(currentWeapon)
    local bTool

    if ( client:InVehicle() or ( bValid and currentWeapon:GetClass() == "weapon_physgun" and client:KeyDown(IN_ATTACK) ) ) then
        return
    end

    if (bValid and currentWeapon:GetClass() == "gmod_tool") then
        local tool = client:GetTool()
        bTool = tool and (tool.Scroll != nil)
    end

    if ( ( action == "next" or action == "prev" ) and bTool ) then
        return
    end

    if ( action == "confirm" or action == "cancel" ) then
        if ( !marauth.weaponselect:IsOpen() ) then return end

        if ( pressed ) then
            if ( action == "confirm" ) then
                marauth.weaponselect:Confirm()
            else
                marauth.weaponselect:Cancel()
            end
        end

        return true
    end

    if ( !marauth.weaponselect:IsEnabled() ) then return end

    if ( pressed ) then
        if ( slotIndex ) then
            marauth.weaponselect:HandleSlot(slotIndex)
        elseif ( action == "next" ) then
            marauth.weaponselect:HandleCycle(1)
        else
            marauth.weaponselect:HandleCycle(-1)
        end
    end

    return true
end
