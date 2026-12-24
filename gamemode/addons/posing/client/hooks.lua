local ADDON = ADDON
local POSING = marauth.posing

--- Places and draws the ghost. Placement runs here rather than in `Think` so the aim trace starts from this frame's camera, which in third person is nowhere near the player's eyes.
---@realm client
---@param bDepth boolean
---@param bSkybox boolean
function ADDON:PostDrawTranslucentRenderables(bDepth, bSkybox)
    if ( bDepth or bSkybox or !POSING.preview ) then return end

    POSING:UpdatePreview()
    POSING:DrawPreview()
end

---@realm client
function ADDON:HUDPaint()
    POSING:DrawHint()
end

--- Samples borrowed poses ahead of this frame's bone setup, and keeps the local head hidden while the posed body is drawn from inside it.
---@realm client
function ADDON:Think()
    POSING:SampleBorrowedPoses()

    local client = marauth.client
    if ( !IsValid(client) ) then return end

    POSING:UpdateFirstPersonHead(client)
end

--- Takes the mouse buttons and wheel while a preview is open. Chat, menus and an open action wheel keep them, so another variant can be picked over a running preview.
---@realm client
---@param client Player
---@param bind string
---@param bPressed boolean
---@return boolean|nil bHandled
function ADDON:PlayerBindPress(client, bind, bPressed)
    if ( !POSING.preview or vgui.CursorVisible() ) then return end
    if ( marauth.actionwheel and marauth.actionwheel:IsOpen() ) then return end

    if ( bind == "+attack" ) then
        if ( bPressed ) then POSING:Confirm() end
        return true
    elseif ( bind == "+attack2" ) then
        if ( bPressed ) then POSING:ClearPreview() end
        return true
    elseif ( bind == "invnext" or bind == "invprev" ) then
        if ( bPressed ) then POSING:Rotate(bind == "invnext" and 1 or -1) end
        return true
    end
end

--- Keeps the weapon selector off the wheel and mouse buttons while a preview is open.
---@realm client
---@return boolean|nil bIgnore
function ADDON:ShouldWeaponSelectIgnoreBind()
    if ( POSING.preview ) then return true end
end

--- Limits how far a posing player can look around from inside their own head. Third-person cameras that stand outside the body are left free.
---@realm client
---@param cmd CUserCmd
function ADDON:CreateMove(cmd)
    local client = marauth.client
    if ( !IsValid(client) or !POSING:IsViewedFromHead(client) ) then return end

    local angles = cmd:GetViewAngles()
    local limited = POSING:LimitLook(POSING:GetState(client), angles)
    if ( limited == angles ) then return end

    cmd:SetViewAngles(limited)
end

--- Draws the posed body from first person, so looking down shows the legs and hands.
---@realm client
---@param client Player
---@return boolean|nil bDraw
function ADDON:ShouldDrawLocalPlayer(client)
    if ( POSING:ShouldShowFirstPersonBody(client) ) then return true end
end

--- Hides the view model while posing; the weapon is put away.
---@realm client
---@param viewModel Entity
---@param client Player
---@return boolean|nil bHide
function ADDON:PreDrawViewModel(viewModel, client)
    if ( IsValid(client) and POSING:IsPosing(client) ) then return true end
end

--- Keeps the hidden first-person head out of inventory and menu previews of the local player.
---@realm client
---@param panel Panel
---@param preview Entity
---@param source Entity
function ADDON:PostModelPanelCopyBones(panel, preview, source)
    POSING:RestorePreviewHead(preview, source)
end

function ADDON:OnReloaded()
    POSING:ClearPreview()
end

--- Removes the hidden puppets borrowed poses are sampled from.
---@realm client
function ADDON:ShutDown()
    POSING:RemovePuppets()
end
