local gmod_drawhelp = CreateClientConVar("gmod_drawhelp", "1", true, false, "Should the tool HUD be displayed when the tool gun is active?")
local gmod_toolmode = CreateClientConVar("gmod_toolmode", "rope", true, true, "Currently selected tool mode for the Tool Gun.")
CreateClientConVar("gmod_drawtooleffects", "1", true, false, "Should tools draw certain UI elements or effects? (Will not work for all tools)")

cvars.AddChangeCallback("gmod_toolmode", function(name, old, new)
    if ( old == new ) then return end
    if ( !spawnmenu or !spawnmenu.ActivateTool ) then return end

    spawnmenu.ActivateTool(new, true)
end, "gmod_toolmode_panel")

marauth.util:Include("marauth/gamemode/addons/spawnmenu/entities/weapons/gmod_tool/shared.lua")
marauth.util:Include("marauth/gamemode/addons/spawnmenu/entities/weapons/gmod_tool/cl_viewscreen.lua")

SWEP.Slot          = 5
SWEP.SlotPos       = 6
SWEP.DrawAmmo      = false
SWEP.DrawCrosshair = true

SWEP.WepSelectIcon = surface.GetTextureID("vgui/gmod_tool")
SWEP.Gradient      = surface.GetTextureID("gui/gradient")
SWEP.InfoIcon      = surface.GetTextureID("gui/info")

SWEP.ToolNameHeight = 0
SWEP.InfoBoxHeight  = 0

surface.CreateFont("GModToolName", {
    font     = "Roboto Bk",
    size     = 80,
    weight   = 1000,
    extended = true,
})

surface.CreateFont("GModToolSubtitle", {
    font     = "Roboto Bk",
    size     = 24,
    weight   = 1000,
    extended = true,
})

surface.CreateFont("GModToolHelp", {
    font     = "Roboto Bk",
    size     = 17,
    weight   = 1000,
    extended = true,
})

--- Draws the toolgun HUD: the active tool's name, description, and stage/operation help information.
---@realm client
function SWEP:DrawHUD()
    local mode = gmod_toolmode:GetString()
    local toolObject = self:GetToolObject()

    if ( !toolObject ) then return end
    if ( marauth.client and IsValid(marauth.client:GetVehicle()) and !marauth.client:GetAllowWeaponsInVehicle() ) then return end

    toolObject:DrawHUD()

    if ( !gmod_drawhelp:GetBool() ) then return end

    local x, y = 50, 40
    local w, h = 0, 0

    local TextTable = {}
    local QuadTable = {}

    QuadTable.texture = self.Gradient
    QuadTable.color   = Color(10, 10, 10, 180)

    QuadTable.x = 0
    QuadTable.y = y - 8
    QuadTable.w = 600
    QuadTable.h = self.ToolNameHeight - ( y - 8 )
    draw.TexturedQuad(QuadTable)

    TextTable.font  = "GModToolName"
    TextTable.color = Color(240, 240, 240, 255)
    TextTable.pos   = { x, y }
    TextTable.text  = "#tool." .. mode .. ".name"
    w, h = draw.TextShadow(TextTable, 2)
    y = y + h

    TextTable.font = "GModToolSubtitle"
    TextTable.pos  = { x, y }
    TextTable.text = "#tool." .. mode .. ".desc"
    w, h = draw.TextShadow(TextTable, 1)
    y = y + h + 8

    self.ToolNameHeight = y

    QuadTable.y = y
    QuadTable.h = self.InfoBoxHeight
    local alpha = math.Clamp(255 + (toolObject.LastMessage - CurTime()) * 800, 10, 255)
    QuadTable.color = Color(alpha, alpha, alpha, 230)
    draw.TexturedQuad(QuadTable)

    y = y + 4

    TextTable.font = "GModToolHelp"

    if ( !toolObject.Information ) then
        TextTable.pos = { x + self.InfoBoxHeight, y }
        TextTable.text = toolObject:GetHelpText()
        w, h = draw.TextShadow(TextTable, 1)

        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetTexture(self.InfoIcon)
        surface.DrawTexturedRect(x + 1, y + 1, h - 3, h - 3)

        self.InfoBoxHeight = h + 8

        return
    end

    local h2 = 0

    for _, v in pairs(toolObject.Information) do
        if ( isstring(v) ) then v = { name = v } end

        local name = v.name

        if ( !name ) then continue end
        if ( v.stage and v.stage != self:GetStage() ) then continue end
        if ( v.op and v.op != toolObject:GetOperation() ) then continue end

        local txt = "#tool." .. mode .. "." .. name
        if ( name == "info" ) then txt = toolObject:GetHelpText() end

        TextTable.text = txt
        TextTable.pos  = { x + 21, y + h2 }

        w, h = draw.TextShadow(TextTable, 1)

        local icon1 = v.icon
        local icon2 = v.icon2

        if ( !icon1 ) then
            if ( string.StartsWith(name, "info") ) then icon1 = "gui/info" end
            if ( string.StartsWith(name, "left") ) then icon1 = "gui/lmb.png" end
            if ( string.StartsWith(name, "right") ) then icon1 = "gui/rmb.png" end
            if ( string.StartsWith(name, "reload") ) then icon1 = "gui/r.png" end
            if ( string.StartsWith(name, "use") ) then icon1 = "gui/e.png" end
        end

        if ( !icon2 and !string.StartsWith(name, "use") and string.EndsWith(name, "use") ) then icon2 = "gui/e.png" end

        self.Icons = self.Icons or {}
        if ( icon1 and !self.Icons[icon1] ) then self.Icons[icon1] = Material(icon1) end
        if ( icon2 and !self.Icons[icon2] ) then self.Icons[icon2] = Material(icon2) end

        if ( icon1 and self.Icons[icon1] and !self.Icons[icon1]:IsError() ) then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(self.Icons[icon1])
            surface.DrawTexturedRect(x, y + h2, 16, 16)
        end

        if ( icon2 and self.Icons[icon2] and !self.Icons[icon2]:IsError() ) then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(self.Icons[icon2])
            surface.DrawTexturedRect(x - 25, y + h2, 16, 16)

            draw.SimpleText("+", "default", x - 8, y + h2 + 2, color_white)
        end

        h2 = h2 + h
    end

    self.InfoBoxHeight = h2 + 8
end

--- Forwards SetStage to the active tool object.
---@realm client
---@return any ... The tool object's SetStage return values.
function SWEP:SetStage(...)
    if ( !self:GetToolObject() ) then return end

    return self:GetToolObject():SetStage(...)
end

--- Forwards GetStage to the active tool object.
---@realm client
---@return any ... The tool object's GetStage return values.
function SWEP:GetStage(...)
    if ( !self:GetToolObject() ) then return end

    return self:GetToolObject():GetStage(...)
end

--- Forwards ClearObjects to the active tool object.
---@realm client
function SWEP:ClearObjects(...)
    if ( !self:GetToolObject() ) then return end

    self:GetToolObject():ClearObjects(...)
end

--- Forwards StartGhostEntities to the active tool object.
---@realm client
function SWEP:StartGhostEntities(...)
    if ( !self:GetToolObject() ) then return end

    self:GetToolObject():StartGhostEntities(...)
end

--- Suppresses the default weapon info drawing in the weapon selection menu.
---@realm client
---@param x number The horizontal draw position.
---@param y number The vertical draw position.
---@param alpha number The draw alpha.
function SWEP:PrintWeaponInfo(x, y, alpha)
end

--- Forwards FreezeMovement to the active tool object.
---@realm client
---@return boolean bFreeze True to freeze movement this frame.
function SWEP:FreezeMovement()
    if ( !self:GetToolObject() ) then return false end

    return self:GetToolObject():FreezeMovement()
end

--- Called when the toolgun's Lua is reloaded; no-op placeholder.
---@realm client
function SWEP:OnReloaded()
end

-- Registers every tool sitting in `SWEP.Tool` (the gmod_tool weapon's tool table) into the spawnmenu's tool menu. This is the hook Sandbox's `stool.lua` provided that gets ALL tool definitions (sandbox stools, marauth's zone / npc_inspect / scene tools, etc.) to appear in the Q-menu sidebar.
hook.Add("PopulateToolMenu", "marauth.spawnmenu.PopulateTools", function()
    local toolgun = weapons.GetStored("gmod_tool")
    if ( !toolgun or !istable(toolgun.Tool) ) then return end

    for toolName, tool in pairs(toolgun.Tool) do
        if ( tool.AddToMenu == false ) then continue end

        spawnmenu.AddToolMenuOption(
            tool.Tab or "Main",
            tool.Category or "New Category",
            toolName,
            tool.Name or ("#" .. toolName),
            tool.Command or ("gmod_tool " .. toolName),
            tool.ConfigName or toolName,
            tool.BuildCPanel
        )
    end
end)

-- Spawnmenu search provider for tools (mirrors Sandbox's `search.AddProvider` from `stool.lua`).
search.AddProvider(function(str)
    local toolgun = weapons.GetStored("gmod_tool")
    if ( !toolgun or !istable(toolgun.Tool) ) then return {} end

    local list = {}
    for k, v in pairs(toolgun.Tool) do
        local niceName = v.Name or ("#" .. k)
        if ( niceName:StartsWith("#") ) then niceName = language.GetPhrase(niceName:sub(2)) end

        if ( !k:lower():find(str, nil, true) and !niceName:lower():find(str, nil, true) ) then continue end

        local entry = {
            text  = niceName,
            icon  = spawnmenu.CreateContentIcon("tool", nil, {
                spawnname = k,
                nicename  = v.Name or ("#" .. k),
            }),
            words = { k },
        }

        table.insert(list, entry)

        if ( #list >= GetConVarNumber("sbox_search_maxresults") / 32 ) then break end
    end

    return list
end)

-- Spawnmenu icon for tools (used by the search results).
spawnmenu.AddContentType("tool", function(container, obj)
    if ( !obj.spawnname ) then return end

    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType("tool")
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename or ("#tool." .. obj.spawnname .. ".name"))
    icon:SetMaterial("gui/tool.png")

    icon.DoClick = function()
        spawnmenu.ActivateTool(obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    if ( IsValid(container) ) then
        container:Add(icon)
    end

    return icon
end)
