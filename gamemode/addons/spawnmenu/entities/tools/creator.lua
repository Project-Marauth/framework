--- Stock Sandbox creator stool: spawns SENTs, vehicles, NPCs, weapons or props from the spawnmenu.
---@realm shared

TOOL.AddToMenu = false
TOOL.ClientConVar[ "type" ] = "0"
TOOL.ClientConVar[ "name" ] = "0"
TOOL.ClientConVar[ "override" ] = ""

TOOL.Information = { { name = "left" } }

function TOOL:LeftClick( trace )

	local type = self:GetClientNumber( "type", 0 )
	local name = self:GetClientInfo( "name" )

	if ( CLIENT ) then return true end

	if ( type == 0 ) then

		marauth.spawnmenu.SpawnSENT( self:GetOwner(), name, trace )

	elseif ( type == 1 ) then

		marauth.spawnmenu.SpawnVehicle( self:GetOwner(), name, trace )

	elseif ( type == 2 ) then

		-- Load a weapon just like left clicking would
		local weapon = ""
		local gmod_npcweapon = self:GetOwner():GetInfo( "gmod_npcweapon" )
		if ( gmod_npcweapon != "" ) then
			weapon = gmod_npcweapon
		else
			local NPCinfo = list.GetEntry( "NPC", name )
			weapon = table.Random( NPCinfo and NPCinfo.Weapons or {} ) or ""
		end

		local override = self:GetOwner():GetInfo( "creator_override" )
		if ( override != "" ) then weapon = override end

		marauth.spawnmenu.SpawnNPC( self:GetOwner(), name, weapon, trace )

	elseif ( type == 3 ) then

		marauth.spawnmenu.SpawnWeapon( self:GetOwner(), name, trace )

	elseif ( type == 4 ) then

		marauth.spawnmenu.SpawnModel( self:GetOwner(), nil, { name } ) -- Props

	end

	return true

end
