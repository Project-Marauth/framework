local ADDON = ADDON

--- Determines whether the ammo counter should be drawn for the given weapon. By default, it only draws for weapons that have a valid clip and primary ammo type, but this can be overridden by returning false from the `ShouldDrawAmmoHud` hook.
---@realm client
---@param bDrawingDepth boolean Whether the opaque renderables are being drawn in the depth pass. Always false when drawing the skybox.
---@param bDrawingSkybox boolean Whether the opaque renderables are being drawn in the skybox pass. Always false when drawing the main scene.
---@param isDraw3DSkybox boolean Whether the opaque renderables are being drawn in the 3D skybox. Always false when drawing the main scene or 2D skybox.
function ADDON:PostDrawTranslucentRenderables(bDrawingDepth, bDrawingSkybox, isDraw3DSkybox)
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return end

    local viewModel = client:GetViewModel()
    if ( !IsValid(viewModel) ) then return end

    marauth.ammohud:Draw(viewModel, client, weapon)
end
