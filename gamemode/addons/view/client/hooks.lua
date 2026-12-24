local ADDON = ADDON

--- Advances the whole motion stack once a frame, before the view is built.
---@realm client
function ADDON:Think()
    marauth.view:Advance()
end

--- Composes the first-person view, or returns nothing when another system owns the camera. See `marauth.view:CalcView`.
---@realm client
---@param client Player The viewer.
---@param origin Vector The engine's view position.
---@param angles Angle The engine's view angles.
---@param fov number Field of view.
---@return table|nil view
function ADDON:CalcView(client, origin, angles, fov)
    return marauth.view:CalcView(client, origin, angles, fov)
end

--- Samples the turn rate from the command being built.
---@realm client
---@param cmd CUserCmd The command being built.
function ADDON:CreateMove(cmd)
    marauth.view:SampleCommand(cmd)
end

--- Reads the weapon's camera animation off the viewmodel once its bones are rendered.
---@realm client
---@param viewModel Entity The rendered viewmodel.
---@param client Player The viewmodel owner.
function ADDON:PostDrawViewModel(viewModel, client)
    marauth.view:SampleMuzzle(viewModel, client)
end

--- Lays the weapon frame over the view model, consumed through the animation service's `MarauthAdjustViewModelView` extension point ([src/services/animation/cl_viewmodel.lua](../../../src/services/animation/cl_viewmodel.lua)).
---@realm client
---@param weapon Weapon Active weapon being drawn.
---@param viewModel Entity View model entity.
---@param oldPos Vector Pre-calc eye position.
---@param oldAng Angle Pre-calc eye angles.
---@param pos Vector View model position resolved so far.
---@param ang Angle View model angles resolved so far.
---@return Vector|nil pos
---@return Angle|nil ang
function ADDON:MarauthAdjustViewModelView(weapon, viewModel, oldPos, oldAng, pos, ang)
    return marauth.view:ApplyViewModel(pos, ang)
end
