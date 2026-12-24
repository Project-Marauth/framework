--- Loads mounted addons' Sandbox tool definitions into Marauth's tool registry.
---@realm shared

local ADDON_TOOL_DIRECTORY = "weapons/gmod_tool/stools/"

--- Includes a tool with Sandbox's shared realm and registration hook contracts.
---@param path string LUA-relative tool script path.
---@param mode string Lowercase tool mode shared by both realms.
local function RegisterAddonTool(path, mode)
    marauth.util:Include(path, "shared", true)
    TOOL:CreateConVars()

    if ( hook.Run("PreRegisterTOOL", TOOL, mode) == false ) then return end

    marauth.tool.stored[mode] = TOOL
end

--- Discovers Workshop and folder addon tools at Sandbox's standard path, preserving them across toolgun reloads.
---@realm shared
function marauth.spawnmenu:LoadAddonTools()
    local files = file.Find(ADDON_TOOL_DIRECTORY .. "*.lua", "LUA")

    for _, fileName in ipairs(files) do
        local mode = string.lower(string.StripExtension(fileName))
        local previousTool = TOOL

        TOOL = marauth.tool.meta:Create()
        TOOL.Mode = mode

        local bOk, err = pcall(RegisterAddonTool, ADDON_TOOL_DIRECTORY .. fileName, mode)
        TOOL = previousTool

        if ( !bOk ) then
            marauth.util:PrintWarning("Failed to register addon tool " .. mode .. ": " .. tostring(err))
        end
    end

    marauth.tool:FlushPending()
end
