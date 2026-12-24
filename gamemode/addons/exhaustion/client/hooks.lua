local ADDON = ADDON
local EXHAUSTION = marauth.exhaustion

--- Advances the eyes and the music once a frame.
---@realm client
function ADDON:Think()
    EXHAUSTION:Update()
    EXHAUSTION:UpdateMusic()
end

--- Draws the eyes under the HUD, so the chatbox stays readable through them.
---@realm client
function ADDON:RenderScreenspaceEffects()
    EXHAUSTION:Render()
end

--- Moves the head with the eyes.
---@realm client
---@param client Player
---@param view table
function ADDON:MarauthAdjustFirstPersonView(client, view)
    EXHAUSTION:AdjustView(view)
end

--- Takes the HUD away once the eyes are shut, so nothing floats on the inside of a closed lid.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawMarauthHUD()
    if ( EXHAUSTION:AreEyesShut() ) then return false end
end

--- Leaves the screen to the closed eyes during a blackout, so only the title and countdown lie over them.
---@realm client
---@param client Player
---@return boolean|nil bBackdrop
function ADDON:ShouldDrawNearDeathBackdrop(client)
    if ( EXHAUSTION.eyes.bActive and EXHAUSTION:IsBlackedOut(client) ) then return false end
end

--- Shapes yawning faces just before the frame is drawn.
---@realm client
function ADDON:PreRender()
    EXHAUSTION:ApplyYawns()
end

--- Takes the voice chat mouth off the job for the length of a yawn.
---@realm client
---@param client Player
---@return boolean|nil bMove
function ADDON:ShouldMoveMouth(client)
    if ( EXHAUSTION.yawning[client] ) then return false end
end

--- Pushes the schema's ambient and combat music under the tiredness music. Answers nothing while rested, so any other system that ducks the ambience keeps its say.
---@realm client
---@return number|nil scale
function ADDON:GetAmbienceVolumeScale()
    local scale = EXHAUSTION:GetAmbienceScale()
    if ( scale < 1 ) then return scale end
end

--- Gives the ears back and lets go of the music before the addon is torn down.
---@realm client
function ADDON:ShutDown()
    EXHAUSTION:ResetEyes(marauth.client)
    EXHAUSTION:StopMusic()
end
