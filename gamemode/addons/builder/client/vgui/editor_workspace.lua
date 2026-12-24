--- The World Editor window: Hammer's four views, tool strip and docked panels around the live authored objects and zones.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor

if ( isfunction(EDITOR.PreparePanelReload) ) then
    EDITOR:PreparePanelReload()
end

local ui = EDITOR.panelUI

local VIEW_KINDS = { "perspective", "top", "front", "side" }
local VIEW_MAXIMIZE_SPLITS = { { 1, 1 }, { 0, 1 }, { 1, 0 }, { 0, 0 } }
local CATALOGUE_CATEGORIES = { "all", "props", "entities", "npcs", "lootables", "zones", "spawns", "prefabs" }
local ROW_HEIGHT = ScreenScale(9.5)
local HEADING_HEIGHT = ScreenScale(8.5)
local CATALOGUE_TIMEOUT = 8
local CATALOGUE_RETRIES = 2
local OPERATION_TIMEOUT = 10
local INTRO_TIME = 0.42
local VISIBILITY_CATEGORIES = {
    { id = "zones", label = "@builder.panel.category.zones", glyph = "zone", type = "zone_box" },
    { id = "props", label = "@builder.panel.category.props", glyph = "prop", type = "prop" },
    { id = "npcs", label = "@builder.panel.category.npcs", glyph = "npc", type = "npc" },
    { id = "lootables", label = "@builder.panel.category.lootables", glyph = "lootable", type = "lootable" },
    { id = "spawns", label = "@builder.panel.category.spawn_points", glyph = "spawn", type = "spawn" },
    { id = "entities", label = "@builder.panel.category.other_entities", glyph = "entity", type = "entity" },
    { id = "map", label = "@builder.panel.category.map_outlines", glyph = "views" },
}
local PERSPECTIVE_BOUNDS_CATEGORIES = {
    { id = "objects", label = "@builder.panel.category.3d_object_bounds" },
    { id = "zones", label = "@builder.panel.category.3d_zone_bounds" },
}
local VIEW_LABELS = {
    perspective = "@builder.panel.view.camera",
    top = "@builder.panel.view.top_x_y",
    front = "@builder.panel.view.front_x_z",
    side = "@builder.panel.view.side_y_z",
}
local SHORTCUT_SECTIONS = {
    {
        title = "@builder.panel.shortcut.section.selecting",
        rows = {
            { "@builder.panel.shortcut.key.click", "@builder.panel.shortcut.select_an_object" },
            { "@builder.panel.shortcut.key.ctrl_click", "@builder.panel.shortcut.add_to_or_remove_from_the_selection" },
            { "@builder.panel.shortcut.key.drag_empty_space", "@builder.panel.shortcut.rectangle_selection" },
            { "PgUp / PgDn", "@builder.panel.shortcut.cycle_overlapping_objects" },
            { "Shift+Q", "@builder.panel.shortcut.clear_the_selection" },
            { "Escape", "@builder.panel.shortcut.cancel_a_preview_otherwise_clear" },
            { "H / Alt+H", "@builder.panel.shortcut.hide_selection_show_all_hidden" },
            { "Ctrl+W", "@builder.panel.shortcut.ignore_groups" },
            { "Ctrl+Shift+F", "@builder.panel.shortcut.find_objects" },
            { "@builder.panel.shortcut.key.right_click", "@builder.panel.shortcut.object_menu" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.tools",
        rows = {
            { "Shift+S", "@builder.panel.shortcut.selection_tool" },
            { "Shift+B", "@builder.panel.shortcut.zone_tool_drag_a_box_or_click_a_room" },
            { "Shift+E", "@builder.panel.shortcut.entity_catalogue" },
            { "Shift+G", "@builder.panel.shortcut.magnify_tool" },
            { "Shift+C", "@builder.panel.shortcut.camera_tool" },
            { "Ctrl+M", "@builder.panel.shortcut.exact_transform" },
            { "Alt+Enter", "@builder.panel.shortcut.object_properties" },
            { "Ctrl+B", "@builder.panel.shortcut.snap_selection_bounds" },
            { "Ctrl+R", "@builder.panel.shortcut.save_prefab" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.editing",
        rows = {
            { "Ctrl+C / Ctrl+V", "@builder.panel.shortcut.copy_preview_paste" },
            { "Ctrl+G / Ctrl+U", "@builder.panel.shortcut.group_ungroup" },
            { "Ctrl+Z / Ctrl+Y", "@builder.panel.shortcut.undo_redo" },
            { "Delete", "@builder.panel.shortcut.remove_the_selection" },
            { "Enter", "@builder.panel.shortcut.apply_a_preview" },
            { "@builder.panel.shortcut.key.shift_drag", "@builder.panel.shortcut.copy_while_moving_or_rotating" },
            { "@builder.panel.shortcut.key.arrows", "@builder.panel.shortcut.nudge_one_grid_step" },
            { "@builder.panel.shortcut.key.shift_arrows", "@builder.panel.shortcut.duplicate_one_grid_step" },
            { "End", "@builder.panel.shortcut.drop_to_surface" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.grid",
        rows = {
            { "[ / ]", "@builder.panel.shortcut.smaller_larger_grid" },
            { "Shift+W", "@builder.panel.shortcut.toggle_snapping" },
            { "Shift+R", "@builder.panel.shortcut.toggle_the_grid" },
            { "Alt", "@builder.panel.shortcut.bypass_snapping_while_dragging" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.2d_views",
        rows = {
            { "@builder.panel.shortcut.key.space_drag_mmb", "@builder.panel.shortcut.pan" },
            { "@builder.panel.shortcut.key.wheel_keypad", "@builder.panel.shortcut.zoom_at_the_cursor" },
            { "@builder.panel.shortcut.key.ctrl_wheel", "@builder.panel.shortcut.zoom_all_2d_views_together" },
            { "@builder.panel.shortcut.key.1_to_9", "@builder.panel.shortcut.zoom_presets" },
            { "Tab", "@builder.panel.shortcut.cycle_top_side_and_front" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.3d_view",
        rows = {
            { "Z", "@builder.panel.shortcut.toggle_fly_navigation" },
            { "RMB / MMB", "@builder.panel.shortcut.hold_to_look_around" },
            { "W A S D", "@builder.panel.shortcut.move" },
            { "Q / E", "@builder.panel.shortcut.move_down_up" },
            { "Shift", "@builder.panel.shortcut.move_faster" },
            { "@builder.panel.shortcut.key.space_right_drag", "@builder.panel.shortcut.sideways_and_vertical_pan" },
            { "@builder.panel.shortcut.key.left_right_drag", "@builder.panel.shortcut.sideways_and_forward" },
            { "@builder.panel.shortcut.key.ctrl_wheel", "@builder.panel.shortcut.change_the_field_of_view" },
        },
    },
    {
        title = "@builder.panel.shortcut.section.views",
        rows = {
            { "F2 / F3 / F4 / F5", "@builder.panel.shortcut.top_side_front_camera" },
            { "Shift+Z", "@builder.panel.shortcut.maximize_the_active_view" },
            { "Ctrl+A", "@builder.panel.shortcut.center_all_views" },
            { "Ctrl+E", "@builder.panel.shortcut.center_2d_views" },
            { "Ctrl+Shift+E", "@builder.panel.shortcut.center_the_camera" },
            { "F1", "@builder.panel.shortcut.this_list" },
        },
    },
}

local function CreateAction(parent, label, callback, glyph)
    return ui.Action(parent, label, callback, glyph)
end

local function IsTextInput(panel)
    if ( !IsValid(panel) ) then
        return false
    end

    local class = panel:GetClassName()

    return class == "DTextEntry" or class == "TextEntry" or panel.editorField != nil
end

--- Returns whether keyboard shortcuts should yield to a text control.
---@return boolean
function EDITOR:IsTyping()
    return IsTextInput(vgui.GetKeyboardFocus())
end

--- Displays operation feedback without replacing focused inspector fields.
---@param message string
---@param bSuccess? boolean
function EDITOR:SetStatus(message, bSuccess)
    self.statusMessage = tostring(marauth.language:Translate(message) or "")
    self.bStatusSuccess = bSuccess

    if ( IsValid(self.frame) ) then
        self.frame.statusbar:SetMessage(self.statusMessage, bSuccess)
    end
end

--- Opens an authored-name prompt without leaving the editor.
---@param title string
---@param callback function Receives the trimmed name.
---@param value? string Name to start from, selected so typing replaces it.
function EDITOR:PromptName(title, callback, value)
    local window = ui.Modal(title, ScreenScale(160), ScreenScale(75))
    local name = ui.Field(window, marauth.language:Get("builder.panel.name.label"), marauth.language:Get("builder.panel.name.label"))
    name:SetText(value or "")

    local submit = CreateAction(window, marauth.language:Get("builder.panel.action.apply"), function()
        local value = string.Trim(name:GetValue())

        if ( value == "" ) then
            name:RequestFocus()
            return
        end

        window:Close()
        callback(value)
    end, "apply")

    submit:Dock(BOTTOM)

    name.OnEnter = function()
        submit:DoClick()
    end

    name:RequestFocus()
    name:SelectAllText(true)
end

--- Prompts for a group's new name and asks the server to apply it.
---@param groupID string
function EDITOR:RenameGroup(groupID)
    self:PromptName(marauth.language:Get("builder.panel.group.rename"), function(name)
        BUILDER:SendAction("group_rename", { id = groupID, name = name })
    end, BUILDER:GetLibraryName("groups", groupID))
end

--- Prompts for a new name for a zone made of several linked boxes. The update reaches every box, because a zone name is shared across them.
---@param id string Any one box of the linked zone.
---@param name string
function EDITOR:RenameLinkedZone(id, name)
    self:PromptName(marauth.language:Get("builder.panel.zone.rename"), function(value)
        local record = self:GetRecord("zones", id)

        if ( !record ) then
            self:SetStatus(marauth.language:Get("builder.panel.zone.missing"), false)
            return
        end

        self:SendOperation("update", { name = value }, { { collection = "zones", id = id, token = record.token } })
    end, name)
end

local ROW = {}

function ROW:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetTall(ROW_HEIGHT)
    self:SetCursor("hand")
    self.hoverFraction = 0
    self.chevronAngle = -90
    self.titleLabel = self:Add("DLabel")
    self.titleLabel:SetFont("marauth.builder.editor.body")
    self.titleLabel:SetDark(true)
    self.titleLabel:SetMouseInputEnabled(false)
    self.detailLabel = self:Add("DLabel")
    self.detailLabel:SetFont("marauth.builder.editor.key")
    self.detailLabel:SetTextColor(ui.colors.muted)
    self.detailLabel:SetContentAlignment(6)
    self.detailLabel:SetMouseInputEnabled(false)
end

function ROW:SetEditorRecord(data, mode, heading)
    self.data = data
    self.mode = mode
    self.heading = heading
    self:UpdateLabels()
end

function ROW:DoClick()
    if ( !self.data ) then
        return
    end

    local workspace = EDITOR.frame

    if ( !IsValid(workspace) ) then
        return
    end

    if ( self:IsOverEye() ) then
        self:ToggleHidden()
    elseif ( self.mode == "heading" ) then
        workspace.collapsed[self.heading] = !workspace.collapsed[self.heading]
        workspace:RefreshBrowser()
    elseif ( self.mode == "catalogue" ) then
        EDITOR:BeginContentPlacement(self.data)
    elseif ( self.mode == "objects" ) then
        if ( self.bRecordHidden ) then
            EDITOR:SetRecordsHidden({ self.data }, false)
        end

        local bAdd = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
        EDITOR:SelectHit(self.data.collection, self.data.id, bAdd)
    elseif ( self.mode == "history" ) then
        local historyID = self.data.id
        ui.Confirm(marauth.language:Get("builder.panel.history.restore"), marauth.language:Get("builder.panel.history.restore_body"), marauth.language:Get("builder.panel.action.restore"), nil, function()
            BUILDER:SendAction("history_restore", { id = historyID })
        end)
    elseif ( self.mode == "layers" ) then
        BUILDER:SendAction("layer_select", { id = self.data.id })
    end
end

--- Returns whether this row offers an eye: objects and their headings do, catalogue entries do not.
---@return boolean
function ROW:HasEye()
    local workspace = EDITOR.frame

    return self.mode == "objects" or self.mode == "heading" and IsValid(workspace) and workspace.browserMode == "objects"
end

--- Returns the records this row's eye controls: one object, or every object under a heading.
---@return table
function ROW:GetEyeRecords()
    if ( self.mode == "objects" ) then
        return { self.data }
    end

    return self:HasEye() and EDITOR.frame.headingRecords[self.heading] or {}
end

--- Returns whether the cursor is on the eye at the row's right edge.
---@return boolean
function ROW:IsOverEye()
    return self:HasEye() and self:CursorPos() >= self:GetWide() - ScreenScale(8)
end

--- Hides this row's records, or shows them again if they are already hidden.
function ROW:ToggleHidden()
    EDITOR:SetRecordsHidden(self:GetEyeRecords(), !self.bRecordHidden)
    ui.Cue(MARAUTH_SOUNDS_BUTTON_HOVER)
end

--- Offers what a heading can do: rename what it names, select everything under it, and hide or show it.
---@param menu Panel
function ROW:FillHeadingMenu(menu)
    local workspace = EDITOR.frame
    local groupID = workspace.headingGroups[self.heading]
    local linked = workspace.headingZones[self.heading]
    local records = self:GetEyeRecords()

    if ( groupID ) then
        menu:AddOption(marauth.language:Get("builder.panel.group.rename"), function()
            EDITOR:RenameGroup(groupID)
        end):SetDetails("group")
    elseif ( linked ) then
        menu:AddOption(marauth.language:Get("builder.panel.zone.rename"), function()
            EDITOR:RenameLinkedZone(linked.id, linked.name)
        end):SetDetails("zone")
    end

    menu:AddOption(marauth.language:Get("builder.panel.menu.select_all"), function()
        local targets = {}

        for _, record in ipairs(records) do
            targets[#targets + 1] = { collection = record.collection, id = record.id }
        end

        EDITOR:ApplySelectionMembers(targets, true, true)
    end):SetDetails("select")

    menu:AddOption(self.bRecordHidden and marauth.language:Get("builder.panel.action.show") or marauth.language:Get("builder.panel.action.hide"), function()
        self:ToggleHidden()
    end):SetDetails(self.bRecordHidden and "eye" or "eyeoff")
end

function ROW:DoRightClick()
    if ( !self.data or self.mode == "heading" and !self:HasEye() ) then
        return
    end

    local menu = ui.Menu()

    if ( self.mode == "heading" ) then
        self:FillHeadingMenu(menu)
    elseif ( self.mode == "objects" ) then
        menu:AddOption(marauth.language:Get("builder.panel.menu.frame_selection"), function()
            if ( EDITOR:SelectHit(self.data.collection, self.data.id, false) ) then
                EDITOR:FrameSelection()
            end
        end):SetDetails("frame")

        if ( self.data.group and self.data.group != "" ) then
            menu:AddOption(marauth.language:Get("builder.panel.menu.select_group"), function()
                local targets = {}

                for _, record in ipairs(EDITOR:GetVisibleRecords()) do
                    if ( record.group == self.data.group ) then
                        targets[#targets + 1] = {
                            collection = record.collection,
                            id = record.id,
                        }
                    end
                end

                EDITOR:ApplySelectionMembers(targets, true, true)
            end):SetDetails("group")
        end

        menu:AddOption(marauth.language:Get("builder.panel.menu.select_linked_zones"), function()
            local targets = {}
            local effectID = self.data.logicalID or self.data.effectId or self.data.logicalId

            for _, record in ipairs(EDITOR:GetVisibleRecords()) do
                if ( record.collection == "zones" and (record.id == self.data.id or effectID and (record.logicalID or record.effectId or record.logicalId) == effectID) ) then
                    targets[#targets + 1] = {
                        collection = record.collection,
                        id = record.id,
                    }
                end
            end

            EDITOR:ApplySelectionMembers(targets, true, true)
        end):SetDetails("zone")

        menu:AddOption(self.bRecordHidden and marauth.language:Get("builder.panel.action.show") or marauth.language:Get("builder.panel.action.hide"), function()
            self:ToggleHidden()
        end):SetDetails(self.bRecordHidden and "eye" or "eyeoff")
    elseif ( self.mode == "catalogue" ) then
        menu:AddOption(marauth.language:Get("builder.panel.menu.place"), function()
            EDITOR:BeginContentPlacement(self.data)
        end):SetDetails("entity")

        menu:AddOption(marauth.language:Get("builder.panel.menu.preview_entry"), function()
            EDITOR:OpenCataloguePreview(self.data)
        end):SetDetails("eye")
    elseif ( self.mode == "layers" ) then
        menu:AddOption(marauth.language:Get("builder.panel.menu.use_for_placements"), function()
            BUILDER:SendAction("layer_select", { id = self.data.id })
        end):SetDetails("layers")

        menu:AddOption(marauth.language:Get("builder.panel.menu.assign_selection"), function()
            EDITOR:SendOperation("layer", { id = self.data.id })
        end):SetDetails("apply")

        if ( self.data.id != "base" ) then
            menu:AddOption(self.data.enabled == false and marauth.language:Get("builder.panel.menu.enable_event") or marauth.language:Get("builder.panel.menu.disable_event"), function()
                BUILDER:SendAction("layer_toggle", { id = self.data.id, enabled = self.data.enabled == false })
            end):SetDetails(self.data.enabled == false and "eye" or "eyeoff")
        end
    end

    menu:Open()
end

--- Chooses the glyph and tint a row shows for its data.
---@param data table
function ROW:ResolveAppearance(data)
    if ( self.mode == "objects" ) then
        self.glyph, self.glyphColor = ui.GetRecordGlyph(data)
    elseif ( self.mode == "catalogue" ) then
        self.glyph, self.glyphColor = ui.GetRecordGlyph({ kind = data.type, editorType = data.type })
    elseif ( self.mode == "history" ) then
        self.glyph, self.glyphColor = "history", ui.colors.muted
    elseif ( self.mode == "layers" ) then
        self.glyph, self.glyphColor = "layers", data.enabled == false and ui.colors.disabled or ui.colors.accent
    end

    if ( data.error ) then
        self.glyph, self.glyphColor = "warning", ui.colors.failure
    end
end

function ROW:UpdateLabels()
    local data = self.data or {}
    local title = data.name or data.label or data.class or data.id or ""
    local detail = ""
    local hint

    if ( self.mode == "heading" ) then
        local records = self:GetEyeRecords()
        local bAllHidden = #records > 0

        for _, record in ipairs(records) do
            bAllHidden = bAllHidden and EDITOR:IsRecordHidden(record)
        end

        self.bRecordHidden = bAllHidden
        self.titleLabel:SetText(marauth.language:Translate(tostring(title)))
        self.titleLabel:SetFont("marauth.builder.editor.caption")
        self.detailLabel:SetVisible(false)
        self:InvalidateLayout()
        return
    end

    if ( self.mode == "objects" ) then
        self.bRecordHidden = EDITOR:IsRecordHidden(data)
        detail = tostring(data.type or data.kind or data.class or marauth.language:Get("builder.panel.row.entity"))
        hint = marauth.language:Get("builder.panel.row.hint", detail, BUILDER:GetLibraryName("layers", data.layer))

        local boxIndex = data.collection == "zones" and string.match(tostring(data.id), "%.box%.(%d+)$")

        if ( boxIndex ) then
            title = marauth.language:Get("builder.panel.row.box", tostring(title), boxIndex)
        end

        if ( data.protected ) then
            detail = marauth.language:Get("builder.panel.row.protected")
            hint = marauth.language:Get("builder.panel.row.protected_hint", hint)
        end

        if ( data.error ) then
            detail = marauth.language:Get("builder.panel.row.unavailable")
            hint = marauth.language:Get("builder.panel.row.unavailable_hint", tostring(data.error))
        end
    elseif ( self.mode == "catalogue" ) then
        detail = tostring(data.type or "")
        hint = marauth.language:Get("builder.panel.row.hint", tostring(data.category or detail), tostring(data.class or data.model or marauth.language:Get("builder.panel.row.choose_place")))
    elseif ( self.mode == "history" ) then
        title = data.label or data.action or title
        detail = ui.RelativeTime(tonumber(data.time) or os.time())
        hint = marauth.language:Get("builder.panel.row.hint", tostring(data.actorName or data.actor or marauth.language:Get("builder.panel.row.shared")), detail)
    elseif ( self.mode == "layers" ) then
        detail = data.id == "base" and marauth.language:Get("builder.panel.row.always_active") or (data.enabled == false and marauth.language:Get("builder.panel.row.event_disabled") or marauth.language:Get("builder.panel.row.event_active"))
    end

    self.editorHint = hint or detail
    self:ResolveAppearance(data)
    self.titleLabel:SetText(marauth.language:Translate(tostring(title)))
    self.titleLabel:SetFont("marauth.builder.editor.body")
    self.titleLabel:SetTextColor(self.bRecordHidden and ui.colors.disabled or ui.colors.text)
    self.detailLabel:SetText(detail)
    self.detailLabel:SetVisible(true)
    surface.SetFont("marauth.builder.editor.key")
    self.detailWide = surface.GetTextSize(detail)
    self:InvalidateLayout()
end

function ROW:PerformLayout(w, h)
    local pad = ScreenScale(2)
    local glyphRoom = ScreenScale(self.mode == "heading" and 7 or 10)
    local eyeRoom = self:HasEye() and ScreenScale(8) or 0
    local detailWide = self.mode == "heading" and 0 or math.min(self.detailWide or 0, math.floor(w * 0.42))
    self.titleLabel:SetPos(glyphRoom, 0)
    self.titleLabel:SetSize(math.max(1, w - glyphRoom - detailWide - eyeRoom - pad * 2), h)
    self.detailLabel:SetPos(w - detailWide - eyeRoom - pad, 0)
    self.detailLabel:SetSize(detailWide, h)
end

function ROW:Think()
    local data = self.data or {}
    local bSelected = false

    if ( self.mode == "objects" ) then
        bSelected = EDITOR.selection and EDITOR.selection[EDITOR:Key(data.collection, data.id)] != nil or false
    elseif ( self.mode == "layers" ) then
        bSelected = BUILDER:GetState(LocalPlayer()).layer == data.id
    end

    if ( self:GetSelected() != bSelected ) then
        self:SetSelected(bSelected)
    end
end

function ROW:Paint(w, h)
    self.hoverFraction = ui.Damp(self.hoverFraction, self.Hovered and 1 or 0, 20)

    if ( self.m_bSelected ) then
        ui.Rect(0, 0, w, h, self.Hovered and ui.colors.selectedHover or ui.colors.selected)
    elseif ( self.hoverFraction > 0.02 ) then
        surface.SetAlphaMultiplier(self.hoverFraction)
        ui.Rect(0, 0, w, h, ui.colors.faceHover)
        surface.SetAlphaMultiplier(1)
    end

    if ( self.mode == "heading" ) then
        local workspace = EDITOR.frame
        local bCollapsed = IsValid(workspace) and workspace.collapsed[self.heading]
        self.chevronAngle = ui.Damp(self.chevronAngle, bCollapsed and 0 or -90, 22)
        ui.Rect(0, h - 1, w, 1, ui.colors.line)
        ui.DrawGlyph("chevron", ScreenScale(3.5), h / 2, math.floor(h * 0.56), ui.colors.muted, self.chevronAngle)
    elseif ( self.glyph ) then
        ui.DrawGlyph(self.glyph, ScreenScale(5.5), h / 2, math.floor(h * 0.66), self.bRecordHidden and ui.colors.disabled or (self.m_bSelected and MARAUTH_COLOR_WHITE or self.glyphColor))
    end

    if ( self:HasEye() and (self.Hovered or self.bRecordHidden) ) then
        local bOverEye = self:IsOverEye()
        ui.DrawGlyph(self.bRecordHidden and "eyeoff" or "eye", w - ScreenScale(4), h / 2, math.floor(h * 0.62), bOverEye and MARAUTH_COLOR_WHITE or ui.colors.muted)
    end

    return true
end

function ROW:PaintOver()
end

vgui.Register("marauth.builder.editor.row", ROW, "marauth.builder.editor.action")

local VISROW = {}

function VISROW:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetCursor("hand")
    self:Dock(TOP)
    self:SetTall(ROW_HEIGHT)
    self.hoverFraction = 0
end

--- Binds the row to one personal visibility preference.
---@param entry table `label`, `glyph`, `color`, `Get()` and `Set(bVisible)`.
function VISROW:SetEntry(entry)
    self.entry = entry
end

function VISROW:DoClick()
    self.entry.Set(!self.entry.Get())
    ui.Cue(MARAUTH_SOUNDS_BUTTON_HOVER)
end

function VISROW:Paint(w, h)
    local entry = self.entry
    local bVisible = entry.Get()
    self.hoverFraction = ui.Damp(self.hoverFraction, self.Hovered and 1 or 0, 20)

    if ( self.hoverFraction > 0.02 ) then
        surface.SetAlphaMultiplier(self.hoverFraction)
        ui.Rect(0, 0, w, h, ui.colors.faceHover)
        surface.SetAlphaMultiplier(1)
    end

    local size = math.floor(h * 0.62)
    ui.DrawGlyph(bVisible and "eye" or "eyeoff", ScreenScale(5), h / 2, size, bVisible and ui.colors.accent or ui.colors.disabled)

    if ( entry.glyph ) then
        ui.DrawGlyph(entry.glyph, ScreenScale(13), h / 2, size, bVisible and entry.color or ui.colors.disabled)
    end

    draw.SimpleText(marauth.language:Translate(entry.label), "marauth.builder.editor.body", ScreenScale(entry.glyph and 18 or 10), h / 2, bVisible and ui.colors.text or ui.colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( entry.count ) then
        draw.SimpleText(tostring(entry.count), "marauth.builder.editor.key", w - ScreenScale(2), h / 2, ui.colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    return true
end

vgui.Register("marauth.builder.editor.visrow", VISROW, "DButton")

local VIEWLABEL = {}

function VIEWLABEL:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetCursor("hand")
    self.hoverFraction = 0
end

function VIEWLABEL:DoClick()
    EDITOR.frame:OpenViewMenu(self.view, self)
end

function VIEWLABEL:Paint(w, h)
    self.hoverFraction = ui.Damp(self.hoverFraction, self.Hovered and 1 or 0, 20)
    local bActive = EDITOR.activeViewport == self.view
    local text = marauth.language:Translate(VIEW_LABELS[self.view.kind] or self.view.kind)
    marauth.render().Rect(0, 0, w, h):Color(0, 0, 0, 150 + 70 * self.hoverFraction):Draw()
    draw.SimpleText(text, "marauth.builder.editor.key", ScreenScale(2), h / 2, bActive and ui.colors.text or ui.colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    ui.DrawGlyph("caret", w - h * 0.5, h / 2, math.floor(h * 0.6), ui.colors.muted)

    return true
end

vgui.Register("marauth.builder.editor.viewlabel", VIEWLABEL, "DButton")

local SHORTCUTS = {}

function SHORTCUTS:Init()
    self.bLaidOut = false
end

--- Measures the two-column list so the scroll panel knows its height.
---@param w number
function SHORTCUTS:Measure(w)
    local tall = ScreenScale(9)
    local rowTall = ScreenScale(8)
    local heads = ScreenScale(11)
    local left, right = 0, 0

    for index, section in ipairs(SHORTCUT_SECTIONS) do
        local height = heads + #section.rows * rowTall

        if ( index % 2 == 1 ) then
            left = left + height
        else
            right = right + height
        end
    end

    self:SetTall(math.max(left, right) + tall)
    self.columnWide = math.floor(w / 2)
end

function SHORTCUTS:PerformLayout(w)
    self:Measure(w)
end

--- Draws one titled group of keycaps and descriptions.
---@param section table
---@param x number
---@param y number
---@param wide number
---@return number nextY
function SHORTCUTS:PaintSection(section, x, y, wide)
    local rowTall = ScreenScale(8)
    draw.SimpleText(marauth.language:Translate(section.title), "marauth.builder.editor.heading", x, y, ui.colors.text)
    ui.Etch(x, y + ScreenScale(8), wide - ScreenScale(4), true)
    y = y + ScreenScale(11)

    for _, row in ipairs(section.rows) do
        local _, keyTall = ui.DrawKey(marauth.language:Translate(row[1]), x, y)
        draw.SimpleText(marauth.language:Translate(row[2]), "marauth.builder.editor.caption", x + math.floor(wide * 0.42), y + keyTall / 2, ui.colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        y = y + rowTall
    end

    return y
end

function SHORTCUTS:Paint(w)
    local wide = self.columnWide or math.floor(w / 2)
    local leftY, rightY = 0, 0

    for index, section in ipairs(SHORTCUT_SECTIONS) do
        if ( index % 2 == 1 ) then
            leftY = self:PaintSection(section, 0, leftY, wide)
        else
            rightY = self:PaintSection(section, wide, rightY, wide)
        end
    end
end

vgui.Register("marauth.builder.editor.shortcuts", SHORTCUTS, "EditablePanel")

local GRID = {}

function GRID:Init()
    self.splitX = 0.5
    self.splitY = 0.5
    self.displayX = 0.5
    self.displayY = 0.5
    self.views = {}
    self.maximizeButtons = {}
    self.viewLabels = {}

    for i, kind in ipairs(VIEW_KINDS) do
        local view = self:Add("marauth.builder.editor.viewport")
        view:SetEditorView(kind)
        view:BeginReveal(0.08 + (i - 1) * 0.07)
        self.views[i] = view
        local maximize = self:Add("marauth.builder.editor.tool")
        maximize.glyph = "maximize"
        maximize.tooltip = marauth.language:Get("builder.panel.view.maximize")

        maximize.callback = function()
            self:ToggleMaximize(i)
        end

        maximize:SetZPos(10)
        self.maximizeButtons[i] = maximize
        local label = self:Add("marauth.builder.editor.viewlabel")
        label.view = view
        label:SetZPos(10)
        self.viewLabels[i] = label
    end

    self.vertical = self:Add("marauth.builder.editor.splitter")
    self.vertical:SetSplitKind("vertical", self)
    self.horizontal = self:Add("marauth.builder.editor.splitter")
    self.horizontal:SetSplitKind("horizontal", self)
end

function GRID:OnSplit(kind, x, y)
    if ( kind == "horizontal" ) then
        self.splitY = math.Clamp(y / math.max(1, self:GetTall()), 0.2, 0.8)
        self.displayY = self.splitY
    else
        self.splitX = math.Clamp(x / math.max(1, self:GetWide()), 0.2, 0.8)
        self.displayX = self.splitX
    end

    self:InvalidateLayout()
end

function GRID:ToggleMaximize(index)
    if ( self.maximized == index ) then
        self.maximized = nil
    else
        self.maximized = index
        EDITOR.activeViewport = self.views[index]
    end

    for i, button in ipairs(self.maximizeButtons) do
        local bMaximized = self.maximized == i
        button.glyph = bMaximized and "restore" or "maximize"
        button.tooltip = bMaximized and marauth.language:Get("builder.panel.view.restore") or marauth.language:Get("builder.panel.view.maximize")
    end

    self:InvalidateLayout()
end

--- Slides the dividers toward their resting place, which is how a view grows to fill the grid.
function GRID:Think()
    local targetX, targetY = self.splitX, self.splitY

    if ( self.maximized ) then
        local split = VIEW_MAXIMIZE_SPLITS[self.maximized]
        targetX, targetY = split[1], split[2]
    end

    local x, y = ui.Damp(self.displayX, targetX, 15), ui.Damp(self.displayY, targetY, 15)

    if ( math.abs(x - targetX) < 0.0015 ) then
        x = targetX
    end

    if ( math.abs(y - targetY) < 0.0015 ) then
        y = targetY
    end

    if ( x != self.displayX or y != self.displayY ) then
        self.displayX, self.displayY = x, y
        self:InvalidateLayout()
    end
end

function GRID:PerformLayout(w, h)
    local gap = math.max(3, ScreenScale(1))
    local splitX = math.floor(w * self.displayX)
    local splitY = math.floor(h * self.displayY)
    local gapX = (self.displayX <= 0 or self.displayX >= 1) and 0 or gap
    local gapY = (self.displayY <= 0 or self.displayY >= 1) and 0 or gap
    local cells = {
        { x = 0, y = 0, w = splitX - gapX / 2, h = splitY - gapY / 2 },
        { x = splitX + gapX / 2, y = 0, w = w - splitX - gapX / 2, h = splitY - gapY / 2 },
        { x = 0, y = splitY + gapY / 2, w = splitX - gapX / 2, h = h - splitY - gapY / 2 },
        { x = splitX + gapX / 2, y = splitY + gapY / 2, w = w - splitX - gapX / 2, h = h - splitY - gapY / 2 },
    }
    local labelTall = ScreenScale(6.5)
    local buttonSize = ScreenScale(7)
    local inset = ScreenScale(1)

    surface.SetFont("marauth.builder.editor.key")

    for i, view in ipairs(self.views) do
        local cell = cells[i]
        local bVisible = cell.w > buttonSize * 2 and cell.h > labelTall * 2
        view:SetVisible(bVisible)
        view:SetPos(cell.x, cell.y)
        view:SetSize(math.max(1, cell.w), math.max(1, cell.h))
        local button = self.maximizeButtons[i]
        button:SetVisible(bVisible)
        button:SetSize(buttonSize, buttonSize)
        button:SetPos(cell.x + cell.w - buttonSize - inset, cell.y + inset)
        local label = self.viewLabels[i]
        local textWide = surface.GetTextSize(marauth.language:Translate(VIEW_LABELS[view.kind] or view.kind))
        label:SetVisible(bVisible)
        label:SetSize(textWide + ScreenScale(9), labelTall)
        label:SetPos(cell.x + inset, cell.y + inset)
    end

    local bResting = !self.maximized and self.displayX == self.splitX and self.displayY == self.splitY
    self.vertical:SetVisible(bResting)
    self.horizontal:SetVisible(bResting)
    self.vertical:SetPos(splitX - gap / 2, 0)
    self.vertical:SetSize(gap, h)
    self.horizontal:SetPos(0, splitY - gap / 2)
    self.horizontal:SetSize(w, gap)
end

function GRID:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.dock)
end

vgui.Register("marauth.builder.editor.grid", GRID, "EditablePanel")

local TRANSFORM = {}

function TRANSFORM:Init()
    self.fields = {}
    local supported = EDITOR:GetSupportedTools()
    local definitions = {
        { id = "translation", label = marauth.language:Get("builder.panel.transform.move_by"), type = "vector", minimum = -131072, maximum = 131072 },
        { id = "rotation", label = marauth.language:Get("builder.panel.transform.rotate_by"), type = "angle", minimum = -360, maximum = 360, readOnly = !supported.rotate },
    }

    for _, definition in ipairs(definitions) do
        local field = self:Add("marauth.builder.editor.field")
        field:SetDefinition(definition, self)
        field:SetValue(definition.type == "angle" and Angle(0, 0, 0) or Vector(0, 0, 0))
        self.fields[definition.id] = field
    end

    ui.Body(self, marauth.language:Get("builder.panel.transform.relative"))
    self.footer = self:Add("EditablePanel")
    self.footer:Dock(BOTTOM)
    self.footer:SetTall(ScreenScale(12))

    self.apply = CreateAction(self.footer, marauth.language:Get("builder.panel.action.apply"), function()
        self:ApplyChanges()
    end)

    self.apply:Dock(RIGHT)

    self.cancel = CreateAction(self.footer, marauth.language:Get("builder.panel.action.cancel"), function()
        self:CancelChanges()
    end)

    self.cancel:Dock(LEFT)
end

function TRANSFORM:UpdateApplyState()
    if ( IsValid(self.apply) ) then
        self.apply:SetLocked(EDITOR.pendingOperation != nil or EDITOR.draft != self.draft)
    end
end

function TRANSFORM:ResizeFieldHost()
    self:InvalidateLayout()
end

function TRANSFORM:ApplyChanges()
    if ( !self.draft or EDITOR.draft != self.draft or EDITOR.pendingOperation ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.transform.changed"), false)
        return
    end

    local translation, reason = self.fields.translation:ReadValue()

    if ( reason ) then
        EDITOR:SetStatus(reason, false)
        return
    end

    local rotation, rotationReason = self.fields.rotation:ReadValue()

    if ( rotationReason ) then
        EDITOR:SetStatus(rotationReason, false)
        return
    end

    local pivot = self.draft.pivot
    local pivotAng = self.draft.pivotAng
    EDITOR:PreviewTransform(Vector(pivot.x + translation.x, pivot.y + translation.y, pivot.z + translation.z), Angle(pivotAng.p + rotation.p, pivotAng.y + rotation.y, pivotAng.r + rotation.r))

    if ( !EDITOR.draft.bChanged ) then
        self:CancelChanges()
        return
    end

    if ( EDITOR:CommitDraft() and IsValid(self.window) ) then
        self.window:Close()
    end
end

function TRANSFORM:CancelChanges()
    if ( EDITOR.draft == self.draft ) then
        EDITOR:CancelDraft()
    end

    if ( IsValid(self.window) ) then
        self.window:Close()
    end
end

function TRANSFORM:OnRemove()
    if ( EDITOR.draft == self.draft ) then
        EDITOR:CancelDraft()
    end
end

vgui.Register("marauth.builder.editor.transform", TRANSFORM, "EditablePanel")

local PANEL = {}

function PANEL:Init()
    self:SetSkin(ui.skinName)
    self:SetTitle("")
    self:ShowCloseButton(false)
    self:SetDraggable(false)
    self:SetSizable(false)
    self:SetDeleteOnClose(true)
    self:SetPaintShadow(false)
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self.openedAt = RealTime()
    self.introFraction = ui.HasMotion() and 0 or 1
    self.rows = {}
    self.libraryRows = {}
    self.visibilityRows = {}
    self.collapsed = {}
    self.browserMode = "objects"
    self.catalogueCategory = "all"
    self.rightTab = "properties"
    self.paneSplit = 0.42

    self.lblTitle:SetVisible(false)
    self.btnMinim:SetVisible(false)
    self.btnMaxim:SetVisible(false)

    self.titlebar = self:Add("marauth.builder.editor.titlebar")
    self.menubar = self:Add("marauth.builder.editor.menubar")
    ui.BuildMenuBar(self.menubar)
    self.toolbar = self:Add("marauth.builder.editor.toolbar")
    self.toolstrip = self:Add("marauth.builder.editor.toolstrip")
    self.left = self:Add("DPanel")
    self.right = self:Add("DPanel")
    self.dockSplitter = self:Add("marauth.builder.editor.splitter")
    self.dockSplitter:SetSplitKind("vertical", self)
    self.paneSplitter = self:Add("marauth.builder.editor.splitter")
    self.paneSplitter:SetSplitKind("horizontal", self)
    self.statusbar = self:Add("marauth.builder.editor.statusbar")
    self:BuildBrowser()
    self:BuildInspector()
    self.grid = self:Add("marauth.builder.editor.grid")
    self.viewports = self.grid.views
    EDITOR.viewports = self.viewports
    self:MakePopup()
end

function PANEL:BuildBrowser()
    self.browserTabs = self.left:Add("marauth.builder.editor.tabs")
    self.browserTabs:Dock(TOP)
    self.browserTabs:SetZPos(0)

    self.browserTabs:AddTab("objects", marauth.language:Get("builder.panel.browser.objects"), "objects", function()
        self:SwitchBrowser("objects")
    end)

    self.browserTabs:AddTab("catalogue", marauth.language:Get("builder.panel.browser.catalogue"), "catalogue", function()
        self:SwitchBrowser("catalogue")
    end)

    self.browserTabs:AddTab("visibility", marauth.language:Get("builder.panel.visibility"), "eye", function()
        self:SwitchBrowser("visibility")
    end)

    self.browserBody = self.left:Add("EditablePanel")
    self.browserBody:Dock(FILL)
    self.browserBody:SetZPos(1)
    self.browserBody:DockPadding(ScreenScale(2), ScreenScale(2), ScreenScale(2), ScreenScale(2))
    self.search = self.browserBody:Add("DTextEntry")
    self.search:Dock(TOP)
    self.search:SetZPos(1)
    self.search:SetTall(ScreenScale(10))
    self.search:DockMargin(0, 0, 0, ScreenScale(1))
    ui.StyleEntry(self.search, marauth.language:Get("builder.panel.search.placeholder"))
    self.search:SetUpdateOnType(true)

    self.search.OnValueChange = function()
        self:RefreshBrowser()
    end

    self.categoryButton = CreateAction(self.browserBody, marauth.language:Get("builder.panel.catalogue.all"), function()
        self:OpenCategoryMenu()
    end, "catalogue")

    self.categoryButton:Dock(TOP)
    self.categoryButton:SetZPos(2)
    self.categoryButton:SetTall(ScreenScale(9))
    self.categoryButton:SetVisible(false)
    self.catalogueStatus = self.browserBody:Add("DLabel")
    self.catalogueStatus:Dock(TOP)
    self.catalogueStatus:SetZPos(3)
    self.catalogueStatus:SetTall(ScreenScale(7))
    self.catalogueStatus:SetFont("marauth.builder.editor.key")
    self.catalogueStatus:SetTextColor(ui.colors.muted)

    self.catalogueRetry = CreateAction(self.browserBody, marauth.language:Get("builder.panel.catalogue.retry"), function()
        EDITOR:RequestCatalogue()
    end, "refresh")

    self.catalogueRetry:Dock(TOP)
    self.catalogueRetry:SetZPos(4)
    self.catalogueRetry:SetTall(0)
    self.catalogueRetry:SetVisible(false)
    self.browser = ui.StyleScroll(self.browserBody:Add("DScrollPanel"))
    self.browser:Dock(FILL)
    self.browser:SetZPos(5)
    self.rowHost = self.browser:Add("EditablePanel")
    self.rowHost:Dock(TOP)
    self.rowHost:SetTall(0)
    self.visibilityList = ui.StyleScroll(self.browserBody:Add("DScrollPanel"))
    self.visibilityList:Dock(FILL)
    self.visibilityList:SetZPos(6)
    self.visibilityList:SetVisible(false)
    self:BuildVisibilityList()
end

--- Lists every personal visibility preference as Hammer's VisGroups do, with an object count beside each type.
function PANEL:BuildVisibilityList()
    self.hiddenEntry = {
        label = marauth.language:Get("builder.panel.command.show_hidden.label"),
        glyph = "eyeoff",
        color = ui.colors.muted,
        Get = function()
            return next(EDITOR:GetHiddenRecords()) == nil
        end,
        Set = function()
            EDITOR:RunCommand("show_hidden")
        end,
    }

    self.visibilityList:Add("marauth.builder.editor.visrow"):SetEntry(self.hiddenEntry)

    for _, category in ipairs(VISIBILITY_CATEGORIES) do
        local row = self.visibilityList:Add("marauth.builder.editor.visrow")

        local entry = {
            label = category.label,
            glyph = category.glyph,
            color = ui.typeColors[category.type] or ui.colors.muted,
            Get = function()
                return EDITOR:IsTypeVisible(category.id)
            end,
            Set = function(bVisible)
                EDITOR:SetTypeVisible(category.id, bVisible)
            end,
        }

        row:SetEntry(entry)
        self.visibilityRows[category.id] = entry
    end

    for _, category in ipairs(PERSPECTIVE_BOUNDS_CATEGORIES) do
        self.visibilityList:Add("marauth.builder.editor.visrow"):SetEntry({
            label = category.label,
            Get = function()
                return EDITOR:IsPerspectiveBoundsVisible(category.id)
            end,
            Set = function(bVisible)
                EDITOR:SetPerspectiveBoundsVisible(category.id, bVisible)
            end,
        })
    end

    self.visibilityList:Add("marauth.builder.editor.visrow"):SetEntry({
        label = marauth.language:Get("builder.panel.visibility.camera_guide"),
        Get = function()
            return EDITOR:IsCameraGuideVisible()
        end,
        Set = function(bVisible)
            EDITOR:SetCameraGuideVisible(bVisible)
        end,
    })
end

--- Counts authored objects by visibility category for the Visibility page.
function PANEL:RefreshVisibilityCounts()
    for _, entry in pairs(self.visibilityRows) do
        entry.count = 0
    end

    for _, record in ipairs(EDITOR:GetRecords()) do
        local entry = self.visibilityRows[EDITOR:GetVisibilityCategory(record)]

        if ( entry ) then
            entry.count = entry.count + 1
        end
    end

    self.visibilityRows.map.count = nil
    self.hiddenEntry.count = EDITOR:GetHiddenCount()
end

function PANEL:BuildInspector()
    self.rightTabs = self.right:Add("marauth.builder.editor.tabs")
    self.rightTabs:Dock(TOP)
    self.rightTabs:SetZPos(0)

    self.rightTabs:AddTab("properties", marauth.language:Get("builder.panel.tab.properties"), "properties", function()
        self:SwitchRightTab("properties")
    end)

    self.rightTabs:AddTab("layers", marauth.language:Get("builder.panel.tab.layers"), "layers", function()
        self:SwitchRightTab("layers")
    end)

    self.rightTabs:AddTab("history", marauth.language:Get("builder.panel.tab.history"), "history", function()
        self:SwitchRightTab("history")
    end)

    self.rightTabs:AddTab("environment", marauth.language:Get("builder.panel.tab.map"), "info", function()
        self:SwitchRightTab("environment")
    end)

    self.rightBody = self.right:Add("EditablePanel")
    self.rightBody:Dock(FILL)
    self.rightBody:SetZPos(1)
    self.rightBody:DockPadding(ScreenScale(2), ScreenScale(2), ScreenScale(2), ScreenScale(2))
    self.inspector = self.rightBody:Add("marauth.builder.editor.inspector")
    self.inspector:Dock(FILL)
    self.inspector:SetZPos(2)
    self.environment = self.rightBody:Add("marauth.builder.editor.environment")
    self.environment:Dock(FILL)
    self.environment:SetZPos(2)
    self.environment:SetVisible(false)
    self.libraryToolbar = self.rightBody:Add("EditablePanel")
    self.libraryToolbar:Dock(TOP)
    self.libraryToolbar:SetZPos(1)
    self.libraryToolbar:SetTall(0)
    self.libraryToolbar:SetVisible(false)

    self.newLayer = CreateAction(self.libraryToolbar, marauth.language:Get("builder.panel.layer.new"), function()
        EDITOR:PromptName(marauth.language:Get("builder.panel.layer.new"), function(name)
            BUILDER:SendAction("layer_create", { name = name })
        end)
    end, "layers")

    self.newLayer:Dock(TOP)
    self.library = ui.StyleScroll(self.rightBody:Add("DScrollPanel"))
    self.library:Dock(FILL)
    self.library:SetZPos(3)
    self.library:SetVisible(false)
    self.libraryHost = self.library:Add("EditablePanel")
    self.libraryHost:Dock(TOP)
    self.libraryHost:SetTall(0)
end

function PANEL:SwitchBrowser(mode)
    self.browserMode = mode
    self.browserTabs:SetActive(mode)
    local bVisibility = mode == "visibility"
    local bCatalogue = mode == "catalogue"
    self.search:SetVisible(!bVisibility)
    self.browser:SetVisible(!bVisibility)
    self.catalogueStatus:SetVisible(!bVisibility)
    self.visibilityList:SetVisible(bVisibility)
    self.categoryButton:SetVisible(bCatalogue)
    self.categoryButton:SetTall(bCatalogue and ScreenScale(9) or 0)
    self.browserBody:InvalidateLayout()

    if ( bVisibility ) then
        self.catalogueRetry:SetVisible(false)
        self.catalogueRetry:SetTall(0)
        self:RefreshVisibilityCounts()
        return
    end

    self:RefreshBrowser()

    if ( bCatalogue and !EDITOR.catalogueLoaded and !EDITOR.catalogueRequest and !EDITOR.catalogueError ) then
        EDITOR:RequestCatalogue()
    end
end

function PANEL:OpenCategoryMenu()
    local menu = ui.Menu()

    for _, category in ipairs(CATALOGUE_CATEGORIES) do
        menu:AddOption(category == "all" and marauth.language:Get("builder.panel.catalogue.all") or category, function()
            self.catalogueCategory = category
            self.categoryButton:SetAction(category == "all" and marauth.language:Get("builder.panel.catalogue.all") or category)
            self.categoryButton:SetTall(ScreenScale(9))
            self:RefreshBrowser()
        end)
    end

    menu:AddSpacer()

    menu:AddOption(EDITOR.catalogueError and marauth.language:Get("builder.panel.catalogue.retry") or marauth.language:Get("builder.panel.catalogue.refresh"), function()
        EDITOR:RequestCatalogue()
    end):SetDetails("refresh")

    menu:Open()
end

function PANEL:Matches(data)
    local query = string.lower(string.Trim(self.search:GetValue()))

    if ( query == "" ) then
        return true
    end

    local text = string.lower(table.concat({
        tostring(data.name or ""), tostring(data.class or ""), tostring(data.type or data.kind or ""),
        tostring(marauth.language:Translate(data.creatorName) or ""), tostring(data.owner or ""), tostring(data.id or ""),
        tostring(data.model or ""), BUILDER:GetLibraryName("groups", data.group), BUILDER:GetLibraryName("layers", data.layer),
    }, " "))

    for word in string.gmatch(query, "%S+") do
        if ( !string.find(text, word, 1, true) ) then
            return false
        end
    end

    return true
end

function PANEL:RefreshBrowser()
    if ( self.browserMode == "visibility" ) then
        self:RefreshVisibilityCounts()
        return
    end

    local records = self.browserMode == "catalogue" and (EDITOR.catalogue or {}) or EDITOR:GetBrowsableRecords()
    local entries = {}
    local logicalGroups = {}
    self.treeHeadings = {}
    self.headingRecords = {}
    self.headingGroups = {}
    self.headingZones = {}

    for _, record in ipairs(records) do
        local logicalID = record.logicalID or record.effectId or record.logicalId

        if ( record.collection == "zones" and logicalID ) then
            local key = "Zones / " .. tostring(logicalID)
            local group = logicalGroups[key]

            if ( !group ) then
                local name = tostring(record.logicalName or record.name or marauth.language:Get("builder.panel.tree.linked_zone"))
                name = string.gsub(name, "%.box%.%d+$", "")
                group = { name = name, count = 0, id = record.id }
                logicalGroups[key] = group
            end

            group.count = group.count + 1
        elseif ( record.group and record.group != "" ) then
            local key = "group:" .. record.group
            self.treeHeadings[key] = BUILDER:GetLibraryName("groups", record.group)
            self.headingGroups[key] = record.group
        end
    end

    for key, group in pairs(logicalGroups) do
        self.treeHeadings[key] = group.count > 1 and marauth.language:GetPlural("builder.panel.tree.zone_boxes", group.count, group.name) or marauth.language:Get("builder.panel.tree.zone", group.name)
        self.headingZones[key] = group
    end

    for _, record in ipairs(records) do
        if ( self:Matches(record) and (self.browserMode != "catalogue" or self.catalogueCategory == "all" or record.category == self.catalogueCategory) ) then
            entries[#entries + 1] = record
        end
    end

    table.sort(entries, function(a, b)
        local firstGroup = self:GetTreeGroup(a)
        local secondGroup = self:GetTreeGroup(b)

        if ( firstGroup != secondGroup ) then
            local firstName, secondName = self.treeHeadings[firstGroup] or firstGroup, self.treeHeadings[secondGroup] or secondGroup

            if ( firstName != secondName ) then
                return firstName < secondName
            end

            return firstGroup < secondGroup
        end

        return string.lower(tostring(a.name or a.class or a.id)) < string.lower(tostring(b.name or b.class or b.id))
    end)

    local used = {}
    local order = 0
    local shown = 0
    local previousGroup

    for _, data in ipairs(entries) do
        local group = self:GetTreeGroup(data)
        local members = self.headingRecords[group] or {}
        members[#members + 1] = data
        self.headingRecords[group] = members
    end

    for _, data in ipairs(entries) do
        local group = self:GetTreeGroup(data)

        if ( group != previousGroup ) then
            local headingID = self.browserMode .. ":heading:" .. group
            local heading = self:GetBrowserRow(headingID)
            heading:SetEditorRecord({ name = self.treeHeadings[group] or group }, "heading", group)
            heading:SetVisible(true)
            heading:SetTall(HEADING_HEIGHT)
            heading:SetZPos(order)
            order = order + 1
            shown = shown + HEADING_HEIGHT
            used[headingID] = true
            previousGroup = group
        end

        local key = self.browserMode .. ":" .. tostring(data.collection or data.type) .. ":" .. tostring(data.id)
        local row = self:GetBrowserRow(key)
        local bVisible = !self.collapsed[group]
        row:SetEditorRecord(data, self.browserMode)
        row:SetVisible(bVisible)
        row:SetTall(bVisible and ROW_HEIGHT or 0)
        row:SetZPos(order)
        order = order + 1
        shown = shown + (bVisible and ROW_HEIGHT or 0)
        used[key] = true
    end

    for key, row in pairs(self.rows) do
        if ( !used[key] ) then
            row:SetVisible(false)
            row:SetTall(0)
        end
    end

    local bSearching = self.search:HasFocus() or self.search:GetValue() != ""
    local minimum = bSearching and self.browser:GetTall() + self.browser:GetVBar():GetScroll() or 0
    self:RefreshVisibilityCounts()
    self.rowHost:SetTall(math.max(shown, minimum))
    local bCatalogue = self.browserMode == "catalogue"
    local bError = bCatalogue and EDITOR.catalogueError != nil
    local message = marauth.language:GetPlural("builder.panel.browser.authored", #entries)

    if ( bCatalogue ) then
        message = EDITOR.catalogueError or (EDITOR.catalogueLoaded and marauth.language:GetPlural("builder.panel.browser.definitions", #entries) or marauth.language:Get("builder.panel.catalogue.loading", #entries))
    end

    self.catalogueStatus:SetText(message)
    self.catalogueRetry:SetVisible(bError)
    self.catalogueRetry:SetTall(bError and ScreenScale(9) or 0)
    self.browser:InvalidateLayout()
end

function PANEL:GetTreeGroup(data)
    if ( self.browserMode == "catalogue" ) then
        return tostring(data.category or data.type or "@builder.panel.tree.content")
    end

    if ( data.collection == "zones" and (data.logicalID or data.effectId or data.logicalId) ) then
        return "Zones / " .. tostring(data.logicalID or data.effectId or data.logicalId)
    end

    if ( data.group and data.group != "" ) then
        return "group:" .. data.group
    end

    return data.collection == "zones" and "@builder.panel.tree.zones" or BUILDER:GetLibraryName("layers", data.layer)
end

function PANEL:GetBrowserRow(key)
    if ( !IsValid(self.rows[key]) ) then
        self.rows[key] = self.rowHost:Add("marauth.builder.editor.row")
        self.rows[key]:Dock(TOP)
    end

    return self.rows[key]
end

function PANEL:SwitchRightTab(tab)
    self.rightTab = tab
    self.rightTabs:SetActive(tab)
    self.inspector:SetVisible(tab == "properties")
    self.environment:SetVisible(tab == "environment")
    self.library:SetVisible(tab == "layers" or tab == "history")
    self.libraryToolbar:SetVisible(tab == "layers")
    self.libraryToolbar:SetTall(tab == "layers" and ScreenScale(11) or 0)
    self:RefreshLibrary()
end

function PANEL:RefreshLibrary()
    local tab = self.rightTab
    local entries = tab == "layers" and BUILDER:GetLayers() or (tab == "history" and (BUILDER.metadata.history or {}) or {})
    local used = {}
    local count = 0

    for index, data in pairs(entries) do
        local key = tab .. ":" .. tostring(data.id or index)
        local row = self.libraryRows[key]

        if ( !IsValid(row) ) then
            row = self.libraryHost:Add("marauth.builder.editor.row")
            row:Dock(TOP)
            self.libraryRows[key] = row
        end

        row:SetEditorRecord(data, tab)
        row:SetTall(ROW_HEIGHT)
        row:SetVisible(true)
        row:SetZPos(tab == "history" and -(tonumber(index) or count) or count)
        used[key] = true
        count = count + 1
    end

    for key, row in pairs(self.libraryRows) do
        if ( !used[key] ) then
            row:SetTall(0)
            row:SetVisible(false)
        end
    end

    self.libraryHost:SetTall(count * ROW_HEIGHT)
    self.library:InvalidateLayout()
end

--- Opens a menu directly beneath the control that asked for it.
---@param menu Panel
---@param anchor? Panel
local function OpenBelow(menu, anchor)
    if ( !IsValid(anchor) ) then
        menu:Open()
        return
    end

    local x, y = anchor:LocalToScreen(0, anchor:GetTall())
    menu:Open(x, y, false, anchor)
end

--- Lists every grid size with the current one ticked.
---@param menu Panel
function PANEL:FillGridMenu(menu)
    for _, size in ipairs(EDITOR.gridSizes) do
        local option = menu:AddOption(marauth.language:Get("builder.panel.grid.units", size), function()
            EDITOR.grid = size
            EDITOR.bSnap = true
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.grid", size))
        end)

        option:SetChecked((EDITOR.grid or 16) == size)
    end
end

--- Lists the common camera fields of view with the current one ticked.
---@param menu Panel
function PANEL:FillCameraFOVMenu(menu)
    for _, fov in ipairs(EDITOR.cameraFOVs) do
        local option = menu:AddOption(marauth.language:Get("builder.panel.fov.degrees", fov), function()
            EDITOR:SetCameraFOV(fov)
        end)

        option:SetChecked(EDITOR:GetCameraFOV() == fov)
    end
end

function PANEL:OpenGridMenu(anchor)
    local menu = ui.Menu()
    menu:AddCommand("toggle_snap")
    menu:AddCommand("toggle_surface_snap")
    menu:AddCommand("toggle_grid")
    menu:AddSpacer()
    self:FillGridMenu(menu)
    OpenBelow(menu, anchor)
end

--- Adds one toggle that keeps a preference in step with its checkbox.
---@param menu Panel
---@param label string
---@param bChecked boolean
---@param OnChecked function
local function AddToggle(menu, label, bChecked, OnChecked)
    local option = menu:AddOption(label)
    option:SetIsCheckable(true)
    option:SetChecked(bChecked)

    option.OnChecked = function(_, bValue)
        OnChecked(bValue)
    end
end

--- Controls personal editor visibility without changing saved objects or event layers.
---@param menu Panel
function PANEL:FillVisibilityMenu(menu)
    for _, category in ipairs(VISIBILITY_CATEGORIES) do
        AddToggle(menu, category.label, EDITOR:IsTypeVisible(category.id), function(bVisible)
            EDITOR:SetTypeVisible(category.id, bVisible)
        end)
    end

    menu:AddSpacer()

    for _, category in ipairs(PERSPECTIVE_BOUNDS_CATEGORIES) do
        AddToggle(menu, category.label, EDITOR:IsPerspectiveBoundsVisible(category.id), function(bVisible)
            EDITOR:SetPerspectiveBoundsVisible(category.id, bVisible)
        end)
    end

    AddToggle(menu, marauth.language:Get("builder.panel.visibility.camera_guide"), EDITOR:IsCameraGuideVisible(), function(bVisible)
        EDITOR:SetCameraGuideVisible(bVisible)
    end)
end

function PANEL:OpenVisibilityMenu(anchor)
    local menu = ui.Menu()
    self:FillVisibilityMenu(menu)
    OpenBelow(menu, anchor)
end

--- Offers to add the selection to a group that already exists.
---@param menu Panel
function PANEL:FillGroupMenu(menu)
    for key, group in pairs(BUILDER.metadata.groups or {}) do
        menu:AddOption(tostring(group.name or group.id or key), function()
            EDITOR:SendOperation("group", { id = group.id or key })
        end)
    end
end

--- Offers every event layer as a home for the selection.
---@param menu Panel
function PANEL:FillLayerMenu(menu)
    for _, layer in ipairs(BUILDER:GetLayers()) do
        menu:AddOption(tostring(layer.name or layer.id), function()
            EDITOR:SendOperation("layer", { id = layer.id })
        end)
    end
end

--- Offers the three alignment modes on each axis, measured against the first selected object.
---@param menu Panel
function PANEL:FillAlignMenu(menu)
    for _, axis in ipairs({ "x", "y", "z" }) do
        local submenu = menu:AddSubMenu(marauth.language:Get("builder.panel.align.axis", string.upper(axis)))

        for _, mode in ipairs({ { "min", "builder.panel.align.min" }, { "center", "builder.panel.align.center" }, { "max", "builder.panel.align.max" } }) do
            submenu:AddOption(marauth.language:Get(mode[2]), function()
                if ( EDITOR.PreviewAlignment ) then
                    EDITOR:PreviewAlignment(axis, mode[1])
                    EDITOR:SetStatus(marauth.language:Get("builder.panel.status.alignment_ready"))
                end
            end)
        end
    end
end

function PANEL:OpenAlignMenu()
    local menu = ui.Menu()
    self:FillAlignMenu(menu)
    menu:Open()
end

--- Hammer's view label menu: change what a pane shows, or maximize it.
---@param view Panel
---@param anchor Panel
function PANEL:OpenViewMenu(view, anchor)
    local menu = ui.Menu()

    for _, kind in ipairs(VIEW_KINDS) do
        local option = menu:AddOption(VIEW_LABELS[kind], function()
            EDITOR.activeViewport = view
            self:ActivateView(kind)
        end)

        option:SetDetails(kind == "perspective" and "camera" or "views")
        option:SetChecked(view.kind == kind)
    end

    if ( view.kind == "perspective" ) then
        menu:AddSpacer()
        menu:AddCommand("toggle_fullbright")
        self:FillCameraFOVMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.menu.field_of_view")))
    end

    menu:AddSpacer()
    local index = table.KeyFromValue(self.grid.views, view)
    menu:AddOption(self.grid.maximized and marauth.language:Get("builder.panel.view.restore") or marauth.language:Get("builder.panel.view.maximize"), function()
        self.grid:ToggleMaximize(index)
    end):SetDetails(self.grid.maximized and "restore" or "maximize")

    OpenBelow(menu, anchor)
end

--- The right-click menu for a viewport, offering what can be done with the object under the cursor.
---@param view Panel
function PANEL:OpenViewportMenu(view)
    local menu = ui.Menu()

    if ( EDITOR:GetCommandContext().count > 0 ) then
        menu:AddCommand("properties")
        menu:AddCommand("frame_all")
        menu:AddSpacer()
        menu:AddCommand("copy")
        menu:AddCommand("paste")
        menu:AddCommand("duplicate")
        menu:AddCommand("delete")
        menu:AddCommand("drop_to_surface")
        menu:AddSpacer()
        menu:AddCommand("group")
        menu:AddCommand("ungroup")
        menu:AddCommand("rename_group")
        self:FillGroupMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.menu.add_to_group")))
        self:FillLayerMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.menu.assign_to_layer")))
        menu:AddSpacer()
        menu:AddCommand("hide_selection")
        menu:AddCommand("hide_other_zones")
        menu:AddCommand("clear_selection")
    else
        menu:AddCommand("paste")
        menu:AddCommand("tool_zone")
        menu:AddCommand("tool_entity")
        menu:AddSpacer()
        menu:AddCommand("show_hidden")
        menu:AddCommand("refresh")
    end

    menu:Open()
end

function PANEL:DeleteSelection()
    local targets = EDITOR:GetTargets()

    if ( !self:CanRunSelectionOperation("delete") ) then
        return
    end

    EDITOR:SendOperation("delete", {}, targets)
end

function PANEL:CanRunSelectionOperation(action)
    local targets = EDITOR:GetTargets()

    if ( #targets == 0 ) then
        return false
    end

    if ( EDITOR.pendingOperation ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.wait_edit"), false)
        return false
    end

    if ( EDITOR:GetSupportedOperations()[action] == false ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.unsupported"), false)
        return false
    end

    for _, target in ipairs(targets) do
        local record = EDITOR:GetRecord(target.collection, target.id)

        if ( record and record.protected and record.owner != LocalPlayer():SteamID64() ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.protected_selection", tostring(record.creatorName or record.owner)), false)
            return false
        end
    end

    return true
end

--- Duplicates the authored selection one grid step from its shared pivot.
function PANEL:DuplicateSelection()
    if ( !self:CanRunSelectionOperation("duplicate") ) then
        return
    end

    local draft = EDITOR:BeginDraft("duplicate")

    if ( !draft ) then
        return
    end

    local pivot = draft.pivot
    local grid = math.Clamp(tonumber(EDITOR.grid) or 16, 1, 1024)
    EDITOR:PreviewTransform(Vector(pivot.x + grid, pivot.y + grid, pivot.z), draft.pivotAng)
    EDITOR:CommitDraft()
end

function PANEL:GroupSelection()
    if ( !self:CanRunSelectionOperation("group") ) then
        return
    end

    EDITOR:PromptName(marauth.language:Get("builder.panel.group.title"), function(name)
        EDITOR:SendOperation("group", { name = name })
    end)
end

function PANEL:UngroupSelection()
    if ( self:CanRunSelectionOperation("group") ) then
        EDITOR:SendOperation("group", { ungroup = true })
    end
end

function PANEL:SavePrefab()
    if ( !self:CanRunSelectionOperation("prefab_save") ) then
        return
    end

    EDITOR:PromptName(marauth.language:Get("builder.panel.prefab.save_title"), function(name)
        EDITOR:SendOperation("prefab_save", { name = name })
    end)
end

function PANEL:GetActiveView()
    if ( IsValid(EDITOR.activeViewport) ) then
        return EDITOR.activeViewport
    end

    return self.grid.views[1]
end

--- Returns the active view if it is 2D, otherwise the first 2D view on show.
---@return Panel|nil
function PANEL:GetActiveOrthoView()
    local view = self:GetActiveView()

    if ( view.kind != "perspective" ) then
        return view
    end

    for _, candidate in ipairs(self.grid.views) do
        if ( candidate.kind != "perspective" and candidate:IsVisible() ) then
            EDITOR.activeViewport = candidate
            return candidate
        end
    end
end

function PANEL:ActivateView(kind)
    local view = self:GetActiveView()

    if ( kind == "perspective" and view.kind != "perspective" ) then
        for _, candidate in ipairs(self.grid.views) do
            if ( candidate != view and candidate.kind == "perspective" ) then
                candidate:SetEditorView(view.kind)
                break
            end
        end
    end

    view:SetEditorView(kind)
    EDITOR.activeViewport = view
    view:RequestFocus()

    if ( self.grid.maximized and self.grid.views[self.grid.maximized] != view ) then
        self.grid:ToggleMaximize(self.grid.maximized)
    end
end

function PANEL:ActivateCamera()
    local view

    for _, candidate in ipairs(self.grid.views) do
        if ( candidate.kind == "perspective" ) then
            view = candidate
            break
        end
    end

    if ( !view ) then
        self:ActivateView("perspective")
        view = self:GetActiveView()
    end

    EDITOR.activeViewport = view
    view:RequestFocus()

    if ( self.grid.maximized and self.grid.views[self.grid.maximized] != view ) then
        self.grid:ToggleMaximize(self.grid.maximized)
    end

    if ( view.SetCameraNavigation ) then
        view:SetCameraNavigation(true)
    end
end

function PANEL:MaximizeActiveView()
    local active = self:GetActiveView()

    for index, view in ipairs(self.grid.views) do
        if ( view == active ) then
            self.grid:ToggleMaximize(index)
            return
        end
    end
end

function PANEL:OpenProperties(bTransform)
    self:SwitchRightTab("properties")
    self.inspector:InspectSelection()
    local field = self.inspector.fields[bTransform and "pos" or "name"]

    if ( IsValid(field) and IsValid(field.entries[1]) ) then
        field.entries[1]:RequestFocus()
    end
end

function PANEL:OpenTransform()
    if ( !self:CanRunSelectionOperation("transform") or !EDITOR:GetSupportedTools().move ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.choose_transform"), false)
        return
    end

    local draft = EDITOR:BeginDraft("transform")

    if ( !draft ) then
        return
    end

    local window = ui.Modal(marauth.language:Get("builder.panel.preview.transform"), ScreenScale(180), ScreenScale(105))
    local transform = window:Add("marauth.builder.editor.transform")
    transform:Dock(FILL)
    transform.window = window
    transform.draft = draft
    transform:UpdateApplyState()
end

function PANEL:SnapSelection(bIndividual)
    local targets = EDITOR:GetTargets()

    if ( !self:CanRunSelectionOperation("transform") or !EDITOR:GetSupportedTools().move ) then
        return
    end

    if ( bIndividual and #targets > 1 ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.mixed_snap"), false)
        return
    end

    local mins = Vector(math.huge, math.huge, math.huge)

    for _, target in ipairs(targets) do
        local lower = EDITOR:GetWorldBounds(EDITOR:GetRecord(target.collection, target.id))
        mins.x = math.min(mins.x, lower.x)
        mins.y = math.min(mins.y, lower.y)
        mins.z = math.min(mins.z, lower.z)
    end

    local draft = EDITOR:BeginDraft("transform")

    if ( !draft ) then
        return
    end

    local grid = math.Clamp(tonumber(EDITOR.grid) or 16, 1, 1024)
    local pivot = draft.pivot
    EDITOR:PreviewTransform(Vector(pivot.x + math.Round(mins.x / grid) * grid - mins.x, pivot.y + math.Round(mins.y / grid) * grid - mins.y, pivot.z + math.Round(mins.z / grid) * grid - mins.z), draft.pivotAng)
    EDITOR:CommitDraft()
end

function PANEL:CopySelection()
    local targets = EDITOR:GetTargets()

    if ( #targets == 0 ) then
        return
    end

    for _, target in ipairs(targets) do
        local record = EDITOR:GetRecord(target.collection, target.id)

        if ( !record or record.protected and record.owner != LocalPlayer():SteamID64() ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.copy_protected", tostring(record and (record.creatorName or record.owner) or marauth.language:Get("builder.panel.owner.another"))), false)
            return
        end

        if ( record.error or record.operations and record.operations.duplicate == false ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.part_duplicate"), false)
            return
        end
    end

    self.clipboard = table.Copy(targets)
    local inspection = EDITOR.inspection

    if ( inspection ) then
        for _, target in ipairs(self.clipboard) do
            if ( target.collection == inspection.collection and target.id == inspection.id and target.token == inspection.token ) then
                target.guardToken = inspection.guardToken
            end
        end
    end

    EDITOR:SetStatus(marauth.language:GetPlural("builder.panel.status.copied", #targets))
end

function PANEL:PasteSelection()
    if ( !self.clipboard or #self.clipboard == 0 or EDITOR.pendingOperation ) then
        return
    end

    for _, target in ipairs(self.clipboard) do
        local record = EDITOR:GetRecord(target.collection, target.id)

        if ( !record or record.token != target.token ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.paste_changed"), false)
            return
        end

        if ( !EDITOR:IsRecordVisible(record) ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.paste_show"), false)
            return
        end

        if ( record.protected and record.owner != LocalPlayer():SteamID64() ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.paste_protected", tostring(record.creatorName or record.owner)), false)
            return
        end
    end

    if ( EDITOR:GetSupportedOperations(self.clipboard).duplicate == false ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.paste_part"), false)
        return
    end

    local view = self:GetActiveView()
    local x, y = view:CursorPos()
    local position = view.GetPlacementPoint and view:GetPlacementPoint(x, y) or EDITOR.focus
    EDITOR:SetSelection(self.clipboard)
    local draft = EDITOR:BeginDraft("duplicate")

    if ( !draft ) then
        return
    end

    draft.targets = table.Copy(self.clipboard)
    EDITOR:PreviewTransform(position, draft.pivotAng)
    draft.bChanged = true
    EDITOR:SetStatus(marauth.language:Get("builder.panel.status.paste_preview"))
end

--- Nudges authored geometry in the active 2D plane, or pans an empty view without saving.
function PANEL:NudgeSelection(key, bDuplicate)
    local view = self:GetActiveView()

    if ( view.kind == "perspective" ) then
        return
    end

    local right, up = view:GetBasis()
    local direction = key == KEY_LEFT and Vector(-right.x, -right.y, -right.z) or (key == KEY_RIGHT and right or (key == KEY_DOWN and Vector(-up.x, -up.y, -up.z) or up))
    local grid = math.Clamp(tonumber(EDITOR.grid) or 16, 1, 1024)
    local delta = Vector(direction.x * grid, direction.y * grid, direction.z * grid)

    if ( #EDITOR:GetTargets() == 0 ) then
        local pan = view.pan or Vector(0, 0, 0)
        view.pan = Vector(pan.x + delta.x, pan.y + delta.y, pan.z + delta.z)
        return
    end

    if ( !self:CanRunSelectionOperation(bDuplicate and "duplicate" or "transform") or !EDITOR:GetSupportedTools().move ) then
        return
    end

    local draft = EDITOR:BeginDraft(bDuplicate and "duplicate" or "transform")

    if ( !draft ) then
        return
    end

    local pivot = draft.pivot
    EDITOR:PreviewTransform(Vector(pivot.x + delta.x, pivot.y + delta.y, pivot.z + delta.z), draft.pivotAng)
    EDITOR:CommitDraft()
end

--- Drops the selection onto the surface below it, reporting why when it cannot.
function PANEL:DropSelectionToSurface()
    if ( !self:CanRunSelectionOperation("transform") or !EDITOR:GetSupportedTools().move ) then
        return
    end

    local bDropped, reason = EDITOR:DropSelectionToSurface()
    if ( !bDropped and reason ) then
        EDITOR:SetStatus(reason, false)
    end
end

function PANEL:OpenShortcutHelp()
    local window = ui.Modal(marauth.language:Get("builder.panel.controls.title"), ScreenScale(270), math.min(ScreenScale(250), ScrH() * 0.9))
    local list = ui.StyleScroll(window:Add("DScrollPanel"))
    list:Dock(FILL)
    local shortcuts = list:Add("marauth.builder.editor.shortcuts")
    shortcuts:Dock(TOP)
    shortcuts:Measure(ScreenScale(250))
    local note = ui.Body(window, marauth.language:Get("builder.panel.controls.note"))
    note:SetFont("marauth.builder.editor.caption")
    note:SetTextColor(ui.colors.muted)
    note:Dock(BOTTOM)
end

function PANEL:OnKeyCodePressed(key)
    if ( EDITOR:IsTyping() ) then
        return
    end

    local bControl = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
    local bShift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
    local bAlt = input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)

    if ( bControl and bShift and key == KEY_F ) then
        self:SwitchBrowser("objects")
        self.search:RequestFocus()
    elseif ( bControl and bShift and key == KEY_E ) then
        EDITOR:FrameSelection("perspective")
    elseif ( bControl and key == KEY_Z ) then
        RunConsoleCommand("gmod_undo")
    elseif ( bControl and key == KEY_Y ) then
        BUILDER:SendAction("redo")
    elseif ( bControl and key == KEY_E ) then
        EDITOR:FrameSelection("ortho")
    elseif ( bControl and key == KEY_A ) then
        EDITOR:FrameSelection("all")
    elseif ( bControl and key == KEY_B ) then
        self:SnapSelection(bShift)
    elseif ( bControl and !bShift and key == KEY_G ) then
        self:GroupSelection()
    elseif ( bControl and key == KEY_U ) then
        self:UngroupSelection()
    elseif ( bControl and !bShift and key == KEY_R ) then
        self:SavePrefab()
    elseif ( bControl and key == KEY_W and !bShift ) then
        EDITOR.bIgnoreGroups = !EDITOR.bIgnoreGroups
        EDITOR:SetStatus(marauth.language:Get(EDITOR.bIgnoreGroups and "builder.panel.status.ignore_on" or "builder.panel.status.ignore_off"))
    elseif ( bControl and key == KEY_M ) then
        self:OpenTransform()
    elseif ( bControl and key == KEY_C and !bShift or bControl and key == KEY_INSERT ) then
        self:CopySelection()
    elseif ( bControl and key == KEY_V or bShift and key == KEY_INSERT ) then
        self:PasteSelection()
    elseif ( bControl and key == KEY_X or bShift and key == KEY_DELETE ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.cut_unavailable"), false)
    elseif ( bControl and !bShift and key == KEY_S ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.save_report", tostring(marauth.language:Translate(BUILDER.metadata.saveStatus) or marauth.language:Get("builder.panel.status.save_waiting"))))
    elseif ( bAlt and (key == KEY_ENTER or key == KEY_PAD_ENTER) ) then
        self:OpenProperties()
    elseif ( key == KEY_ESCAPE ) then
        if ( EDITOR.worldPick ) then
            EDITOR:CancelWorldPick()
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.pick_cancelled"))
        elseif ( EDITOR.draft ) then
            local bKeepTool = EDITOR.tool == "zone"
            EDITOR:CancelDraft()

            if ( bKeepTool ) then
                return
            end
        else
            EDITOR:ClearSelection()
        end

        EDITOR:SetTool("select")
    elseif ( !bControl and bShift and key == KEY_Q ) then
        EDITOR:CancelDraft()
        EDITOR:ClearSelection()
        EDITOR:SetTool("select")
    elseif ( !bControl and bShift and key == KEY_S ) then
        EDITOR:ChooseTool("select")
    elseif ( !bControl and bShift and key == KEY_B ) then
        EDITOR:RunCommand("tool_zone")
    elseif ( bAlt and key == KEY_H ) then
        EDITOR:RunCommand("show_hidden")
    elseif ( !bControl and !bShift and key == KEY_H ) then
        EDITOR:RunCommand("hide_selection")
    elseif ( !bControl and bShift and key == KEY_E ) then
        EDITOR:RunCommand("tool_entity")
    elseif ( !bControl and bShift and key == KEY_C ) then
        self:ActivateCamera()
    elseif ( !bControl and bShift and key == KEY_G ) then
        EDITOR:RunCommand("tool_magnify")
    elseif ( !bControl and bShift and key == KEY_W ) then
        EDITOR.bSnap = !EDITOR.bSnap
    elseif ( !bControl and bShift and key == KEY_R ) then
        EDITOR.bShowGrid = EDITOR.bShowGrid == false
    elseif ( !bControl and bShift and key == KEY_Z ) then
        self:MaximizeActiveView()
    elseif ( key == KEY_LBRACKET or bAlt and key == KEY_A ) then
        EDITOR:StepGrid(-1)
    elseif ( key == KEY_RBRACKET or bAlt and key == KEY_S ) then
        EDITOR:StepGrid(1)
    elseif ( key == KEY_F2 ) then
        self:ActivateView("top")
    elseif ( key == KEY_F3 ) then
        self:ActivateView("side")
    elseif ( key == KEY_F4 ) then
        self:ActivateView("front")
    elseif ( key == KEY_F5 ) then
        self:ActivateView("perspective")
    elseif ( key == KEY_F1 ) then
        self:OpenShortcutHelp()
    elseif ( key == KEY_ENTER or key == KEY_PAD_ENTER ) then
        EDITOR:ApplyPreview()
    elseif ( key == KEY_DELETE ) then
        self:DeleteSelection()
    elseif ( !bControl and !bAlt and (key == KEY_LEFT or key == KEY_RIGHT or key == KEY_UP or key == KEY_DOWN) ) then
        self:NudgeSelection(key, bShift)
    elseif ( !bControl and !bShift and !bAlt and key == KEY_END ) then
        self:DropSelectionToSurface()
    elseif ( bControl and (key == KEY_N or key == KEY_O) ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.single_server"), false)
    elseif ( bControl and bShift and key == KEY_S ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.sound_unavailable"), false)
    elseif ( key == KEY_F9 or bControl and (key == KEY_T or key == KEY_H or bShift and (key == KEY_C or key == KEY_W or key == KEY_G or key == KEY_R)) or !bControl and bShift and (key == KEY_B or key == KEY_V or key == KEY_X or key == KEY_A or key == KEY_T or key == KEY_D or key == KEY_O) ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.compiled_readonly"), false)
    end
end

--- Resizes the docked panels when a splitter that belongs to the window is dragged.
---@param kind string
---@param x number
---@param y number
function PANEL:OnSplit(kind, x, y)
    if ( kind == "vertical" ) then
        self.dockWide = math.Clamp(self:GetWide() - x, ScreenScale(72), self:GetWide() * 0.45)
    else
        local top = self.contentY or 0
        self.paneSplit = math.Clamp((y - top) / math.max(1, self.contentTall or 1), 0.15, 0.85)
    end

    self:InvalidateLayout()
end

function PANEL:PerformLayout(w, h)
    local titleTall = ScreenScale(7)
    local menuTall = ScreenScale(8)
    local toolbarTall = ScreenScale(11)
    local statusTall = ScreenScale(8)
    local stripWide = ScreenScale(12)
    local gap = math.max(3, ScreenScale(1))
    local dockWide = self.dockWide or math.Clamp(w * 0.2, ScreenScale(88), ScreenScale(112))
    local headerTall = titleTall + menuTall + toolbarTall
    local hidden = 1 - (self.introFraction or 1)
    local dropY = math.floor(-headerTall * hidden)
    local liftY = math.floor(statusTall * hidden)
    local slideX = math.floor(stripWide * hidden)
    local dockSlide = math.floor((dockWide + gap) * hidden)
    self.titlebar:SetPos(0, dropY)
    self.titlebar:SetSize(w, titleTall)
    self.menubar:SetPos(0, dropY + titleTall)
    self.menubar:SetSize(w, menuTall)
    self.toolbar:SetPos(0, dropY + titleTall + menuTall)
    self.toolbar:SetSize(w, toolbarTall)
    self.statusbar:SetPos(0, h - statusTall + liftY)
    self.statusbar:SetSize(w, statusTall)
    local contentY = headerTall
    local contentTall = math.max(ScreenScale(60), h - contentY - statusTall)
    self.contentY, self.contentTall = contentY, contentTall
    self.toolstrip:SetPos(-slideX, contentY)
    self.toolstrip:SetSize(stripWide, contentTall)
    local dockX = w - dockWide + dockSlide
    local leftTall = math.floor(contentTall * self.paneSplit)
    self.left:SetPos(dockX, contentY)
    self.left:SetSize(dockWide, leftTall)
    self.paneSplitter:SetPos(dockX, contentY + leftTall)
    self.paneSplitter:SetSize(dockWide, gap)
    self.right:SetPos(dockX, contentY + leftTall + gap)
    self.right:SetSize(dockWide, contentTall - leftTall - gap)
    self.dockSplitter:SetPos(dockX - gap, contentY)
    self.dockSplitter:SetSize(gap, contentTall)
    self.grid:SetPos(stripWide, contentY)
    self.grid:SetSize(math.max(64, w - stripWide - dockWide - gap), contentTall)
end

function PANEL:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.dock)
    return true
end

function PANEL:PaintOver(w, h)
    ui.PaintTooltip(w, h)
end

function PANEL:Think()
    if ( EDITOR.frame != self ) then
        self:Remove()
        return
    end

    local client = LocalPlayer()

    if ( !IsValid(client) or !client:Alive() or !BUILDER:IsBuilding(client) ) then
        EDITOR:Close()
        return
    end

    if ( self:GetWide() != ScrW() or self:GetTall() != ScrH() ) then
        self:SetSize(ScrW(), ScrH())
    end

    if ( self.introFraction < 1 ) then
        self.introFraction = ui.EaseOut(ui.Progress(self.openedAt, INTRO_TIME))
        self:InvalidateLayout()
    end

    local context = EDITOR:GetCommandContext()
    self.toolbar:Refresh(context)
    self.toolstrip:Refresh(context)
    EDITOR:ThinkEffects()
    EDITOR:CheckRequestTimeouts()
end

function PANEL:OnClose()
    if ( !self.bClosing ) then
        EDITOR:Close()
    end
end

function PANEL:OnRemove()
    if ( EDITOR.viewports == self.viewports ) then
        EDITOR.viewports = nil
    end

    if ( EDITOR.frame == self ) then
        EDITOR.frame = nil
        EDITOR:StopCameraSession()
        EDITOR:Release()
        EDITOR.inspection = nil
    end
end

vgui.Register("marauth.builder.editor.workspace", PANEL, "DFrame")

--- Retrieves the server-approved catalogue through sequential bounded pages.
function EDITOR:RequestCatalogue(attempt)
    self.catalogueSerial = (self.catalogueSerial or 0) + 1
    self.catalogue = {}
    self.catalogueLoaded = false
    self.catalogueError = nil
    self.catalogueRequest = {
        id = "editor.catalog:" .. tostring(self.catalogueSerial),
        category = "all",
        cursor = 0,
        attempt = attempt or 0,
    }
    self:SendCataloguePage()

    if ( IsValid(self.frame) ) then
        self.frame:RefreshBrowser()
    end
end

function EDITOR:SendCataloguePage()
    local request = self.catalogueRequest

    if ( !request or !IsValid(self.frame) ) then
        return
    end

    request.nextSend = nil
    request.awaiting = true
    request.deadline = RealTime() + CATALOGUE_TIMEOUT

    net.Start("marauth.builder.editor.catalog")
        net.WriteString(request.id)
        net.WriteString(request.category)
        net.WriteUInt(request.cursor, 32)
    net.SendToServer()
end

function EDITOR:ReceiveCatalogue(requestID, category, page, nextCursor)
    local request = self.catalogueRequest

    if ( !request or !request.awaiting or requestID != request.id or category != request.category or !istable(page) ) then
        return
    end

    request.awaiting = false
    request.deadline = nil

    for _, row in ipairs(page) do
        self.catalogue[#self.catalogue + 1] = row
    end

    if ( isnumber(nextCursor) and nextCursor > request.cursor ) then
        request.cursor = nextCursor
        request.nextSend = RealTime() + 0.3
    else
        self.catalogueRequest = nil
        self.catalogueLoaded = true
    end

    if ( IsValid(self.frame) ) then
        self.frame:RefreshBrowser()
    end
end

--- Retains partial content and exposes an explicit retry after a failed catalogue request.
function EDITOR:FailCatalogue(message)
    self.catalogueRequest = nil
    self.catalogueLoaded = false
    self.catalogueError = tostring(marauth.language:Translate(message) or marauth.language:Get("builder.panel.catalogue.failed"))
    self:SetStatus(self.catalogueError, false)

    if ( IsValid(self.frame) ) then
        self.frame:RefreshBrowser()
    end
end

--- Recovers read-only catalogue transfers and releases unacknowledged edits without replaying them.
function EDITOR:CheckRequestTimeouts()
    local request = self.catalogueRequest

    if ( request and request.nextSend and RealTime() >= request.nextSend ) then
        self:SendCataloguePage()
    elseif ( request and request.deadline and RealTime() >= request.deadline ) then
        if ( request.attempt < CATALOGUE_RETRIES ) then
            self:RequestCatalogue(request.attempt + 1)
            self:SetStatus(marauth.language:Get("builder.panel.catalogue.retrying"), false)
        else
            self:FailCatalogue(marauth.language:Get("builder.panel.catalogue.no_response"))
        end
    end

    local pending = self.pendingOperation

    if ( !pending or RealTime() - pending.startedAt < OPERATION_TIMEOUT ) then
        return
    end

    if ( isfunction(self.ClearSubmittedPreview) ) then
        self:ClearSubmittedPreview(pending.id)
    end

    self.pendingOperation = nil

    if ( IsValid(self.frame) ) then
        local inspector = self.frame.inspector

        if ( inspector.applyRequestID == pending.id ) then
            inspector.bApplying = false
            inspector.applyRequestID = nil
            inspector.applyRevisions = nil
        end

        inspector:InspectSelection()
        inspector:UpdateApplyState()
    end

    BUILDER:Request()
    self:SetStatus(marauth.language:Get("builder.panel.status.edit_timeout"), false)
end

--- Displays prefab thumbnails through the same compact editor chrome as other previews.
function EDITOR:OpenPrefabCataloguePreview(entry)
    local prefab = BUILDER.GetPrefab and BUILDER:GetPrefab(entry.definition or entry.id)

    if ( !prefab ) then
        for _, candidate in pairs(BUILDER.metadata.prefabs or {}) do
            if ( candidate.id == entry.id or candidate.name == entry.definition or candidate.name == entry.name ) then
                prefab = candidate
                break
            end
        end
    end

    if ( !prefab or !istable(prefab.records) or #prefab.records < 1 ) then
        self:SetStatus(marauth.language:Get("builder.panel.prefab.loading"), false)
        return
    end

    local window = ui.Modal(marauth.language:Translate(prefab.name or marauth.language:Get("builder.panel.prefab.preview_title")), ScreenScale(200), ScreenScale(165))
    local models = {}
    local seen = {}

    for _, record in ipairs(prefab.records) do
        local model = record.model

        if ( isstring(model) and model != "" and !seen[model] and util.IsValidModel(model) ) then
            models[#models + 1] = model
            seen[model] = true
        end
    end

    local description = marauth.language:Get("builder.panel.prefab.counts", #prefab.records, #models)
    ui.Body(window, description)
    local list = window:Add("DScrollPanel")
    list:Dock(FILL)
    list:SetPadding(0)
    local layout = list:Add("DIconLayout")
    layout:Dock(TOP)
    layout:SetSpaceX(ScreenScale(2))
    layout:SetSpaceY(ScreenScale(2))

    for i = 1, math.min(#models, 64) do
        local icon = layout:Add("SpawnIcon")
        icon:SetSize(ScreenScale(30), ScreenScale(30))
        icon:SetModel(models[i])
        icon:SetTooltip(nil)
        icon:SetMouseInputEnabled(false)
    end

    if ( #models == 0 ) then
        ui.Body(window, marauth.language:Get("builder.panel.prefab.no_thumbnails"))
    end

    local place = CreateAction(window, marauth.language:Get("builder.panel.action.preview_placement"), function()
        window:Close()
        self:BeginContentPlacement(entry)
    end)

    place:Dock(BOTTOM)
end

--- Creates a model or prefab preview only on explicit request.
function EDITOR:OpenCataloguePreview(entry)
    if ( entry.type == "prefab" ) then
        self:OpenPrefabCataloguePreview(entry)
        return
    end

    if ( !isstring(entry.model) or entry.model == "" or !util.IsValidModel(entry.model) ) then
        self:SetStatus(marauth.language:Get("builder.panel.status.no_model_preview"))
        return
    end

    local window = ui.Modal(marauth.language:Translate(entry.name or marauth.language:Get("builder.panel.content.preview_title")), ScreenScale(190), ScreenScale(150))
    local model = window:Add("DModelPanel")
    model:Dock(FILL)
    model:SetModel(entry.model)

    if ( IsValid(model.Entity) ) then
        local mins, maxs = model.Entity:GetRenderBounds()
        local center = (mins + maxs) * 0.5
        local size = math.max((maxs - mins):Length(), 16)
        model:SetLookAt(center)
        model:SetCamPos(center + Vector(size, size, size * 0.6))
    end

    local place = CreateAction(window, marauth.language:Get("builder.panel.action.place"), function()
        window:Close()
        self:BeginContentPlacement(entry)
    end)

    place:Dock(BOTTOM)
end

--- Requests a model for definitions that intentionally accept an installed model path.
function EDITOR:BeginContentPlacement(entry)
    if ( (entry.type == "prop" or entry.type == "lootable") and (!isstring(entry.model) or entry.model == "") ) then
        local window = ui.Modal(marauth.language:Translate(entry.name or marauth.language:Get("builder.panel.content.choose_model")), ScreenScale(165), ScreenScale(76))
        local model = ui.Field(window, marauth.language:Get("builder.panel.field.model_path"), "models/... .mdl")
        local submit = CreateAction(window, marauth.language:Get("builder.panel.action.preview_placement"), function()
            local path = string.Trim(model:GetValue())

            if ( !string.match(path, "^models/[^%z]+%.mdl$") or !util.IsValidModel(path) ) then
                self:SetStatus(marauth.language:Get("builder.panel.status.model_path"), false)
                model:RequestFocus()
                return
            end

            local definition = table.Copy(entry)
            definition.model = path
            definition.defaults = definition.defaults or {}
            definition.defaults.model = path
            window:Close()
            self:BeginPlacement(definition)
        end)

        submit:Dock(BOTTOM)

        model.OnEnter = function()
            submit:DoClick()
        end

        model:RequestFocus()
        return
    end

    self:BeginPlacement(entry)
    self:SetStatus(marauth.language:Get("builder.panel.status.choose_position"))
end

--- Opens the live editor without changing the character's position or Sandbox state.
function EDITOR:Open()
    if ( !BUILDER:IsBuilding(LocalPlayer()) ) then
        return false
    end

    if ( IsValid(self.frame) ) then
        self.frame:SetVisible(true)
        self.frame:MakePopup()
        self:StartCameraSession()
        return true
    end

    if ( marauth.zone and marauth.zone.editor and marauth.zone.editor.Close ) then
        marauth.zone.editor:Close()
    end

    BUILDER:ClearPreview()
    self:Reset()
    self:RemoveOrphanFrames()
    local bCreated, frame = pcall(vgui.Create, "marauth.builder.editor.workspace")

    if ( !bCreated ) then
        self:RemoveOrphanFrames()
        marauth.util:PrintError("[Build Editor] The window could not be built: " .. tostring(frame))
        return false
    end

    self.frame = frame
    self.frame:SwitchBrowser("objects")
    self.frame:SwitchRightTab("properties")
    self.frame.inspector:InspectSelection()
    self:StartCameraSession()
    self:RequestCatalogue()
    BUILDER:Request()
    ui.Cue(MARAUTH_SOUNDS_UI_ENTER)

    return true
end

--- Cancels every uncommitted preview and releases the server-owned visibility session.
function EDITOR:Close()
    local frame = self.frame
    self.frame = nil
    self.viewports = nil
    self.cameraFlight = nil
    self.effects = nil
    ui.hover = nil
    CloseDermaMenus()
    self:StopCameraSession()
    self:Release()
    self.catalogueRequest = nil
    self.inspection = nil

    if ( IsValid(frame) ) then
        ui.Cue(MARAUTH_SOUNDS_UI_BACK)
        frame:SetVisible(false)
        frame.bClosing = true
        frame:Remove()
    end
end

function EDITOR:Toggle()
    if ( IsValid(self.frame) ) then
        self:Close()
    else
        self:Open()
    end
end

function EDITOR:RefreshWorkspace()
    if ( !IsValid(self.frame) ) then
        return
    end

    self.frame:RefreshBrowser()
    self.frame:RefreshLibrary()
end

function EDITOR:SelectionChanged()
    self.selectionChangedAt = RealTime()

    if ( IsValid(self.frame) ) then
        self.frame.inspector:InspectSelection()
    end
end

function EDITOR:ReceiveOperationResult(bSuccess, message, requestID, created)
    message = marauth.language:Translate(message)

    if ( self.catalogueRequest and requestID == self.catalogueRequest.id ) then
        if ( !bSuccess ) then
            self:FailCatalogue(message)
        end

        return
    end

    local pending = self.pendingOperation

    if ( !pending or pending.id != requestID ) then
        return
    end

    if ( isfunction(self.ReceiveSubmittedPreviewResult) ) then
        self:ReceiveSubmittedPreviewResult(bSuccess, requestID, created)
    end

    self.pendingOperation = nil
    self:SetStatus(message, bSuccess)
    self:PlayOperationEffect(pending, bSuccess)

    if ( bSuccess and pending.action == "create" and IsValid(self.frame) ) then
        self.frame.toolbar.zonebar:ResetName()
    end

    if ( bSuccess and IsValid(self.frame) ) then
        local inspector = self.frame.inspector

        if ( pending.action == "update" and inspector.bApplying and inspector.applyRequestID == requestID ) then
            inspector:MarkApplied()
        else
            inspector:InspectSelection()
        end

        inspector:UpdateApplyState()
        self:RefreshWorkspace()
    elseif ( !bSuccess and IsValid(self.frame) ) then
        local inspector = self.frame.inspector

        if ( inspector.applyRequestID == requestID ) then
            inspector.bApplying = false
            inspector.applyRequestID = nil
            inspector.applyRevisions = nil
        end

        inspector:UpdateApplyState()
    end
end

net.Receive("marauth.builder.editor.catalog", function()
    local requestID = net.ReadString()
    local category = net.ReadString()
    local page = net.ReadTable(true)

    local nextCursor
    if ( net.ReadBool() ) then
        nextCursor = net.ReadUInt(32)
    end

    EDITOR:ReceiveCatalogue(requestID, category, page, nextCursor)
end)

net.Receive("marauth.builder.editor.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    local created
    if ( net.ReadBool() ) then
        created = net.ReadTable(true)
    end

    EDITOR:ReceiveOperationResult(bSuccess, message, requestID, created)
end)

hook.Add("MarauthBuilderEditorSelectionChanged", "marauth.builder.editor.inspection", function()
    EDITOR:SelectionChanged()
end)

hook.Add("MarauthBuilderEditorDraftChanged", "marauth.builder.editor.bounds_preview", function()
    EDITOR:BoundsPreviewChanged()
end)

hook.Add("MarauthBuilderEditorVisibilityChanged", "marauth.builder.editor.visibility", function()
    EDITOR:RefreshWorkspace()
end)

hook.Add("OnBuilderSessionUpdated", "marauth.builder.editor.workspace", function()
    EDITOR:RefreshWorkspace()
end)

hook.Add("OnReloaded", "marauth.builder.editor.workspace", function()
    EDITOR:Close()
end)
