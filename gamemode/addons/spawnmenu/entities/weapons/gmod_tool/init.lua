marauth.util:Include("marauth/gamemode/addons/spawnmenu/entities/weapons/gmod_tool/shared.lua")
-- cl_init.lua's Include calls only run client-side, so we explicitly AddCSLuaFile cl_viewscreen.lua here so the client receives it.
marauth.util:Include("marauth/gamemode/addons/spawnmenu/entities/weapons/gmod_tool/cl_viewscreen.lua")

--- Console command for switching tool mode. Admin gate is enforced server-side: regular players can run the command, but it's a no-op for them.
---@realm server
---@param client Player Player who ran the command.
---@param command string Name of the console command.
---@param arguments table Argument list; the first entry is the target tool mode.
local function CC_GMOD_Tool(client, command, arguments)
    if ( !marauth.util:IsValidPlayer(client) or !client:HasPrivilege(MARAUTH_PRIV_TOOLGUN) ) then return end

    local targetMode = arguments[1]
    if ( !isstring(targetMode) or targetMode == "" ) then return end

    local group = client:GetUsergroupData()
    if ( istable(group) and !group:CanUseTool(targetMode) ) then return end
    if ( GetConVarNumber("toolmode_allow_" .. targetMode) != 1 ) then return end

    client:ConCommand("gmod_toolmode " .. targetMode)
    client:SelectWeapon("gmod_tool")
end

concommand.Add("gmod_tool", CC_GMOD_Tool, nil, nil, { FCVAR_SERVER_CAN_EXECUTE })
