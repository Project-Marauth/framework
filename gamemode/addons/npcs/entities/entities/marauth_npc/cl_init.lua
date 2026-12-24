include("shared.lua")

--- Renders the NPC's model each frame.
---@realm client
function ENT:Draw()
    self:DrawModel()
end
