local ADDON = ADDON

--- Runs before the weather's own passes, which draw on GShader's next event, so fog and puddles land on top of the rounded corners.
---@realm client
---@param viewSetup? table
function ADDON:PostDrawReconstructionPreEffects(viewSetup)
    marauth.edges:RenderRebuilt(viewSetup)
end

--- Draws the corners when GShader is not rebuilding its buffers, so the event above never comes.
---@realm client
---@param bDepth boolean
---@param bSkybox boolean
---@param bSkybox3D boolean
function ADDON:PreDrawTranslucentRenderables(bDepth, bSkybox, bSkybox3D)
    if ( bDepth or bSkybox or bSkybox3D ) then return end

    marauth.edges:RenderDirect()
end

--- Asks the engine for the depth view the shader works from. Nothing else of GShader's is needed, so its rebuilding passes stay off in clear weather.
---@realm client
---@return boolean|nil bNeeded
function ADDON:NeedsDepthPass()
    if ( marauth.edges:IsEnabled() and marauth.edges:IsSupported() ) then return true end
end

--- Switches GShader's depth buffer setting on for a player who left the effect on last session, and offers the effect to performance mode.
---@realm client
function ADDON:InitPostEntity()
    marauth.edges:UpdateBuffers()
    marauth.edges:RegisterPerformancePart()
end
