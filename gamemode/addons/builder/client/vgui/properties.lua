--- Context-menu authoring actions for ordinary Sandbox entities.
---@realm client

local BUILDER = marauth.builder
local ui = BUILDER.creativeUI

--- Prompts for a named creative object with open cinematic controls.
---@param title string Dialog title.
---@param callback function Callback receiving the trimmed name.
function BUILDER:PromptName(title, callback)
    local modal = ui.Modal(title, ScreenScale(155), ScreenScale(64))
    local entry = ui.Field(modal, marauth.language:Get("builder.panel.name.label"), marauth.language:Get("builder.panel.name.placeholder"))
    local save = modal:Add("marauth.builder.action")
    save:Dock(BOTTOM)
    save:SetTall(ScreenScale(12))
    save:SetAction(marauth.language:Get("builder.panel.action.save"), MARAUTH_COLOR_SUCCESS)

    save:SetCallback(function()
        local name = string.Trim(entry:GetValue() or "")
        if ( name == "" ) then
            return
        end

        modal:Close()
        callback(name)
    end)

    entry:RequestFocus()
end

--- Returns layer metadata as a stable array for menu pickers.
---@return table layers
function BUILDER:GetLayers()
    local layers = {}

    for key, layer in pairs(self.metadata.layers or {}) do
        if ( !istable(layer) ) then
            continue
        end

        local entry = table.Copy(layer)
        entry.id = entry.id or key
        layers[#layers + 1] = entry
    end

    table.sort(layers, function(a, b)
        if ( a.id == "base" ) then
            return true
        end

        if ( b.id == "base" ) then
            return false
        end

        return ( a.name or a.id ) < ( b.name or b.id )
    end)

    return layers
end

--- Resolves a saved group or layer identifier to its staff-facing name.
---@param key string Metadata collection name.
---@param id? string Saved identifier.
---@return string name
function BUILDER:GetLibraryName(key, id)
    if ( !id or id == "" ) then
        return key == "groups" and marauth.language:Get("builder.panel.library.no_group") or marauth.language:Get("builder.panel.library.base")
    end

    for entryID, entry in pairs(self.metadata[key] or {}) do
        if ( istable(entry) and ( entry.id == id or entryID == id ) ) then
            return entry.name or id
        end
    end

    return id
end

--- Opens the selected objects' context actions without changing live objects.
---@param entity? Entity Optional aimed object.
function BUILDER:OpenActionMenu(entity)
    if ( !self:IsBuilding(LocalPlayer()) ) then
        return
    end

    local menu = ui.StyleMenu(DermaMenu())
    self:PopulateActions(menu, entity)
    menu:Open()
end

--- Starts a live role spawn-point draft with the same placement controls as prefabs.
function BUILDER:OpenSpawnMenu()
    local client = LocalPlayer()
    if ( !self:IsBuilding(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) ) then
        return
    end

    local menu = ui.StyleMenu(DermaMenu())
    local registries = {
        { name = marauth.language:Get("builder.panel.role.faction"), id = "faction", registry = marauth.faction },
        { name = marauth.language:Get("builder.panel.role.class"), id = "class", registry = marauth.class },
    }

    for i = 1, #registries do
        local kind = registries[i]
        local roles = kind.registry:GetAll()
        local submenu = menu:AddSubMenu(marauth.language:Get("builder.panel.spawn.submenu", kind.name))

        for j = 1, #roles do
            local role = roles[j]
            submenu:AddOption(marauth.language:Translate(role.name or role.id), function()
                self:ClearPreview()

                self.preview = {
                    action = "spawn_create",
                    data = {
                        roleKind = kind.id,
                        roleID = role.id or role.uniqueID or role.index,
                        name = role.name or role.id,
                    },
                    name = marauth.language:Get("builder.panel.spawn.submenu", role.name or role.id),
                    follow = true,
                    relative = true,
                    yaw = client:EyeAngles().y,
                }

                self:CreateGhosts({ { pos = vector_origin, ang = angle_zero } })
                self:UpdatePreview()
                hook.Run("OnBuilderPreviewUpdated", self.preview)

                if ( IsValid(self.window) ) then
                    self.window:Close()
                end
            end)
        end
    end

    menu:Open()
end

--- Populates a context menu with server-validated persistence and creative actions.
---@param menu Panel Context menu.
---@param entity? Entity Target entity.
function BUILDER:PopulateActions(menu, entity)
    local bEligible = self:CanOfferAdoption(entity)
    local record = bEligible and self:GetEntityRecord(entity) or nil

    if ( bEligible and !record ) then
        menu:AddOption(marauth.language:Get("builder.panel.menu.make_permanent"), function()
            self:SendAction("adopt", { entity = entity:EntIndex() })
        end)
    end

    if ( record ) then
        menu:AddOption(marauth.language:Get("builder.panel.menu.rename_object"), function()
            self:PromptName(marauth.language:Get("builder.panel.menu.rename_object"), function(name)
                self:SendAction("rename", { ids = { record.id }, name = name })
            end)
        end)

        menu:AddOption(self.selection[record.id] and marauth.language:Get("builder.panel.menu.remove_from_selection") or marauth.language:Get("builder.panel.menu.add_to_selection"), function()
            self:Select(record.id)
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.select_only"), function()
            self:ClearSelection()
            self:Select(record.id, true)
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.use_alignment_reference"), function()
            self:Select(record.id, true)
            table.RemoveByValue(self.selectionOrder, record.id)
            table.insert(self.selectionOrder, 1, record.id)
            hook.Run("OnBuilderSelectionUpdated", self:GetSelected())
        end)

        if ( isstring(record.group) and record.group != "" ) then
            menu:AddOption(marauth.language:Get("builder.panel.menu.select_group"), function()
                self:SelectGroup(record.group)
            end)
        end

        menu:AddSpacer()
    end

    local ids = self:GetSelected()

    if ( #ids > 0 ) then
        if ( #ids == 1 and !record ) then
            menu:AddOption(marauth.language:Get("builder.panel.menu.rename_selected"), function()
                self:PromptName(marauth.language:Get("builder.panel.menu.rename_object"), function(name)
                    self:SendAction("rename", { ids = { ids[1] }, name = name })
                end)
            end)
        end

        menu:AddOption(marauth.language:Get("builder.panel.menu.move_selection"), function()
            self:PreviewSelection("transform", "move")
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.duplicate_selection"), function()
            self:PreviewSelection("duplicate")
        end)

        local align = menu:AddSubMenu(marauth.language:Get("builder.panel.menu.align_to_first"))
        local presets = {
            { name = marauth.language:Get("builder.panel.align.x"), id = "align_x" },
            { name = marauth.language:Get("builder.panel.align.y"), id = "align_y" },
            { name = marauth.language:Get("builder.panel.align.z"), id = "align_z" },
            { name = marauth.language:Get("builder.panel.align.rotation"), id = "align_angles" },
        }

        for i = 1, #presets do
            local preset = presets[i]
            align:AddOption(marauth.language:Get("builder.panel.menu.preview", preset.name), function()
                self:PreviewSelection("transform", preset.id)
            end)
        end

        local snap = menu:AddSubMenu(marauth.language:Get("builder.panel.menu.snap_grid"))

        for _, grid in ipairs({ 8, 16, 32, 64 }) do
            snap:AddOption(marauth.language:Get("builder.panel.menu.units_preview", grid), function()
                self:PreviewSelection("transform", "snap", grid)
            end)
        end

        menu:AddOption(marauth.language:Get("builder.panel.menu.name_group"), function()
            self:PromptName(marauth.language:Get("builder.panel.group.title"), function(name)
                self:SendAction("group", { ids = ids, name = name })
            end)
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.ungroup"), function()
            self:SendAction("ungroup", { ids = ids })
        end)

        local layerMenu = menu:AddSubMenu(marauth.language:Get("builder.panel.menu.assign_layer"))
        local layers = self:GetLayers()

        for i = 1, #layers do
            local layer = layers[i]
            layerMenu:AddOption(marauth.language:Translate(layer.name or layer.id), function()
                self:SendAction("assign_layer", { ids = ids, layer = layer.id })
            end)
        end

        menu:AddOption(marauth.language:Get("builder.panel.menu.save_prefab"), function()
            self:PromptName(marauth.language:Get("builder.panel.prefab.save_title"), function(name)
                self:SendAction("prefab_save", { ids = ids, name = name })
            end)
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.delete_saved"), function()
            ui.Confirm(marauth.language:Get("builder.panel.delete.title"), marauth.language:GetPlural("builder.panel.delete.body", #ids), marauth.language:Get("builder.panel.action.delete"), MARAUTH_COLOR_ERROR, function()
                self:SendAction("delete", { ids = ids })
            end)
        end)

        menu:AddOption(marauth.language:Get("builder.panel.menu.clear_selection"), function()
            self:ClearSelection()
        end)

        menu:AddSpacer()
    end

    menu:AddOption(marauth.language:Get("builder.panel.menu.redo"), function()
        self:SendAction("redo")
    end)
end

marauth.language:AddEngine("marauth.builder.panel.build_mode", "builder.panel.menu.build_mode")

properties.Add("marauth_build", {
    MenuLabel = "#marauth.builder.panel.build_mode",
    Order = 950,
    PrependSpacer = true,
    MenuIcon = "icon16/bricks.png",
    Filter = function(_, entity, client)
        if ( !BUILDER:IsBuilding(client) or !IsValid(entity) ) then
            return false
        end

        if ( !BUILDER:CanOfferAdoption(entity) ) then
            return false
        end

        return hook.Run("CanProperty", client, "marauth_build", entity) != false
    end,
    Action = function(_, entity)
        BUILDER:OpenActionMenu(entity)
    end,
    MenuOpen = function(_, option, entity)
        BUILDER:PopulateActions(ui.StyleMenu(option:AddSubMenu()), entity)
    end,
})
