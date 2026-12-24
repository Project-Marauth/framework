local ADDON = ADDON

--- Places and draws the ghost. Placement runs here rather than in `Think` so the aim trace starts from this frame's camera, which in third person is nowhere near the player's eyes.
---@realm client
---@param bDepth boolean
---@param bSkybox boolean
function ADDON:PostDrawTranslucentRenderables(bDepth, bSkybox)
    if ( bDepth or bSkybox or !marauth.marketing:IsPlacing() ) then return end

    marauth.marketing:UpdatePlacement()
    marauth.marketing:DrawPlacement()
end

--- Draws what is being set down and the placement controls.
---@realm client
function ADDON:HUDPaint()
    marauth.marketing:DrawPlacementHint()
end

--- Takes the mouse buttons and the wheel while a placement is running. Chat, menus and an open action wheel keep them.
---@realm client
---@param client Player
---@param bind string
---@param bPressed boolean
---@return boolean|nil bHandled
function ADDON:PlayerBindPress(client, bind, bPressed)
    if ( !marauth.marketing:IsPlacing() or vgui.CursorVisible() ) then return end
    if ( marauth.actionwheel and marauth.actionwheel:IsOpen() ) then return end

    if ( bind == "+attack" ) then
        if ( bPressed ) then marauth.marketing:ConfirmPlacement() end
        return true
    elseif ( bind == "+attack2" ) then
        if ( bPressed ) then marauth.marketing:ClearPlacement() end
        return true
    elseif ( bind == "invnext" or bind == "invprev" ) then
        if ( bPressed ) then marauth.marketing:RotatePlacement(bind == "invnext" and 1 or -1) end
        return true
    end
end

--- Keeps the weapon selector off the wheel and the mouse buttons while a placement is running.
---@realm client
---@return boolean|nil bIgnore
function ADDON:ShouldWeaponSelectIgnoreBind()
    if ( marauth.marketing:IsPlacing() ) then return true end
end

--- Escape closes the price prompt, or gives up a placement, instead of raising the game menu.
---@realm client
---@return boolean|nil bShow False to keep the game menu closed.
function ADDON:OnPauseMenuShow()
    if ( marauth.marketing:ClosePrompt() ) then return false end

    if ( marauth.marketing:IsPlacing() ) then
        marauth.marketing:ClearPlacement()
        return false
    end
end

--- Drops a running preview and an open prompt on a Lua refresh, so neither outlives the code that drew it.
---@realm client
function ADDON:OnReloaded()
    marauth.marketing:ClearPlacement()
    marauth.marketing:ClosePrompt()
end
