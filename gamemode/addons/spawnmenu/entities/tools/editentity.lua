
--
-- This works - but I'm not certain that it's the way to go about it.
-- better instead to use the right click properties?
--

TOOL.AddToMenu = false

TOOL.Category = "Construction"
TOOL.Name = "#tool.editentity.name"

--- Targets the traced entity for property editing.
---@realm shared
---@param trace table Trace result from the tool gun.
---@return boolean bHandled True if an entity was targeted.
function TOOL:LeftClick( trace )

	if ( !trace.Hit ) then return false end

	self:GetWeapon():SetTargetEntity1( trace.Entity )

	return true

end

--- Targets the traced entity for property editing (mirrors LeftClick).
---@realm shared
---@param trace table Trace result from the tool gun.
---@return boolean bHandled True if an entity was targeted.
function TOOL:RightClick( trace )

	return self:LeftClick( trace )

end

--- Rebuilds the control panel when the targeted entity changes.
---@realm client
function TOOL:Think()

	local CurrentEditing = self:GetWeapon():GetTargetEntity1()

	if ( CLIENT && self.LastEditing != CurrentEditing ) then

		self.LastEditing = CurrentEditing

		self:RebuildControlPanel( CurrentEditing )

	end

end

--- Builds the entity-properties editor panel for the given entity.
---@realm client
---@param CPanel Panel The control panel to populate.
---@param ent Entity The entity whose properties are edited.
function TOOL.BuildCPanel( CPanel, ent )

	local control = vgui.Create( "DEntityProperties" )
	control:SetEntity( ent )
	control:SetSize( 10, 500 )

	CPanel:AddPanel( control )

end
