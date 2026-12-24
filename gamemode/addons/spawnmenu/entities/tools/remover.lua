
TOOL.Category = "Construction"
TOOL.Name = "#tool.remover.name"

TOOL.Information = {
	{ name = "left" },
	{ name = "right" },
	{ name = "reload" }
}

local function DoRemoveEntity( ent )

	if ( !IsValid( ent ) || ent:IsPlayer() ) then return false end

	-- Nothing for the client to do here
	if ( CLIENT ) then return true end

	-- Remove all constraints (this stops ropes from hanging around)
	constraint.RemoveAll( ent )

	-- Remove it properly in 1 second
	timer.Simple( 1, function() if ( IsValid( ent ) ) then ent:Remove() end end )

	-- Make it non solid
	ent:SetNotSolid( true )
	ent:SetMoveType( MOVETYPE_NONE )
	ent:SetNoDraw( true )

	-- Send Effect
	local ed = EffectData()
		ed:SetOrigin( ent:GetPos() )
		ed:SetEntity( ent )
	util.Effect( "entity_remove", ed, true, true )

	return true

end

--- Removes a single entity under the player's aim.
---@realm shared
---@param trace table The trace result under the player's aim.
---@return boolean bRemoved Whether an entity was removed.
function TOOL:LeftClick( trace )

	if ( DoRemoveEntity( trace.Entity ) ) then

		if ( !CLIENT ) then
			self:GetOwner():SendLua( "achievements.Remover()" )
		end

		return true

	end

	return false

end

--- Removes the targeted entity and everything constrained to it.
---@realm shared
---@param trace table The trace result under the player's aim.
---@return boolean bRemoved Whether the entity system was removed.
function TOOL:RightClick( trace )

	local entity = trace.Entity
	if ( !IsValid( entity ) || entity:IsPlayer() ) then return false end

	-- Client can bail out now.
	if ( CLIENT ) then return true end

	local ConstrainedEntities = constraint.GetAllConstrainedEntities( entity )
	local Count = 0

	-- Loop through all the entities in the system
	for _, ent in pairs( ConstrainedEntities ) do

		if ( DoRemoveEntity( ent ) ) then
			Count = Count + 1
		end

	end

	self:GetOwner():SendLua( string.format( "for i=1,%i do achievements.Remover() end", Count ) )

	return true

end

--- Removes all constraints on the targeted entity.
---@realm shared
---@param trace table The trace result under the player's aim.
---@return boolean bRemoved Whether any constraints were removed.
function TOOL:Reload( trace )

	if ( !IsValid( trace.Entity ) || trace.Entity:IsPlayer() ) then return false end
	if ( CLIENT ) then return true end

	return constraint.RemoveAll( trace.Entity )

end

--- Builds the tool's context panel controls.
---@realm client
---@param CPanel Panel The tool's control panel.
function TOOL.BuildCPanel( CPanel )

	CPanel:Help( "#tool.remover.desc" )

end
