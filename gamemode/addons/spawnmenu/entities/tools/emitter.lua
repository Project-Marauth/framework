
TOOL.Category = "Construction"
TOOL.Name = "#tool.emitter.name"

TOOL.ClientConVar[ "key" ] = "51"
TOOL.ClientConVar[ "delay" ] = "1"
TOOL.ClientConVar[ "toggle" ] = "1"
TOOL.ClientConVar[ "starton" ] = "0"
TOOL.ClientConVar[ "effect" ] = "sparks"
TOOL.ClientConVar[ "scale" ] = "1"

TOOL.Information = {
	{ name = "left" },
	{ name = "right" }
}

cleanup.Register( "emitters" )

--- Spawns an emitter prop, or reconfigures an existing one that was clicked.
---@realm shared
---@param trace table Trace result from the tool gun.
---@param worldweld? boolean Whether to allow welding to the world.
---@return boolean bHandled True if the click was consumed.
function TOOL:LeftClick( trace, worldweld )

	if ( trace.Entity && trace.Entity:IsPlayer() ) then return false end

	-- If there's no physics object then we can't constraint it!
	if ( SERVER && !util.IsValidPhysicsObject( trace.Entity, trace.PhysicsBone ) ) then return false end

	if ( CLIENT ) then return true end

	local ply = self:GetOwner()

	local key = self:GetClientNumber( "key" )
	local effect = self:GetClientInfo( "effect" )
	local toggle = self:GetClientNumber( "toggle" ) == 1
	local starton = self:GetClientNumber( "starton" ) == 1
	local scale = math.Clamp( self:GetClientNumber( "scale" ), 0.1, 6 )
	local delay = math.Clamp( self:GetClientNumber( "delay" ), 0.05, 20 )

	-- We shot an existing emitter - just change its values
	if ( IsValid( trace.Entity ) && trace.Entity:GetClass() == "gmod_emitter" && trace.Entity.pl == ply ) then

		trace.Entity:SetEffect( effect )
		trace.Entity:SetDelay( delay )
		trace.Entity:SetToggle( toggle )
		trace.Entity:SetScale( scale )

		numpad.Remove( trace.Entity.NumDown )
		numpad.Remove( trace.Entity.NumUp )

		trace.Entity.NumDown = numpad.OnDown( ply, key, "Emitter_On", trace.Entity )
		trace.Entity.NumUp = numpad.OnUp( ply, key, "Emitter_Off", trace.Entity )

		trace.Entity.key = key

		return true

	end

	if ( !self:GetWeapon():CheckLimit( "emitters" ) ) then return false end

	local pos = trace.HitPos
	local shouldWeld = ( trace.Entity != NULL && ( !trace.Entity:IsWorld() or worldweld ) )
	if ( !shouldWeld ) then
		pos = pos + trace.HitNormal
	end

	local ang = trace.HitNormal:Angle()
	ang:RotateAroundAxis( trace.HitNormal, 0 )

	local emitter = MakeEmitter( ply, key, delay, toggle, effect, starton, nil, scale, { Pos = pos, Angle = ang } )
	if ( !IsValid( emitter ) ) then return false end

	undo.Create( "gmod_emitter" )
		undo.AddEntity( emitter )

		-- Don't weld to world
		if ( shouldWeld ) then
			local weld = constraint.Weld( emitter, trace.Entity, 0, trace.PhysicsBone, 0, true, true )
			if ( IsValid( weld ) ) then
				ply:AddCleanup( "emitters", weld )
				undo.AddEntity( weld )
			end

			if ( IsValid( emitter:GetPhysicsObject() ) ) then emitter:GetPhysicsObject():EnableCollisions( false ) end
			emitter.nocollide = true
		end

		undo.SetPlayer( ply )
	undo.Finish()

	return true

end

--- Spawns an emitter, allowing welding to the world.
---@realm shared
---@param trace table Trace result from the tool gun.
---@return boolean bHandled True if the click was consumed.
function TOOL:RightClick( trace )

	return self:LeftClick( trace, true )

end

if ( SERVER ) then

	--- Creates and spawns a gmod_emitter entity with the given settings.
	---@realm server
	---@param ply Player Owning player.
	---@param key number Numpad key that toggles the emitter.
	---@param delay number Delay between emissions in seconds.
	---@param toggle boolean Whether the key toggles rather than holds the emitter.
	---@param effect string Effect name to emit.
	---@param starton boolean Whether the emitter starts switched on.
	---@param nocollide? boolean Whether the emitter's collisions are disabled.
	---@param scale number Effect scale multiplier.
	---@param Data? table Optional duplicator data, including Pos and Angle.
	---@return Entity emitter The created emitter entity, or NULL on failure.
	function MakeEmitter( ply, key, delay, toggle, effect, starton, nocollide, scale, Data )

		if ( IsValid( ply ) && !ply:CheckLimit( "emitters" ) ) then return NULL end

		local emitter = ents.Create( "gmod_emitter" )
		if ( !IsValid( emitter ) ) then return NULL end

		duplicator.DoGeneric( emitter, Data )
		emitter:SetEffect( effect )
		emitter:SetPlayer( ply )
		emitter:SetDelay( delay )
		emitter:SetToggle( toggle )
		emitter:SetOn( starton )
		emitter:SetScale( scale or 1 )

		emitter:Spawn()

		DoPropSpawnedEffect( emitter )
		duplicator.DoGenericPhysics( emitter, ply, Data )

		emitter.NumDown = numpad.OnDown( ply, key, "Emitter_On", emitter )
		emitter.NumUp = numpad.OnUp( ply, key, "Emitter_Off", emitter )

		if ( nocollide && IsValid( emitter:GetPhysicsObject() ) ) then
			emitter:GetPhysicsObject():EnableCollisions( false )
		end

		local ttable = {
			key = key,
			delay = delay,
			toggle = toggle,
			effect = effect,
			pl = ply,
			nocollide = nocollide,
			starton = starton,
			scale = scale
		}

		table.Merge( emitter:GetTable(), ttable )

		if ( IsValid( ply ) ) then
			ply:AddCount( "emitters", emitter )
			ply:AddCleanup( "emitters", emitter )
		end

		return emitter

	end

	duplicator.RegisterEntityClass( "gmod_emitter", MakeEmitter, "key", "delay", "toggle", "effect", "starton", "nocollide", "scale", "Data" )

end

--- Updates the position and visibility of the emitter ghost preview entity.
---@realm client
---@param ent Entity Ghost entity to update.
---@param ply Player Player whose eye trace drives placement.
function TOOL:UpdateGhostEmitter( ent, ply )

	if ( !IsValid( ent ) ) then return end

	local trace = ply:GetEyeTrace()
	if ( !trace.Hit or IsValid( trace.Entity ) && ( trace.Entity:GetClass() == "gmod_emitter" or trace.Entity:IsPlayer() ) ) then

		ent:SetNoDraw( true )
		return

	end

	ent:SetPos( trace.HitPos )
	ent:SetAngles( trace.HitNormal:Angle() )

	ent:SetNoDraw( false )

end

--- Maintains the emitter ghost entity each tick.
---@realm client
function TOOL:Think()

	if ( !IsValid( self.GhostEntity ) or self.GhostEntity:GetModel() != "models/props_lab/tpplug.mdl" ) then
		self:MakeGhostEntity( "models/props_lab/tpplug.mdl", vector_origin, angle_zero )
	end

	self:UpdateGhostEmitter( self.GhostEntity, self:GetOwner() )

end

local ConVarsDefault = TOOL:BuildConVarList()

--- Builds the emitter tool's context panel controls.
---@realm client
---@param CPanel Panel The control panel to populate.
function TOOL.BuildCPanel( CPanel )

	CPanel:Help( "#tool.emitter.desc" )
	CPanel:ToolPresets( "emitter", ConVarsDefault )

	CPanel:KeyBinder( "#tool.emitter.key", "emitter_key" )
	CPanel:NumSlider( "#tool.emitter.delay", "emitter_delay", 0.01, 2 )

	CPanel:NumSlider( "#tool.emitter.scale", "emitter_scale", 0, 6 )
	CPanel:ControlHelp( "#tool.emitter.scale.help" )

	CPanel:CheckBox( "#tool.emitter.toggle", "emitter_toggle" )
	CPanel:CheckBox( "#tool.emitter.starton", "emitter_starton" )

	local matselect = CPanel:MatSelect( "emitter_effect", nil, true, 0.25, 0.25 )
	for k, v in pairs( list.Get( "EffectType" ) ) do
		matselect:AddMaterialEx( v.print, v.material or "gui/effects/default.png", k, { emitter_effect = k } )
	end

	CPanel:AddItem( matselect )

end
