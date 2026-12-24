--- Shared gamemode hooks for the spawnmenu. Each surface is gated by its own privilege - opening the menu, opening the context menu, the physics and gravity guns, entity properties, driving, and per-tool dispatch (`CanTool`, which additionally honours the acting group's tool allow/deny list).
---@realm shared
local ADDON = ADDON

local physgun_limited = CreateConVar("physgun_limited", "0", FCVAR_REPLICATED, "Prevent the Physics Gun from picking up certain map entities.")

local DEFAULT_BUILDING_TOOL_WEAPONS = {
    ["gmod_tool"] = true,
    ["swep_construction_kit"] = true,
    ["weapon_physgun"] = true
}

-- Tools that shift their target or pull on it once attached. Everything else on the tool gun leaves a saved object where it stands.
local MOVING_TOOLS = {
    ["axis"] = true,
    ["ballsocket"] = true,
    ["balloon"] = true,
    ["elastic"] = true,
    ["hoverball"] = true,
    ["hydraulic"] = true,
    ["leafblower"] = true,
    ["motor"] = true,
    ["muscle"] = true,
    ["pulley"] = true,
    ["rope"] = true,
    ["slider"] = true,
    ["thruster"] = true,
    ["weld"] = true,
    ["wheel"] = true,
    ["winch"] = true
}

--- Wrapper so we don't repeat the validity dance everywhere. Single-player gets a pass for solo play. Works on both realms: takes the actual player whose privilege to check, not LocalPlayer.
---@realm shared
---@param client Player Player to check.
---@param privilegeID string Privilege gating this action.
---@return boolean Whether the player holds it (or it is single-player).
local function Allowed(client, privilegeID)
    if ( game.SinglePlayer() ) then return true end
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return client:HasPrivilege(privilegeID)
end

local function GetLocalClient()
    if ( !CLIENT ) then return nil end
    if ( IsValid(marauth.client) ) then return marauth.client end

    return LocalPlayer()
end

--- Returns whether the player is holding a weapon that should route `+menu` to the Sandbox spawnmenu.
---@realm shared
---@param client Player Player whose active weapon to inspect.
---@return boolean hasBuildingTool Whether a configured build tool is currently active.
function marauth.spawnmenu.HasBuildingToolActive(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return false end

    local buildingToolWeapons = MARAUTH_CONFIG_BUILDING_TOOL_WEAPONS or DEFAULT_BUILDING_TOOL_WEAPONS

    return buildingToolWeapons[weapon:GetClass()] == true
end

--- Asks Build Mode whether a tool may touch an entity: tools that can shift it answer to the movement lock, the rest only to Safety Mode.
---@realm shared
---@param client Player Player using the toolgun.
---@param mode string Active tool mode name.
---@param entity Entity Entity the tool is acting on.
---@return boolean Whether Build Mode allows it.
local function BuilderAllowsTool(client, mode, entity)
    if ( MOVING_TOOLS[mode] ) then
        return marauth.builder:CanMove(client, entity)
    end

    return marauth.builder:CanManipulate(client, entity)
end

--- Gates whether a player may use a toolgun tool on the traced entity.
---@realm shared
---@param client Player Player using the toolgun.
---@param trace table Trace result pointing at the target.
---@param mode string Active tool mode name.
---@param tool table Tool object being used.
---@param button number Mouse button index (1 left, 2 right, 3 reload).
---@return boolean Whether the tool use is allowed.
function ADDON:CanTool(client, trace, mode, tool, button)
    if ( !Allowed(client, MARAUTH_PRIV_TOOLGUN) ) then return false end

    if ( marauth.builder and !BuilderAllowsTool(client, mode, trace.Entity) ) then return false end

    if ( marauth.builder and tool and tool.Objects ) then
        for _, object in pairs(tool.Objects) do
            if ( !BuilderAllowsTool(client, mode, object.Ent) ) then return false end
        end
    end

    local group = IsValid(client) and client:GetUsergroupData() or nil
    if ( istable(group) and !group:CanUseTool(mode) ) then return false end

    if ( mode == "physprop" and trace.Entity:IsValid() and (trace.Entity:GetClass() == "prop_vehicle_jeep" or trace.Entity:GetClass() == "prop_vehicle_apc") ) then
        return false
    end

    if ( trace.Entity.m_tblToolsAllowed ) then
        local bFound = false
        for _, v in pairs(trace.Entity.m_tblToolsAllowed) do
            if ( mode == v ) then bFound = true end
        end

        if ( !bFound ) then return false end
    end

    if ( trace.Entity.CanTool ) then
        return trace.Entity:CanTool(client, trace, mode, tool, button)
    end

    return true
end

--- Decides whether a player may apply a context-menu property to an entity.
---@realm shared
---@param client Player Player attempting the property.
---@param property string Property name being applied.
---@param ent Entity Target entity.
---@return boolean Whether the property is allowed.
local function CanUseProperty(client, property, ent)
    if ( !IsValid(ent) ) then return false end
    if ( !Allowed(client, MARAUTH_PRIV_PROPERTY) ) then return false end

    if ( marauth.builder and !marauth.builder:CanManipulate(client, ent) ) then return false end

    if ( SERVER and marauth.builder ) then marauth.builder:QueueProperty(client, ent, property) end

    if ( ent.m_tblToolsAllowed ) then
        local bFound = false
        for _, v in pairs(ent.m_tblToolsAllowed) do
            if ( property == v ) then bFound = true end
        end

        if ( !bFound ) then return false end
    end

    if ( property == "bonemanipulate" ) then
        if ( game.SinglePlayer() ) then return true end
        if ( ent:IsNPC() ) then return GetConVarNumber("sbox_bonemanip_npc") != 0 end
        if ( ent:IsPlayer() ) then return GetConVarNumber("sbox_bonemanip_player") != 0 end

        return GetConVarNumber("sbox_bonemanip_misc") != 0
    end

    if ( ent:IsWeapon() and IsValid(ent:GetOwner()) ) then return false end

    if ( ent.CanProperty ) then
        return ent:CanProperty(client, property)
    end

    return true
end

--- Gates whether a player may apply a context-menu property to an entity. A server-side pass fires `OnPlayerPropertyUsed(client, property, ent)`: the engine only asks the server when a player sends the property, so that pass is the last point it is visible from here. Build Mode's own permission probes are left out, because nobody used anything during one.
---@realm shared
---@param client Player Player attempting the property.
---@param property string Property name being applied.
---@param ent Entity Target entity.
---@return boolean Whether the property is allowed.
function ADDON:CanProperty(client, property, ent)
    local bAllowed = CanUseProperty(client, property, ent)

    if ( SERVER and bAllowed and !( marauth.builder and marauth.builder.bValidatingSandbox ) ) then
        hook.Run("OnPlayerPropertyUsed", client, property, ent)
    end

    return bAllowed
end

--- Gates whether a player may drive (possess) an entity.
---@realm shared
---@param client Player Player attempting to drive.
---@param ent Entity Target entity.
---@return boolean Whether driving is allowed.
function ADDON:CanDrive(client, ent)
    if ( !Allowed(client, MARAUTH_PRIV_DRIVE) ) then return false end

    if ( marauth.builder and !marauth.builder:CanMove(client, ent) ) then return false end

    local className = ent:GetClass()

    if ( ent:IsNPC() ) then
        if ( className == "npc_cscanner" ) then return true end
        if ( className == "npc_clawscanner" ) then return true end
        if ( className == "npc_manhack" ) then return true end
        if ( className == "npc_turret_floor" ) then return true end
        if ( className == "npc_rollermine" ) then return true end

        return false
    end

    if ( className == "prop_dynamic" ) then return false end
    if ( className == "prop_door" ) then return false end

    return true
end

--- Gates whether a player may edit an editable entity variable.
---@realm shared
---@param ent Entity Entity owning the variable.
---@param client Player Player attempting the edit.
---@param key string Variable key being edited.
---@param val any New value being set.
---@param editor table Editor descriptor table (may carry an `AdminOnly` flag).
---@return boolean Whether the edit is allowed.
function ADDON:CanEditVariable(ent, client, key, val, editor)
    if ( marauth.builder and !marauth.builder:CanManipulate(client, ent) ) then return false end

    local isAdmin = Allowed(client, MARAUTH_PRIV_EDIT_VARIABLE)
    if ( editor.AdminOnly and !isAdmin ) then return false end

    if ( isfunction(ent.CanEditVariables) ) then
        local bAllowed = ent:CanEditVariables(client)
        if ( SERVER and bAllowed and marauth.builder ) then marauth.builder:QueueProperty(client, ent, "editable variable") end

        return bAllowed
    end

    if ( SERVER and isAdmin and marauth.builder ) then marauth.builder:QueueProperty(client, ent, "editable variable") end

    return isAdmin
end

--- Gates whether a player may pick up an entity with the physics gun.
---@realm shared
---@param client Player Player using the physgun.
---@param ent Entity Target entity.
---@return boolean Whether the pickup is allowed.
function ADDON:PhysgunPickup(client, ent)
    if ( !Allowed(client, MARAUTH_PRIV_PHYSGUN) ) then return false end

    if ( marauth.builder and !marauth.builder:CanMove(client, ent) ) then return false end

    if ( ent:GetPersistent() and GetConVarString("sbox_persist"):Trim() != "" ) then return false end

    if ( ent:IsValid() and ent.PhysgunPickup ) then
        return ent:PhysgunPickup(client)
    end

    if ( ent.PhysgunDisabled ) then return false end

    local className = ent:GetClass()
    if ( className == "player" ) then return false end

    if ( physgun_limited:GetBool() ) then
        if ( string.find(className, "prop_dynamic") ) then return false end
        if ( string.find(className, "prop_door") ) then return false end
        if ( className == "func_physbox" and ent:HasSpawnFlags(SF_PHYSBOX_MOTIONDISABLED) ) then return false end
        if ( string.find(className, "prop_") and (ent:HasSpawnFlags(SF_PHYSPROP_MOTIONDISABLED) or ent:HasSpawnFlags(SF_PHYSPROP_PREVENT_PICKUP)) ) then return false end
        if ( className != "func_physbox" and string.find(className, "func_") ) then return false end
    end

    return true
end

--- Gates whether a player may pick up an entity with the gravity gun.
---@realm shared
---@param client Player Player using the gravity gun.
---@param ent Entity Target entity.
---@return boolean Whether the pickup is allowed.
function ADDON:GravGunPickupAllowed(client, ent)
    if ( !Allowed(client, MARAUTH_PRIV_GRAVGUN) ) then return false end

    if ( marauth.builder and !marauth.builder:CanMove(client, ent) ) then return false end

    if ( ent:IsValid() and ent.GravGunPickupAllowed ) then
        return ent:GravGunPickupAllowed(client)
    end

    return true
end

--- Gates whether a player may punt an entity with the gravity gun.
---@realm shared
---@param client Player Player using the gravity gun.
---@param ent Entity Target entity.
---@return boolean Whether the punt is allowed.
function ADDON:GravGunPunt(client, ent)
    if ( !Allowed(client, MARAUTH_PRIV_GRAVGUN) ) then return false end

    if ( marauth.builder and !marauth.builder:CanMove(client, ent) ) then return false end

    if ( ent:IsValid() and ent.GravGunPunt ) then
        return ent:GravGunPunt(client)
    end

    return true
end

--- Reads map entity key-values that toggle physgun/tool permissions on the entity.
---@realm shared
---@param ent Entity Entity the key-value belongs to.
---@param key string Key-value name.
---@param value string Key-value value.
function ADDON:EntityKeyValue(ent, key, value)
    if ( key == "gmod_allowphysgun" and value == "0" ) then
        ent.PhysgunDisabled = true
    end

    if ( key == "gmod_allowtools" ) then
        ent.m_tblToolsAllowed = string.Explode(" ", value)
    end
end

-- The `*Enabled` hooks decide whether the menu VGUI gets created at all. We always return true here so the panels exist; admin status can change at runtime (rank promotions) and we'd lose the only chance to build the menu otherwise. The `*Open` hooks below are the actual admin gate that runs each time the player presses Q / C.
function ADDON:SpawnMenuEnabled()
    return true
end

function ADDON:ContextMenuEnabled()
    return true
end

function ADDON:SpawnMenuOpen()
    local client = GetLocalClient()
    return Allowed(client, MARAUTH_PRIV_SPAWNMENU) and (marauth.spawnmenu.HasBuildingToolActive(client) or marauth.builder and marauth.builder:IsBuilding(client))
end

--- Returns whether the context menu should show its building surfaces (desktop widgets and the active tool's panel): the context menu privilege, plus a building tool in hand or Build Mode.
---@realm shared
---@param client Player Player opening the menu.
---@return boolean bFull Whether the building surfaces are shown.
function marauth.spawnmenu.HasFullContextMenu(client)
    if ( !Allowed(client, MARAUTH_PRIV_CONTEXTMENU) ) then return false end
    if ( marauth.spawnmenu.HasBuildingToolActive(client) ) then return true end

    return marauth.builder != nil and marauth.builder:IsBuilding(client) == true
end

--- The context menu opens for everyone, whatever they hold, so anyone can right click entities and themselves. What it shows beyond that is decided by `HasFullContextMenu`, and every property still checks `CanProperty`.
function ADDON:ContextMenuOpen()
    return true
end
