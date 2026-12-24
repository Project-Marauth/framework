--- One registry of everything the World Editor can do, so the menu bar, toolbars, context menus and tooltips can never disagree about a label, a shortcut or whether an action is available.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor
local GRID_SIZES = { 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024 }

EDITOR.commands = {}
EDITOR.gridSizes = GRID_SIZES

--- Registers a command.
---@param id string
---@param definition table `label`, `glyph`, `shortcut`, `hint`, `Run(frame)`, and optional `IsEnabled(context)` and `IsChecked(context)`.
function EDITOR:RegisterCommand(id, definition)
    definition.id = id
    self.commands[id] = definition
end

--- Returns a registered command, failing loudly on a typo.
---@param id string
---@return table
function EDITOR:GetCommand(id)
    return self.commands[id] or error("Unknown editor command " .. tostring(id))
end

--- Runs a command if the workspace is open and the command is currently available.
---@param id string
---@return boolean
function EDITOR:RunCommand(id)
    local command = self:GetCommand(id)
    local frame = self.frame

    if ( !IsValid(frame) or command.IsEnabled and command.IsEnabled(self:GetCommandContext()) != true ) then
        return false
    end

    command.Run(frame)

    return true
end

--- Summarises the selection once per frame, which every command's availability is read from.
---@return table
function EDITOR:BuildCommandContext()
    local targets = self:GetTargets()
    local client = LocalPlayer()
    local bProtected = false

    for _, target in ipairs(targets) do
        local record = self:GetRecord(target.collection, target.id)

        if ( record and record.protected and record.owner != client:SteamID64() ) then
            bProtected = true
            break
        end
    end

    return {
        count = #targets,
        tools = self:GetSupportedTools(),
        operations = self:GetSupportedOperations(),
        bProtected = bProtected,
        bLocked = #targets == 0 or bProtected or self.submittedPreview != nil,
        bSubmitted = self.submittedPreview != nil,
    }
end

--- Returns this frame's selection summary, building it if the workspace has not yet.
---@return table
function EDITOR:GetCommandContext()
    local frame = FrameNumber()

    if ( self.commandContextFrame != frame or !self.commandContext ) then
        self.commandContextFrame = frame
        self.commandContext = self:BuildCommandContext()
    end

    return self.commandContext
end

--- Returns the group every selected object belongs to, or nothing if they do not all share one.
---@return string|nil
function EDITOR:GetSelectedGroup()
    local group

    for _, target in ipairs(self:GetTargets()) do
        local record = self:GetRecord(target.collection, target.id)

        if ( !record or !record.group or record.group == "" or group and group != record.group ) then
            return
        end

        group = record.group
    end

    return group
end

--- Changes the snap grid by one step and says so.
---@param direction number -1 for smaller, 1 for larger.
function EDITOR:StepGrid(direction)
    local grid = self.grid or 16
    self.grid = direction < 0 and math.max(1, grid / 2) or math.min(1024, grid * 2)
    self:SetStatus(marauth.language:Get("builder.panel.status.grid", self.grid))
end

--- Picks a tool and acknowledges it with a quiet click.
---@param tool string
function EDITOR:ChooseTool(tool)
    self:SetTool(tool)

    if ( self.tool == tool ) then
        self.panelUI.Cue(MARAUTH_SOUNDS_BUTTON_HOVER)
    end
end

local function CanUseTool(tool)
    return function(context)
        return !context.bSubmitted and context.count > 0 and context.tools[tool] == true and !context.bProtected
    end
end

local function HasOperation(operation)
    return function(context)
        return !context.bLocked and context.operations[operation] != false
    end
end

local function DefineTool(id, tool, label, glyph, shortcut, hint)
    EDITOR:RegisterCommand(id, {
        label = label,
        glyph = glyph,
        shortcut = shortcut,
        hint = hint,
        IsEnabled = tool != "select" and CanUseTool(tool) or nil,
        IsChecked = function()
            local view = IsValid(EDITOR.activeViewport) and EDITOR.activeViewport

            return EDITOR.tool == tool and !(view and (view.bMagnify or view.bCameraNavigation))
        end,
        Run = function()
            EDITOR:ChooseTool(tool)
        end,
    })
end

DefineTool("tool_select", "select", "@builder.panel.command.tool_select.label", "select", "Shift+S", "@builder.panel.command.tool_select.hint")
DefineTool("tool_move", "move", "@builder.panel.command.tool_move.label", "move", nil, "@builder.panel.command.tool_move.hint")
DefineTool("tool_rotate", "rotate", "@builder.panel.command.tool_rotate.label", "rotate", nil, "@builder.panel.command.tool_rotate.hint")
DefineTool("tool_resize", "resize", "@builder.panel.command.tool_resize.label", "resize", nil, "@builder.panel.command.tool_resize.hint")

EDITOR:RegisterCommand("tool_zone", {
    label = "@builder.panel.command.tool_zone.label",
    glyph = "zone",
    shortcut = "Shift+B",
    hint = "@builder.panel.command.tool_zone.hint",
    IsEnabled = function(context)
        return context.tools.zone == true and !context.bSubmitted
    end,
    IsChecked = function()
        return EDITOR.tool == "zone"
    end,
    Run = function()
        EDITOR:ChooseTool("zone")
    end,
})

EDITOR:RegisterCommand("tool_magnify", {
    label = "@builder.panel.command.tool_magnify.label",
    glyph = "magnify",
    shortcut = "Shift+G",
    hint = "@builder.panel.command.tool_magnify.hint",
    IsChecked = function()
        return IsValid(EDITOR.activeViewport) and EDITOR.activeViewport.bMagnify == true
    end,
    Run = function(frame)
        local view = frame:GetActiveOrthoView()

        if ( view ) then
            view:SetMagnifyMode(!view.bMagnify)
        end
    end,
})

EDITOR:RegisterCommand("tool_camera", {
    label = "@builder.panel.command.tool_camera.label",
    glyph = "camera",
    shortcut = "Shift+C",
    hint = "@builder.panel.command.tool_camera.hint",
    IsChecked = function()
        return IsValid(EDITOR.activeViewport) and EDITOR.activeViewport.bCameraNavigation == true
    end,
    Run = function(frame)
        frame:ActivateCamera()
    end,
})

EDITOR:RegisterCommand("tool_entity", {
    label = "@builder.panel.command.tool_entity.label",
    glyph = "entity",
    shortcut = "Shift+E",
    hint = "@builder.panel.command.tool_entity.hint",
    Run = function(frame)
        frame:SwitchBrowser("catalogue")
        frame.search:RequestFocus()
    end,
})

EDITOR:RegisterCommand("fit_room", {
    label = "@builder.panel.command.fit_room.label",
    glyph = "fitroom",
    hint = "@builder.panel.command.fit_room.hint",
    IsEnabled = function()
        return EDITOR:CanUseBoxControls() == true
    end,
    Run = function()
        EDITOR:FitRoom()
    end,
})

EDITOR:RegisterCommand("undo", {
    label = "@builder.panel.command.undo.label",
    glyph = "undo",
    shortcut = "Ctrl+Z",
    hint = "@builder.panel.command.undo.hint",
    Run = function()
        RunConsoleCommand("gmod_undo")
    end,
})

EDITOR:RegisterCommand("redo", {
    label = "@builder.panel.command.redo.label",
    glyph = "redo",
    shortcut = "Ctrl+Y",
    hint = "@builder.panel.command.redo.hint",
    Run = function()
        BUILDER:SendAction("redo")
    end,
})

EDITOR:RegisterCommand("copy", {
    label = "@builder.panel.command.copy.label",
    glyph = "copy",
    shortcut = "Ctrl+C",
    hint = "@builder.panel.command.copy.hint",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function(frame)
        frame:CopySelection()
    end,
})

EDITOR:RegisterCommand("paste", {
    label = "@builder.panel.command.paste.label",
    glyph = "paste",
    shortcut = "Ctrl+V",
    hint = "@builder.panel.command.paste.hint",
    IsEnabled = function()
        local frame = EDITOR.frame

        return IsValid(frame) and frame.clipboard != nil and #frame.clipboard > 0 and !EDITOR.pendingOperation
    end,
    Run = function(frame)
        frame:PasteSelection()
    end,
})

EDITOR:RegisterCommand("duplicate", {
    label = "@builder.panel.command.duplicate.label",
    glyph = "duplicate",
    shortcut = "Shift+arrow",
    hint = "@builder.panel.command.duplicate.hint",
    IsEnabled = HasOperation("duplicate"),
    Run = function(frame)
        frame:DuplicateSelection()
    end,
})

EDITOR:RegisterCommand("delete", {
    label = "@builder.panel.command.delete.label",
    glyph = "delete",
    shortcut = "Delete",
    hint = "@builder.panel.command.delete.hint",
    IsEnabled = HasOperation("delete"),
    Run = function(frame)
        frame:DeleteSelection()
    end,
})

EDITOR:RegisterCommand("clear_selection", {
    label = "@builder.panel.command.clear_selection.label",
    glyph = "cancel",
    shortcut = "Shift+Q",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        EDITOR:ClearSelection()
        EDITOR:SetTool("select")
    end,
})

EDITOR:RegisterCommand("properties", {
    label = "@builder.panel.command.properties.label",
    glyph = "properties",
    shortcut = "Alt+Enter",
    hint = "@builder.panel.command.properties.hint",
    IsEnabled = function(context)
        return context.count == 1
    end,
    Run = function(frame)
        frame:OpenProperties()
    end,
})

EDITOR:RegisterCommand("transform", {
    label = "@builder.panel.command.transform.label",
    glyph = "transform",
    shortcut = "Ctrl+M",
    hint = "@builder.panel.command.transform.hint",
    IsEnabled = function(context)
        return !context.bLocked and context.tools.move == true and context.operations.transform != false
    end,
    Run = function(frame)
        frame:OpenTransform()
    end,
})

EDITOR:RegisterCommand("group", {
    label = "@builder.panel.command.group.label",
    glyph = "group",
    shortcut = "Ctrl+G",
    hint = "@builder.panel.command.group.hint",
    IsEnabled = HasOperation("group"),
    Run = function(frame)
        frame:GroupSelection()
    end,
})

EDITOR:RegisterCommand("ungroup", {
    label = "@builder.panel.command.ungroup.label",
    glyph = "ungroup",
    shortcut = "Ctrl+U",
    hint = "@builder.panel.command.ungroup.hint",
    IsEnabled = HasOperation("group"),
    Run = function(frame)
        frame:UngroupSelection()
    end,
})

EDITOR:RegisterCommand("rename_group", {
    label = "@builder.panel.command.rename_group.label",
    glyph = "group",
    hint = "@builder.panel.command.rename_group.hint",
    IsEnabled = function()
        return EDITOR:GetSelectedGroup() != nil
    end,
    Run = function()
        EDITOR:RenameGroup(EDITOR:GetSelectedGroup())
    end,
})

EDITOR:RegisterCommand("ignore_groups", {
    label = "@builder.panel.command.ignore_groups.label",
    glyph = "ignoregroups",
    shortcut = "Ctrl+W",
    hint = "@builder.panel.command.ignore_groups.hint",
    IsChecked = function()
        return EDITOR.bIgnoreGroups == true
    end,
    Run = function()
        EDITOR.bIgnoreGroups = !EDITOR.bIgnoreGroups
        EDITOR:SetStatus(marauth.language:Get(EDITOR.bIgnoreGroups and "builder.panel.status.ignore_on" or "builder.panel.status.ignore_off"))
    end,
})

EDITOR:RegisterCommand("align", {
    label = "@builder.panel.command.align.label",
    glyph = "align",
    hint = "@builder.panel.command.align.hint",
    IsEnabled = function(context)
        return context.count >= 2 and !context.bProtected and !context.bSubmitted and context.operations.align != false
    end,
    Run = function(frame)
        frame:OpenAlignMenu()
    end,
})

EDITOR:RegisterCommand("prefab", {
    label = "@builder.panel.command.prefab.label",
    glyph = "prefab",
    shortcut = "Ctrl+R",
    hint = "@builder.panel.command.prefab.hint",
    IsEnabled = HasOperation("prefab_save"),
    Run = function(frame)
        frame:SavePrefab()
    end,
})

EDITOR:RegisterCommand("snap_selection", {
    label = "@builder.panel.command.snap_selection.label",
    glyph = "snap",
    shortcut = "Ctrl+B",
    hint = "@builder.panel.command.snap_selection.hint",
    IsEnabled = function(context)
        return !context.bLocked and context.tools.move == true
    end,
    Run = function(frame)
        frame:SnapSelection(false)
    end,
})

EDITOR:RegisterCommand("environment_properties", {
    label = "@builder.panel.command.environment_properties.label",
    glyph = "info",
    hint = "@builder.panel.command.environment_properties.hint",
    Run = function(frame)
        frame:SwitchRightTab("environment")
    end,
})

EDITOR:RegisterCommand("toggle_snap", {
    label = "@builder.panel.command.toggle_snap.label",
    glyph = "snap",
    shortcut = "Shift+W",
    hint = "@builder.panel.command.toggle_snap.hint",
    IsChecked = function()
        return EDITOR.bSnap != false
    end,
    Run = function()
        EDITOR.bSnap = !EDITOR.bSnap
    end,
})

EDITOR:RegisterCommand("toggle_surface_snap", {
    label = "@builder.panel.command.toggle_surface_snap.label",
    glyph = "snap",
    hint = "@builder.panel.command.toggle_surface_snap.hint",
    IsChecked = function()
        return EDITOR.bSurfaceSnap != false
    end,
    Run = function()
        EDITOR.bSurfaceSnap = EDITOR.bSurfaceSnap == false
    end,
})

EDITOR:RegisterCommand("drop_to_surface", {
    label = "@builder.panel.command.drop_to_surface.label",
    glyph = "align",
    shortcut = "End",
    hint = "@builder.panel.command.drop_to_surface.hint",
    IsEnabled = HasOperation("transform"),
    Run = function(frame)
        frame:DropSelectionToSurface()
    end,
})

EDITOR:RegisterCommand("toggle_grid", {
    label = "@builder.panel.command.toggle_grid.label",
    glyph = "gridshow",
    shortcut = "Shift+R",
    hint = "@builder.panel.command.toggle_grid.hint",
    IsChecked = function()
        return EDITOR.bShowGrid != false
    end,
    Run = function()
        EDITOR.bShowGrid = EDITOR.bShowGrid == false
    end,
})

EDITOR:RegisterCommand("toggle_fullbright", {
    label = "@builder.panel.command.toggle_fullbright.label",
    glyph = "eye",
    hint = "@builder.panel.command.toggle_fullbright.hint",
    IsChecked = function()
        return EDITOR:IsCameraFullbright()
    end,
    Run = function()
        EDITOR:SetCameraFullbright(!EDITOR:IsCameraFullbright())
    end,
})

EDITOR:RegisterCommand("grid_smaller", {
    label = "@builder.panel.command.grid_smaller.label",
    glyph = "gridsmaller",
    shortcut = "[",
    hint = "@builder.panel.command.grid_smaller.hint",
    Run = function()
        EDITOR:StepGrid(-1)
    end,
})

EDITOR:RegisterCommand("grid_larger", {
    label = "@builder.panel.command.grid_larger.label",
    glyph = "gridlarger",
    shortcut = "]",
    hint = "@builder.panel.command.grid_larger.hint",
    Run = function()
        EDITOR:StepGrid(1)
    end,
})

EDITOR:RegisterCommand("frame_all", {
    label = "@builder.panel.command.frame_all.label",
    glyph = "frame",
    shortcut = "Ctrl+A",
    hint = "@builder.panel.command.frame_all.hint",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        EDITOR:FrameSelection("all")
    end,
})

EDITOR:RegisterCommand("frame_ortho", {
    label = "@builder.panel.command.frame_ortho.label",
    glyph = "frame",
    shortcut = "Ctrl+E",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        EDITOR:FrameSelection("ortho")
    end,
})

EDITOR:RegisterCommand("frame_camera", {
    label = "@builder.panel.command.frame_camera.label",
    glyph = "camera",
    shortcut = "Ctrl+Shift+E",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        EDITOR:FrameSelection("perspective")
    end,
})

EDITOR:RegisterCommand("maximize", {
    label = "@builder.panel.command.maximize.label",
    glyph = "maximize",
    shortcut = "Shift+Z",
    IsChecked = function()
        return IsValid(EDITOR.frame) and EDITOR.frame.grid.maximized != nil
    end,
    Run = function(frame)
        frame:MaximizeActiveView()
    end,
})

--- Returns the selected authored records.
---@return table
local function GetSelectedRecords()
    local records = {}

    for _, target in ipairs(EDITOR:GetTargets()) do
        records[#records + 1] = EDITOR:GetRecord(target.collection, target.id)
    end

    return records
end

EDITOR:RegisterCommand("hide_selection", {
    label = "@builder.panel.command.hide_selection.label",
    glyph = "eyeoff",
    shortcut = "H",
    hint = "@builder.panel.command.hide_selection.hint",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        local records = GetSelectedRecords()
        EDITOR:SetRecordsHidden(records, true)
        EDITOR:SetStatus(marauth.language:GetPlural("builder.panel.status.hid", #records))
    end,
})

EDITOR:RegisterCommand("hide_other_zones", {
    label = "@builder.panel.command.hide_other_zones.label",
    glyph = "zone",
    hint = "@builder.panel.command.hide_other_zones.hint",
    IsEnabled = function(context)
        return context.count > 0
    end,
    Run = function()
        local selected = {}
        local others = {}

        for _, record in ipairs(GetSelectedRecords()) do
            selected[record] = true
        end

        for _, record in ipairs(EDITOR:GetRecords()) do
            if ( record.collection == "zones" and !selected[record] ) then
                others[#others + 1] = record
            end
        end

        EDITOR:SetRecordsHidden(others, true)
        EDITOR:SetStatus(marauth.language:GetPlural("builder.panel.status.hid_zones", #others))
    end,
})

EDITOR:RegisterCommand("show_hidden", {
    label = "@builder.panel.command.show_hidden.label",
    glyph = "eye",
    shortcut = "Alt+H",
    hint = "@builder.panel.command.show_hidden.hint",
    IsEnabled = function()
        return next(EDITOR:GetHiddenRecords()) != nil
    end,
    Run = function()
        EDITOR:ShowAllHidden()
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.all_shown"))
    end,
})

local function DefineView(id, kind, label, shortcut)
    EDITOR:RegisterCommand(id, {
        label = label,
        glyph = kind == "perspective" and "camera" or "views",
        shortcut = shortcut,
        IsChecked = function()
            return IsValid(EDITOR.activeViewport) and EDITOR.activeViewport.kind == kind
        end,
        Run = function(frame)
            frame:ActivateView(kind)
        end,
    })
end

DefineView("view_top", "top", "@builder.panel.command.view_top.label", "F2")
DefineView("view_side", "side", "@builder.panel.command.view_side.label", "F3")
DefineView("view_front", "front", "@builder.panel.command.view_front.label", "F4")
DefineView("view_camera", "perspective", "@builder.panel.command.view_camera.label", "F5")

EDITOR:RegisterCommand("toggle_animations", {
    label = "@builder.panel.command.toggle_animations.label",
    glyph = "refresh",
    IsChecked = function()
        return EDITOR.panelUI.HasMotion()
    end,
    Run = function()
        marauth.option:Set("builder.editorAnimations", !EDITOR.panelUI.HasMotion())
    end,
})

EDITOR:RegisterCommand("apply_preview", {
    label = "@builder.panel.command.apply_preview.label",
    glyph = "apply",
    shortcut = "Enter",
    hint = "@builder.panel.command.apply_preview.hint",
    IsEnabled = function()
        return EDITOR.draft != nil and EDITOR.draft.bSubmitted != true
    end,
    Run = function()
        EDITOR:ApplyPreview()
    end,
})

EDITOR:RegisterCommand("cancel_preview", {
    label = "@builder.panel.command.cancel_preview.label",
    glyph = "cancel",
    shortcut = "Escape",
    hint = "@builder.panel.command.cancel_preview.hint",
    IsEnabled = function()
        return EDITOR.draft != nil
    end,
    Run = function()
        EDITOR:CancelDraft()
    end,
})

EDITOR:RegisterCommand("save_status", {
    label = "@builder.panel.command.save_status.label",
    glyph = "save",
    shortcut = "Ctrl+S",
    hint = "@builder.panel.command.save_status.hint",
    Run = function()
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.save_report", tostring(marauth.language:Translate(BUILDER.metadata.saveStatus) or marauth.language:Get("builder.panel.status.save_waiting"))))
    end,
})

EDITOR:RegisterCommand("refresh", {
    label = "@builder.panel.command.refresh.label",
    glyph = "refresh",
    hint = "@builder.panel.command.refresh.hint",
    Run = function()
        BUILDER:Request(true)
        EDITOR:SetStatus(marauth.language:Get("builder.panel.status.refreshing"))
    end,
})

EDITOR:RegisterCommand("close", {
    label = "@builder.panel.command.close.label",
    glyph = "cancel",
    hint = "@builder.panel.command.close.hint",
    Run = function()
        EDITOR:Close()
    end,
})

EDITOR:RegisterCommand("help", {
    label = "@builder.panel.command.help.label",
    glyph = "keys",
    shortcut = "F1",
    hint = "@builder.panel.command.help.hint",
    Run = function(frame)
        frame:OpenShortcutHelp()
    end,
})
