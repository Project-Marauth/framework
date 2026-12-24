local ADDON = ADDON

--- Draws the labels in the world, once per frame and never in the depth or skybox passes.
---@realm client
---@param bDepth boolean
---@param bSkybox boolean
---@param bSkybox3D boolean
function ADDON:PostDrawTranslucentRenderables(bDepth, bSkybox, bSkybox3D)
    if ( bDepth or bSkybox or bSkybox3D ) then return end

    marauth.editorText:Draw()
end
