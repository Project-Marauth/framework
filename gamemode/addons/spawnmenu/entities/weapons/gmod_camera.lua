
AddCSLuaFile()

SWEP.ViewModel = Model( "models/weapons/c_arms_animations.mdl" )
SWEP.WorldModel = Model( "models/MaxOfS2D/camera.mdl" )

SWEP.Primary.ClipSize		= -1
SWEP.Primary.DefaultClip	= -1
SWEP.Primary.Automatic		= false
SWEP.Primary.Ammo			= "none"

SWEP.Secondary.ClipSize		= -1
SWEP.Secondary.DefaultClip	= -1
SWEP.Secondary.Automatic	= true
SWEP.Secondary.Ammo			= "none"

SWEP.PrintName	= "#gmod_camera"
SWEP.Author	= "Facepunch"

SWEP.Slot		= 5
SWEP.SlotPos	= 1

SWEP.DrawAmmo		= false
SWEP.DrawCrosshair	= false
SWEP.Spawnable		= true

SWEP.ShootSound = Sound( "NPC_CScanner.TakePhoto" )

SWEP.AutoSwitchTo	= false
SWEP.AutoSwitchFrom	= false

if ( SERVER ) then

	--
	-- A concommand to quickly switch to the camera
	--
	concommand.Add( "gmod_camera", function( ply, cmd, args )

		ply:SelectWeapon( "gmod_camera" )

	end )

end

--- Registers the Zoom and Roll networked variables for the camera.
---@realm shared
function SWEP:SetupDataTables()

	self:NetworkVar( "Float", 0, "Zoom" )
	self:NetworkVar( "Float", 1, "Roll" )

	if ( SERVER ) then
		self:SetZoom( 70 )
		self:SetRoll( 0 )
	end

end

--- Sets the camera's hold type when the weapon spawns.
---@realm shared
function SWEP:Initialize()

	self:SetHoldType( "camera" )

end

--- Reload resets the zoom (FOV) to the owner's desired FOV and clears any roll.
---@realm shared
function SWEP:Reload()

	local owner = self:GetOwner()

	if ( !owner:KeyDown( IN_ATTACK2 ) ) then self:SetZoom( owner:IsBot() && 75 || owner:GetInfoNum( "fov_desired", 75 ) ) end
	self:SetRoll( 0 )

end

--- Primary attack: plays the shoot effect and takes a screenshot via the jpeg console command.
---@realm shared
function SWEP:PrimaryAttack()

	self:DoShootEffect()

	-- If we're multiplayer this can be done totally clientside
	if ( !game.SinglePlayer() && SERVER ) then return end
	if ( CLIENT && !IsFirstTimePredicted() ) then return end

	local owner = self:GetOwner()
	if ( not owner:IsPlayer() ) then return end

	if ( CLIENT ) then
		RunConsoleCommand( "jpeg" )
	else
		owner:SendLua( [[RunConsoleCommand( "jpeg" )]] )
	end


end

--- Secondary attack: intentionally empty; zooming is handled in Tick.
---@realm shared
function SWEP:SecondaryAttack()
end

--- Per-tick handler that applies zoom and roll while the owner holds the secondary attack.
---@realm shared
function SWEP:Tick()

	local owner = self:GetOwner()

	if ( CLIENT && owner != marauth.client ) then return end -- If someone is spectating a player holding this weapon, bail

	local cmd = owner:GetCurrentCommand()

	if ( !cmd:KeyDown( IN_ATTACK2 ) ) then return end -- Not holding Mouse 2, bail

	self:SetZoom( math.Clamp( self:GetZoom() + cmd:GetMouseY() * FrameTime() * 6.6, 0.1, 175 ) ) -- Handles zooming
	self:SetRoll( self:GetRoll() + cmd:GetMouseX() * FrameTime() * 1.65 ) -- Handles rotation

end

--- Overrides the owner's field of view with the camera's current zoom.
---@realm shared
---@param current_fov number The owner's current FOV.
---@return number fov The camera's zoom value to use as FOV.
function SWEP:TranslateFOV( current_fov )

	return self:GetZoom()

end

--- Deploy handler; returns true to allow lastinv switching.
---@realm shared
---@return boolean bDeployed Always true.
function SWEP:Deploy()

	return true

end

--- On equip, initializes the zoom to the owner's desired FOV.
---@realm shared
function SWEP:Equip()

	local owner = self:GetOwner()

	if ( self:GetZoom() == 70 && owner:IsPlayer() && !owner:IsBot() ) then
		self:SetZoom( owner:GetInfoNum( "fov_desired", 75 ) )
	end

end

--- Prevents the camera from dropping when the owner dies.
---@realm shared
---@return boolean bDrop Always false.
function SWEP:ShouldDropOnDie() return false end

--- Plays the shutter sound, weapon animation, and (serverside in multiplayer) the camera flash effect.
---@realm shared
function SWEP:DoShootEffect()

	if ( self.NextShootEffect && self.NextShootEffect > CurTime() ) then return end
	self.NextShootEffect = CurTime() + 0.4

	local owner = self:GetOwner()

	self:EmitSound( self.ShootSound )
	self:SendWeaponAnim( ACT_VM_PRIMARYATTACK )
	owner:SetAnimation( PLAYER_ATTACK1 )

	if ( SERVER && !game.SinglePlayer() ) then

		--
		-- Note that the flash effect is only
		-- shown to other players!
		--

		local vPos = owner:GetShootPos()
		local vForward = owner:GetAimVector()

		local trace = {}
		trace.start = vPos
		trace.endpos = vPos + vForward * 256
		trace.filter = owner

		local tr = util.TraceLine( trace )

		local effectdata = EffectData()
		effectdata:SetOrigin( tr.HitPos )
		util.Effect( "camera_flash", effectdata, true )

	end

end

if ( SERVER ) then return end -- Only clientside lua after this line

SWEP.WepSelectIcon = surface.GetTextureID( "vgui/gmod_camera" )

-- Don't draw the weapon info on the weapon selection thing
function SWEP:DrawHUD() end
function SWEP:PrintWeaponInfo( x, y, alpha ) end

--- Restricts the HUD to only the weapon selection and chat elements while the camera is held.
---@realm client
---@param name string The HUD element name being queried.
---@return boolean bShouldDraw True if the named element may draw.
function SWEP:HUDShouldDraw( name )

	-- So we can change weapons
	if ( name == "CHudWeaponSelection" ) then return true end
	if ( name == "CHudChat" ) then return true end

	return false
end

--- Freezes view aiming while the owner holds (or just released) the secondary attack.
---@realm client
---@return boolean bFreeze True to freeze movement/aim this frame.
function SWEP:FreezeMovement()

	local owner = self:GetOwner()

	-- Don't aim if we're holding the right mouse button
	if ( owner:KeyDown( IN_ATTACK2 ) || owner:KeyReleased( IN_ATTACK2 ) ) then
		return true
	end

	return false

end

--- Applies the camera's roll to the view angles.
---@realm client
---@param ply Player The viewing player.
---@param origin Vector The view origin.
---@param angles Angle The view angles.
---@param fov number The current field of view.
---@return Vector origin The view origin.
---@return Angle angles The adjusted view angles.
---@return number fov The field of view.
function SWEP:CalcView( ply, origin, angles, fov )

	if ( self:GetRoll() != 0 ) then
		angles.Roll = self:GetRoll()
	end

	return origin, angles, fov

end

--- Scales mouse sensitivity proportionally to the camera zoom for finer aiming when zoomed in.
---@realm client
---@return number sensitivity The sensitivity multiplier.
function SWEP:AdjustMouseSensitivity()

	if ( self:GetOwner():KeyDown( IN_ATTACK2 ) ) then return 1 end

	return self:GetZoom() / 80

end
