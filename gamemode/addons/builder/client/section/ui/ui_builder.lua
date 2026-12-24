--- The Build Mode section of the admin panel, laid out as a dashboard: whether you are building, the map's figures at a glance, the switches that change how you build, the tools and creative actions on the current selection, anything that failed to restore, the latest changes and the map's snapshots. Built from the shared menu kit so it reads as one more page of the menu; browsing the layout itself belongs to the World Editor.
---@realm client

local BUILDER = marauth.builder
local kit = marauth.kit

--- Most rows a dashboard list shows before pointing at the World Editor.
local LIST_LIMIT = 6

---@class marauth.builder.switch : marauth.kit.toggle
--- A kit toggle bound to state that lives elsewhere, such as the server's record of whether you are building. A click shows the new value at once and holds it briefly while the server answers, then the switch follows the real value again.
local SWITCH = {}

function SWITCH:Init()
    self.holdUntil = 0
end

--- Binds the switch to a getter for the real value and a setter that asks for a change.
---@realm client
---@param getValue fun(): boolean
---@param setValue fun(bValue: boolean)
function SWITCH:SetBinding(getValue, setValue)
    self.getValue = getValue
    self.setValue = setValue
    self:SetValue(getValue() == true, true)
end

function SWITCH:OnValueChanged(bValue)
    self.holdUntil = RealTime() + 1.5

    if ( isfunction(self.setValue) ) then
        self.setValue(bValue)
    end
end

function SWITCH:Think()
    if ( !isfunction(self.getValue) ) then return end

    local bReal = self.getValue() == true
    if ( bReal != self:GetValue() and RealTime() < self.holdUntil ) then return end

    self:SetValue(bReal, true)
end

vgui.Register("marauth.builder.switch", SWITCH, "marauth.kit.toggle")

---@class marauth.builder.stats : Panel
--- The dashboard's stat band: one caption and figure per cell, hairlines between them, wrapping evenly onto more lines when the page is narrow. Fed with `SetCells`.
local STATS = {}

function STATS:Init()
    self:SetMouseInputEnabled(false)
    self.cells = {}
end

--- Binds the cells, each `{ caption, value, accent? }`. The layout is solved again only when the number of cells changes.
---@realm client
---@param cells table
function STATS:SetCells(cells)
    for i = 1, #cells do
        cells[i].caption = kit.Spaced(cells[i].caption)
    end

    if ( #cells != #self.cells ) then
        self.layoutWide = nil
        self:InvalidateLayout()
    end

    self.cells = cells
end

--- How many cells go on one line at a width, spread evenly over as few lines as fit them.
---@realm client
---@param width number
---@return number perRow
function STATS:GetCellsPerRow(width)
    local count = math.max(#self.cells, 1)
    local fit = math.Clamp(math.floor(width / ScreenScale(56)), 2, count)
    local rows = math.ceil(count / fit)

    return math.ceil(count / rows)
end

function STATS:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.cellTall = ScreenScale(20)

    local rows = math.ceil(#self.cells / self:GetCellsPerRow(width))
    self:SetTall(math.ceil(rows * self.cellTall + ScreenScale(5)))
end

function STATS:Think()
    kit.ApplyReveal(self)
end

function STATS:Paint(width, height)
    if ( !self.cellTall ) then return end

    local perRow = self:GetCellsPerRow(width)
    local cellWide = width / perRow
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local rows = math.ceil(#self.cells / perRow)

    for i = 1, #self.cells do
        local cell = self.cells[i]
        local column = ( i - 1 ) % perRow
        local row = math.floor(( i - 1 ) / perRow)
        local x = math.floor(column * cellWide) + ( column > 0 and ScreenScale(5) or 0 )
        local y = row * self.cellTall + slide
        local maxWide = cellWide - ScreenScale(column > 0 and 8 or 4)

        if ( column > 0 ) then
            kit.RuleVertical(math.floor(column * cellWide), row * self.cellTall + ScreenScale(2), self.cellTall - ScreenScale(4), MARAUTH_COLOR_WHITE_10)
        end

        draw.SimpleText(kit.Ellipsize(cell.caption, "marauth.kit.meta", maxWide), "marauth.kit.meta", x, y + ScreenScale(3), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(kit.Ellipsize(cell.value, "marauth.kit.title", maxWide), "marauth.kit.title", x, y + ScreenScale(11.5), cell.accent or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    kit.Rule(0, math.floor(rows * self.cellTall + ScreenScale(2)), width, MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.builder.stats", STATS, "Panel")

---@class marauth.builder.list : EditablePanel
--- A short dashboard list rebuilt in place: rows dock into it at once, without the page's reveal cascade, and it sizes itself to them.
local LIST = {}

function LIST:Init()
    self.kitSettled = true
end

--- Rebuilds the rows only when the key describing them changed, so a sync that changes nothing shown leaves the list alone.
---@realm client
---@param key string
---@param build fun(list: Panel)
function LIST:Populate(key, build)
    if ( self.key == key ) then return end

    self.key = key
    self:Clear()
    build(self)
    self:InvalidateLayout()
end

function LIST:PerformLayout()
    local tall = 0

    for _, child in ipairs(self:GetChildren()) do
        if ( child:IsVisible() ) then
            tall = math.max(tall, child:GetY() + child:GetTall())
        end
    end

    if ( self:GetTall() != tall ) then
        self:SetTall(tall)
    end
end

vgui.Register("marauth.builder.list", LIST, "EditablePanel")

---@class marauth.builder.section : EditablePanel
local PANEL = {}

function PANEL:Init()
    self.page = self:Add("marauth.kit.page")
    self.page:Dock(FILL)

    self:BuildStatus()
    self:BuildModes()
    self:BuildTools()
    self:BuildSelection()
    self:BuildAttention()
    self:BuildHistory()
    self:BuildSnapshots()

    self.hookID = "marauth.builder.section." .. tostring(self)

    hook.Add("OnBuilderSessionUpdated", self.hookID, function()
        if ( IsValid(self) ) then self:RefreshAll() end
    end)

    hook.Add("OnBuilderStateUpdated", self.hookID, function()
        if ( IsValid(self) ) then self:RefreshAll() end
    end)

    hook.Add("OnBuilderSelectionUpdated", self.hookID, function()
        if ( IsValid(self) ) then self:RefreshAll() end
    end)

    hook.Add("OnBuilderPreviewUpdated", self.hookID, function()
        if ( IsValid(self) ) then self:RefreshPreview() end
    end)

    self:RefreshAll()
    BUILDER:Request()
end

--- Removes event listeners when the section closes.
---@realm client
function PANEL:OnRemove()
    hook.Remove("OnBuilderSessionUpdated", self.hookID)
    hook.Remove("OnBuilderStateUpdated", self.hookID)
    hook.Remove("OnBuilderSelectionUpdated", self.hookID)
    hook.Remove("OnBuilderPreviewUpdated", self.hookID)
end

--- Docks the state header and the stat band beneath it.
---@realm client
function PANEL:BuildStatus()
    self.status = self.page:Add("marauth.admin.status")
    self.status:Dock(TOP)
    self.status:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))
    kit.Stamp(self.page, self.status)

    self.stats = self.page:Add("marauth.builder.stats")
    self.stats:Dock(TOP)
    self.stats:DockMargin(0, 0, 0, ScreenScale(4))
    kit.Stamp(self.page, self.stats)
end

--- Docks the switches: building itself, safety, and the two local display options.
---@realm client
function PANEL:BuildModes()
    self.page:Section(marauth.language:Get("builder.client.section.mode"))

    self:AddSwitch(marauth.language:Get("builder.client.mode.build"), marauth.language:Get("builder.client.mode.build_help"), function()
        return BUILDER:GetState(LocalPlayer()).enabled == true
    end, function(bEnabled)
        BUILDER:SendAction("mode", { enabled = bEnabled })
    end)

    self:AddSwitch(marauth.language:Get("builder.client.mode.safety"), marauth.language:Get("builder.client.mode.safety_help"), function()
        return BUILDER:GetState(LocalPlayer()).safety == true
    end, function(bEnabled)
        BUILDER:SendAction("safety", { enabled = bEnabled })
    end)

    self:AddOptionSwitch(marauth.language:Get("builder.client.option.entity_outlines"), marauth.language:Get("builder.client.shown_client_only"), "builder.outlines")
    self:AddOptionSwitch(marauth.language:Get("builder.client.option.zone_geometry"), marauth.language:Get("builder.client.shown_client_only"), "builder.zones")
end

--- Docks a row with a switch at its end; clicking anywhere on the row flips it.
---@realm client
---@param title string
---@param description string
---@param getValue fun(): boolean
---@param setValue fun(bValue: boolean)
---@return Panel switch
function PANEL:AddSwitch(title, description, getValue, setValue)
    local row = self.page:Row(title, description)
    local switch = row:AddTrailing(vgui.Create("marauth.builder.switch"))
    switch:SetBinding(getValue, setValue)

    row:SetClickable(true)

    row.DoClick = function()
        switch:DoClick()
    end

    return switch
end

--- Docks a switch for a local display option.
---@realm client
---@param title string
---@param description string
---@param option string Option key.
---@return Panel switch
function PANEL:AddOptionSwitch(title, description, option)
    return self:AddSwitch(title, description, function()
        return marauth.option:Get(option, true)
    end, function(bEnabled)
        marauth.option:Set(option, bEnabled)
    end)
end

--- Docks the editors and map-wide tools.
---@realm client
function PANEL:BuildTools()
    self.page:Section(marauth.language:Get("builder.client.section.tools"))
    self.page:Body(marauth.language:Get("builder.client.tools.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local actions = self.page:Actions()

    kit.Action(actions, marauth.language:Get("builder.client.tools.world_editor"), function()
        if ( BUILDER.editor and BUILDER.editor.Open ) then
            BUILDER.editor:Open()
        end
    end, { bPrimary = true })

    kit.Action(actions, marauth.language:Get("builder.client.tools.zone_editor"), function()
        self:OpenZones()
    end)

    if ( LocalPlayer():HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) ) then
        kit.Action(actions, marauth.language:Get("builder.client.tools.add_spawn"), function()
            BUILDER:OpenSpawnMenu()
        end)
    end

    kit.Action(actions, marauth.language:Get("builder.client.refresh"), function()
        BUILDER:Request()
    end)
end

--- Docks the creative actions on the current selection, and the commit controls for a draft operation.
---@realm client
function PANEL:BuildSelection()
    self.selectionSection = self.page:Section(marauth.language:Get("builder.client.section.selection"))
    self.page:Body(marauth.language:Get("builder.client.selection.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local actions = self.page:Actions()

    kit.Action(actions, marauth.language:Get("builder.client.selection.actions"), function()
        BUILDER:OpenActionMenu()
    end)

    kit.Action(actions, marauth.language:Get("builder.client.selection.clear"), function()
        BUILDER:ClearSelection()
    end)

    kit.Action(actions, marauth.language:Get("builder.client.redo"), function()
        BUILDER:SendAction("redo")
    end)

    self.previewHost = self.page:Actions()

    kit.Action(self.previewHost, marauth.language:Get("builder.client.preview.apply"), function()
        BUILDER:CommitPreview()
    end, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })

    kit.Action(self.previewHost, marauth.language:Get("builder.client.preview.cancel"), function()
        BUILDER:ClearPreview()
    end)
end

--- Docks the list of saved objects that failed to restore, shown only while there are any.
---@realm client
function PANEL:BuildAttention()
    self.attentionSection = self.page:Section(marauth.language:Get("builder.client.section.attention"), { index = false })

    self.attentionList = self.page:Add("marauth.builder.list")
    self.attentionList:Dock(TOP)
    self.attentionList:DockMargin(0, 0, 0, ScreenScale(4))
end

--- Docks the latest changes to the layout, each restorable.
---@realm client
function PANEL:BuildHistory()
    self.historySection = self.page:Section(marauth.language:Get("builder.client.section.history"))

    self.historyList = self.page:Add("marauth.builder.list")
    self.historyList:Dock(TOP)
    self.historyList:DockMargin(0, 0, 0, ScreenScale(4))
end

--- Docks the snapshot name field and the map's saved snapshots, each restorable.
---@realm client
function PANEL:BuildSnapshots()
    self.snapshotSection = self.page:Section(marauth.language:Get("builder.client.section.snapshots"))

    local host = self.page:Add("EditablePanel")
    host:Dock(TOP)
    host:DockMargin(0, 0, 0, ScreenScale(3))
    host:SetTall(ScreenScale(11))
    kit.KeepDockOrder(host)

    local save = kit.Action(host, marauth.language:Get("builder.client.snapshot.save"), function()
        self:SaveSnapshot()
    end)

    save:Dock(RIGHT)
    save:DockMargin(ScreenScale(3), 0, 0, 0)

    self.nameEntry = host:Add("DTextEntry")
    self.nameEntry:Dock(FILL)
    kit.StyleEntry(self.nameEntry, marauth.language:Get("builder.client.snapshot.name"))

    self.nameEntry.OnEnter = function()
        self:SaveSnapshot()
    end

    self.snapshotList = self.page:Add("marauth.builder.list")
    self.snapshotList:Dock(TOP)
end

--- Opens the zone editor supplied by the zone addon.
---@realm client
function PANEL:OpenZones()
    if ( !BUILDER:IsBuilding(LocalPlayer()) ) then
        marauth.notifications:Add(marauth.language:Get("builder.client.enter_build_zones"), 5, MARAUTH_TYPE_ERROR)
        return
    end

    if ( marauth.zone and marauth.zone.editor and isfunction(marauth.zone.editor.Open) ) then
        marauth.zone.editor:Open()
    end
end

--- Saves the layout as a named snapshot.
---@realm client
function PANEL:SaveSnapshot()
    local name = string.Trim(self.nameEntry:GetValue() or "")
    if ( name == "" ) then return end

    BUILDER:SendAction("snapshot_save", { name = name })
    self.nameEntry:SetText("")
end

--- Counts the saved layout for the stat band, and collects the records that failed to restore.
---@realm client
---@return table counts
---@return table failed
function PANEL:CountLayout()
    local counts = { objects = 0, zones = 0, protected = 0 }
    local failed = {}
    local mirror = BUILDER:GetMirror()

    for i = 1, #mirror do
        local record = mirror[i]

        if ( record.kind == "zone" ) then
            counts.zones = counts.zones + 1
        else
            counts.objects = counts.objects + 1
        end

        if ( record.protected ) then
            counts.protected = counts.protected + 1
        end

        if ( record.error ) then
            failed[#failed + 1] = record
        end
    end

    return counts, failed
end

--- Refreshes the state header, stat band, selection, preview controls and lists in place.
---@realm client
function PANEL:RefreshAll()
    local state = BUILDER:GetState(LocalPlayer())
    local status = marauth.language:Translate(BUILDER.metadata.saveStatus)
    if ( !isstring(status) ) then
        status = ""
    end

    local bBuilding = state.enabled == true
    local summary = marauth.language:Get("builder.client.summary", game.GetMap(), BUILDER:GetLibraryName("layers", state.layer)) .. ( status != "" and ( "  ·  " .. status ) or "" )

    self.status:SetInfo(bBuilding and marauth.language:Get("builder.client.state.building") or marauth.language:Get("builder.client.state.not_building"), bBuilding and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE, bBuilding and marauth.language:Get("builder.client.state.building_help") or marauth.language:Get("builder.client.state.not_building_help"), summary)

    local counts, failed = self:CountLayout()
    local layers = BUILDER:GetLayers()
    local activeLayers = 0

    for i = 1, #layers do
        if ( layers[i].enabled != false ) then
            activeLayers = activeLayers + 1
        end
    end

    local selected = #BUILDER:GetSelected()

    self.stats:SetCells({
        { caption = marauth.language:Get("builder.client.stat.objects"), value = string.Comma(counts.objects) },
        { caption = marauth.language:Get("builder.client.stat.zones"), value = string.Comma(counts.zones) },
        { caption = marauth.language:Get("builder.client.stat.layers_on"), value = activeLayers .. " / " .. #layers },
        { caption = marauth.language:Get("builder.client.stat.prefabs"), value = string.Comma(#( BUILDER.metadata.prefabs or {} )) },
        { caption = marauth.language:Get("builder.client.stat.protected"), value = string.Comma(counts.protected) },
        { caption = marauth.language:Get("builder.client.stat.selected"), value = string.Comma(selected), accent = selected > 0 and MARAUTH_COLOR_SUCCESS or nil },
    })

    self.selectionSection:SetTrailing(marauth.language:Get("builder.client.selected_count", selected))

    self:RefreshPreview()
    self:RefreshAttention(failed)
    self:RefreshHistory()
    self:RefreshSnapshots()
    self.page:InvalidateLayout()
end

--- Shows the preview commit controls only while a draft operation exists.
---@realm client
function PANEL:RefreshPreview()
    self.previewHost:SetVisible(BUILDER.preview != nil)
    self.page:InvalidateLayout()
end

--- Lists the saved objects that failed to restore, and hides the section when there are none.
---@realm client
---@param failed table
function PANEL:RefreshAttention(failed)
    local bAny = #failed > 0
    local shown = math.min(#failed, LIST_LIMIT)

    self.attentionSection:SetVisible(bAny)
    self.attentionList:SetVisible(bAny)
    self.attentionSection:SetTrailing(marauth.language:GetPlural("builder.client.objects_count", #failed))

    local keys = {}
    for i = 1, shown do
        keys[i] = tostring(failed[i].id) .. ":" .. tostring(failed[i].error)
    end

    self.attentionList:Populate(table.concat(keys, "|") .. "#" .. #failed, function(list)
        for i = 1, shown do
            local record = failed[i]

            local row = kit.Row(list, marauth.language:Translate(record.name) or record.class or tostring(record.id), marauth.language:Get("builder.client.restore_error", tostring(record.error)), {
                accent = MARAUTH_COLOR_ERROR,
                meta = marauth.language:Get("builder.client.go_to"),
                onClick = function()
                    BUILDER:SendAction("goto", { id = record.id })
                end,
            })

            kit.Tip(row, marauth.language:Get("builder.client.go_to_object"), marauth.language:Get("builder.client.go_to_object_help"))
        end

        if ( #failed > shown ) then
            kit.Body(list, marauth.language:Get("builder.client.more_in_editor", #failed - shown), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        end
    end)
end

--- Lists the newest changes to the layout, newest first; clicking one offers to restore the state before it.
---@realm client
function PANEL:RefreshHistory()
    local history = BUILDER.metadata.history or {}
    local shown = {}

    for i = #history, math.max(#history - LIST_LIMIT + 1, 1), -1 do
        shown[#shown + 1] = history[i]
    end

    self.historySection:SetTrailing(marauth.language:Get("builder.client.latest_count", #shown))

    local keys = {}
    for i = 1, #shown do
        keys[i] = tostring(shown[i].id)
    end

    self.historyList:Populate(table.concat(keys, "|"), function(list)
        if ( #shown < 1 ) then
            kit.Body(list, marauth.language:Get("builder.client.history.empty"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
            return
        end

        for i = 1, #shown do
            local entry = shown[i]
            local actor = tostring(entry.actorName or entry.creatorName or entry.name or entry.actor or entry.owner or marauth.language:Get("builder.client.shared_owner"))
            local detail = actor .. ( isnumber(entry.count) and ( "  ·  " .. marauth.language:GetPlural("builder.client.edit_count", entry.count) ) or "" )

            kit.Row(list, entry.label or entry.action or tostring(entry.id), detail, {
                meta = kit.RelativeTime(tonumber(entry.time) or os.time()),
                onClick = function()
                    kit.Confirm(marauth.language:Get("builder.client.history.restore_title"), marauth.language:Get("builder.client.history.restore_body"), marauth.language:Get("builder.client.restore"), MARAUTH_COLOR_WARNING, function()
                        BUILDER:SendAction("history_restore", { id = entry.id })
                    end)
                end,
            })
        end
    end)
end

--- Lists the map's snapshots, newest first; clicking one offers to restore it.
---@realm client
function PANEL:RefreshSnapshots()
    local snapshots = table.Copy(BUILDER.metadata.snapshots or {})
    local shown = math.min(#snapshots, LIST_LIMIT)

    table.sort(snapshots, function(a, b)
        return ( tonumber(a.time) or 0 ) > ( tonumber(b.time) or 0 )
    end)

    self.snapshotSection:SetTrailing(marauth.language:Get("builder.client.saved_count", #snapshots))

    local keys = {}
    for i = 1, shown do
        keys[i] = tostring(snapshots[i].name) .. ":" .. tostring(snapshots[i].time)
    end

    self.snapshotList:Populate(table.concat(keys, "|") .. "#" .. #snapshots, function(list)
        if ( #snapshots < 1 ) then
            kit.Body(list, marauth.language:Get("builder.client.snapshots.empty"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
            return
        end

        for i = 1, shown do
            local snapshot = snapshots[i]

            kit.Row(list, tostring(snapshot.name), marauth.language:GetPlural("builder.client.objects_count", snapshot.count or 0), {
                meta = kit.RelativeTime(tonumber(snapshot.time) or os.time()),
                onClick = function()
                    kit.Confirm(marauth.language:Get("builder.client.snapshot.restore_title"), marauth.language:Get("builder.client.snapshot.restore_body", tostring(snapshot.name)), marauth.language:Get("builder.client.restore"), MARAUTH_COLOR_WARNING, function()
                        BUILDER:SendAction("snapshot_restore", { name = snapshot.name })
                    end)
                end,
            })
        end

        if ( #snapshots > shown ) then
            kit.Body(list, marauth.language:Get("builder.client.older_snapshots", #snapshots - shown), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        end
    end)
end

vgui.Register("marauth.builder.section", PANEL, "EditablePanel")
