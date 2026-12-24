local ADDON = ADDON

--- Leaves transmit culling off while the player watches a scene from somewhere else.
---@realm server
---@param client Player Player being culled.
---@return boolean|nil bCull False during a scene, nil otherwise.
function ADDON:ShouldCullTransmit(client)
    if ( marauth.scenes:GetViewedScene(client) ) then return false end
end

--- Adds the player's current scene position to their PVS so scene geometry stays networked while they view the main menu.
---@realm server
---@param client Player The player whose visibility is being set up.
---@param viewEntity Entity The player's current view entity.
function ADDON:SetupPlayerVisibility(client, viewEntity)
    local sceneData = marauth.scenes:GetViewedScene(client)
    if ( sceneData and sceneData.pos ) then
        AddOriginToPVS(sceneData.pos)
    end
end
