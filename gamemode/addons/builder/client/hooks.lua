--- Client lifecycle and preview input for live Build Mode.
---@realm client

local ADDON = ADDON
local BUILDER = marauth.builder

hook.Remove("Think", "marauth.builder.catalogue")
hook.Remove("PlayerBindPress", "marauth.builder.wheel")

local RETIRED_TOOL_MODES = {
    "builder_entity",
    "builder_lootable",
    "builder_manage",
    "builder_npc",
    "builder_prop",
    "builder_zone",
    "zone",
    "npc_chain",
    "npc_inspect",
    "npc_place",
}

--- Removes cached tools and export commands left by a client hot reload.
function BUILDER:RetireLegacyTools()
    local stored = marauth.tool and marauth.tool.stored or {}
    local definition = weapons.GetStored("gmod_tool")

    for _, mode in ipairs(RETIRED_TOOL_MODES) do
        stored[mode] = nil

        if ( definition and definition.Tool ) then
            definition.Tool[mode] = nil
        end
    end

    for _, entity in ents.Iterator() do
        if ( entity:GetClass() == "gmod_tool" and istable(entity.Tool) ) then
            for _, mode in ipairs(RETIRED_TOOL_MODES) do
                local tool = entity.Tool[mode]
                if ( tool and tool.ReleaseGhostEntity ) then
                    tool:ReleaseGhostEntity()
                end

                entity.Tool[mode] = nil
            end
        end
    end

    local commands = marauth.command and marauth.command.registry or {}
    commands.builderexport = nil
    commands.builderclear = nil

    local mode = GetConVar("gmod_toolmode")
    if ( mode and table.HasValue(RETIRED_TOOL_MODES, mode:GetString()) ) then
        RunConsoleCommand("gmod_toolmode", "weld")
    end
end

--- Refreshes authoring data after a client load or addon refresh.
function BUILDER:RefreshClient()
    self:RetireLegacyTools()

    if ( !self:CanUse(LocalPlayer()) ) then
        return
    end

    self:Request()
end

function ADDON:InitPostEntity()
    timer.Simple(1, function()
        BUILDER:RefreshClient()
    end)
end

function ADDON:OnReloaded()
    BUILDER:ClearPreview()

    timer.Simple(1, function()
        BUILDER:RefreshClient()
    end)
end

--- Updates local preview positions and detects a completed preview click.
function BUILDER:ThinkClient()
    if ( !self:IsBuilding(LocalPlayer()) ) then
        if ( self.preview ) then
            self:ClearPreview()
        end

        return
    end

    self:UpdatePreview()
end

function ADDON:Think()
    BUILDER:ThinkClient()
end

--- Consumes placement preview inputs while ordinary Sandbox controls remain active elsewhere.
---@param client Player Local player.
---@param bind string Input binding.
---@param bPressed boolean Whether the key was pressed.
---@return boolean|nil bHandled
function ADDON:PlayerBindPress(client, bind, bPressed)
    if ( !bPressed or !BUILDER.preview or vgui.CursorVisible() ) then
        return
    end

    if ( !BUILDER:IsBuilding(client) ) then
        return
    end

    if ( bind == "+attack" ) then
        BUILDER:CommitPreview()
        return true
    elseif ( bind == "+attack2" ) then
        BUILDER:ClearPreview()
        return true
    elseif ( bind == "invnext" or bind == "invprev" ) then
        BUILDER.preview.yaw = ( BUILDER.preview.yaw or 0 ) + ( bind == "invnext" and 15 or -15 )
        return true
    end
end
