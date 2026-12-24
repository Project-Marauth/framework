--- Right-side property inspector. Renders the edit fields appropriate to whatever the editor has selected: the cutscene root, a camera keyframe, an overlay clip, a fade keyframe, or a sound trigger. All edits mutate the live cutscene table in place; the editor frame's `Save` button is the commit point.

local PANEL = {}

local LABEL_WIDTH = 100
local ROW_HEIGHT = 20

function PANEL:Init()
    self:DockPadding(6, 6, 6, 6)

    self.title = vgui.Create("marauth.text", self)
    self.title:Dock(TOP)
    self.title:DockMargin(0, 0, 0, 4)
    self.title:SetFont("marauth.director.title")
    self.title:SetTextColor(MARAUTH_COLOR_WHITE)
    self.title:SetText(marauth.language:Get("director.inspector.title"))
    self.title:SetTall(20)

    self.scroll = vgui.Create("DScrollPanel", self)
    self.scroll:Dock(FILL)

    self.body = self.scroll
end

--- Removes every row currently in the inspector body.
---@realm client
function PANEL:Clear()
    self.body:Clear()
end

--- Creates a labelled row container in the inspector body and auto-sizes its height to its children.
---@realm client
---@param label? string Optional left-hand label text.
---@return Panel row The created row panel.
function PANEL:AddRow(label)
    local row = vgui.Create("DPanel", self.body)
    row:Dock(TOP)
    row:SetTall(ROW_HEIGHT)
    row.Paint = function() end

    if ( label and label != "" ) then
        local lbl = vgui.Create("marauth.text", row)
        lbl:Dock(LEFT)
        lbl:SetFont("marauth.director.body")
        lbl:SetTextColor(MARAUTH_COLOR_WHITE)
        lbl:SetText(label)
        lbl:SetWide(LABEL_WIDTH)
    end

    timer.Simple(0, function()
        local height = 0
        for _, child in ipairs(row:GetChildren()) do
            height = math.max(height, child:GetTall())
        end

        row:SetTall(height + 4)
    end)

    return row
end

--- Adds a single-line text field row that reports its value through `onChange` on enter or focus loss.
---@realm client
---@param label string Row label.
---@param value any Initial value (coerced to string).
---@param onChange fun(value:string) Called with the new text.
---@return Panel entry The DTextEntry.
function PANEL:AddTextEntry(label, value, onChange)
    local row = self:AddRow(label)
    local entry = vgui.Create("DTextEntry", row)
    entry:Dock(FILL)
    entry:SetText(tostring(value or ""))
    entry.OnEnter = function() entry:OnLoseFocus() end
    entry.OnLoseFocus = function() onChange(entry:GetValue()) end

    return entry
end

--- Adds a numeric text field row; `onChange` only fires when the entry parses as a number.
---@realm client
---@param label string Row label.
---@param value? number Initial value (defaults to 0).
---@param onChange fun(value:number) Called with the parsed number.
---@return Panel entry The DTextEntry.
function PANEL:AddNumberEntry(label, value, onChange)
    local row = self:AddRow(label)
    local entry = vgui.Create("DTextEntry", row)
    entry:Dock(FILL)
    entry:SetNumeric(true)
    entry:SetText(tostring(value or 0))
    entry.OnEnter = function() entry:OnLoseFocus() end

    entry.OnLoseFocus = function()
        local n = tonumber(entry:GetValue())
        if ( n != nil ) then onChange(n) end
    end

    return entry
end

--- Adds a three-field (x/y/z) vector editor row; `onChange` receives the rebuilt Vector after any axis edits.
---@realm client
---@param label string Row label.
---@param value? Vector Initial vector (defaults to the zero vector).
---@param onChange fun(value:Vector) Called with the updated vector.
---@return Panel row The row panel.
function PANEL:AddVectorEntry(label, value, onChange)
    local row = self:AddRow(label)

    local function makeAxis(initial, axis)
        local e = vgui.Create("DTextEntry", row)
        e:Dock(LEFT)
        e:SetWide(60)
        e:DockMargin(0, 0, 4, 0)
        e:SetNumeric(true)
        e:SetText(string.format("%.2f", initial or 0))
        e.OnEnter = function() e:OnLoseFocus() end

        e.OnLoseFocus = function()
            local n = tonumber(e:GetValue())
            if ( n == nil ) then return end

            local v = value and Vector(value.x, value.y, value.z) or Vector(0, 0, 0)
            v[axis] = n
            value = v
            onChange(v)
        end

        return e
    end

    local v = isvector(value) and value or Vector(0, 0, 0)
    makeAxis(v.x, "x")
    makeAxis(v.y, "y")
    makeAxis(v.z, "z")
    row:SetTall(24)

    return row
end

--- Adds a three-field (p/y/r) angle editor row; `onChange` receives the rebuilt Angle after any axis edits.
---@realm client
---@param label string Row label.
---@param value? Angle Initial angle (defaults to the zero angle).
---@param onChange fun(value:Angle) Called with the updated angle.
---@return Panel row The row panel.
function PANEL:AddAngleEntry(label, value, onChange)
    local row = self:AddRow(label)

    local function makeAxis(initial, axis)
        local e = vgui.Create("DTextEntry", row)
        e:Dock(LEFT)
        e:SetWide(60)
        e:DockMargin(0, 0, 4, 0)
        e:SetNumeric(true)
        e:SetText(string.format("%.2f", initial or 0))
        e.OnEnter = function() e:OnLoseFocus() end

        e.OnLoseFocus = function()
            local n = tonumber(e:GetValue())
            if ( n == nil ) then return end

            local a = value and Angle(value.p, value.y, value.r) or Angle(0, 0, 0)
            a[axis] = n
            value = a
            onChange(a)
        end

        return e
    end

    local a = isangle(value) and value or Angle(0, 0, 0)
    makeAxis(a.p, "p")
    makeAxis(a.y, "y")
    makeAxis(a.r, "r")

    return row
end

--- Adds a checkbox row.
---@realm client
---@param label string Row label.
---@param value boolean Initial checked state.
---@param onChange fun(checked:boolean) Called with the new checked state.
---@return Panel cb The DCheckBox.
function PANEL:AddCheckbox(label, value, onChange)
    local row = self:AddRow(label)
    local cb = vgui.Create("DCheckBox", row)
    cb:Dock(LEFT)
    cb:DockMargin(0, 4, 0, 4)
    cb:SetWide(16)
    cb:SetChecked(value == true)
    cb.OnChange = function(_, bChecked) onChange(bChecked) end

    return cb
end

--- Adds a dropdown row, pre-selecting the option matching `value` if present.
---@realm client
---@param label string Row label.
---@param options table List of option strings.
---@param value any Currently selected option.
---@param onChange fun(option:string) Called with the chosen option.
---@return Panel combo The DComboBox.
function PANEL:AddDropdown(label, options, value, onChange)
    local row = self:AddRow(label)
    local combo = vgui.Create("DComboBox", row)
    combo:Dock(FILL)
    combo:SetSortItems(false)

    local selectedIdx = nil
    for i, opt in ipairs(options) do
        combo:AddChoice(opt)
        if ( opt == value ) then selectedIdx = i end
    end

    if ( selectedIdx ) then combo:ChooseOptionID(selectedIdx) end

    combo.OnSelect = function(_, _, opt) onChange(opt) end

    return combo
end

--- Adds a full-width button row.
---@realm client
---@param label string Button text.
---@param onClick fun() Click handler.
---@return Panel btn The button panel.
function PANEL:AddButton(label, onClick)
    local row = self:AddRow("")
    local btn = vgui.Create("marauth.button.general", row)
    btn:Dock(FILL)
    btn:SetContentXPadding(2)
    btn:SetContentYPadding(2)
    btn:SetFont("marauth.director.body")
    btn:SetTextColor(MARAUTH_COLOR_WHITE)
    btn:SetText(label)
    btn.DoClick = onClick

    return btn
end

--- Adds a section header label to the inspector body.
---@realm client
---@param label? string Header text.
function PANEL:AddSeparator(label)
    local lbl = vgui.Create("marauth.text", self.body)
    lbl:Dock(TOP)
    lbl:DockMargin(0, 8, 0, 4)
    lbl:SetFont("marauth.director.title")
    lbl:SetTextColor(MARAUTH_COLOR_WHITE)
    lbl:SetText(label or "")
    lbl:SetTall(20)
end

-- Selection rendering --------------------------------------------------------

--- Clears and rebuilds the inspector to match the current selection (root, camera, overlay, fade, or sound).
---@realm client
---@param cutscene table|nil The loaded cutscene, or nil when none is loaded.
---@param selection table|nil Selection descriptor with `kind` and (for track entries) `index`.
function PANEL:SetSelection(cutscene, selection)
    self:Clear()

    if ( !istable(cutscene) ) then
        local lbl = vgui.Create("marauth.text", self.body)
        lbl:Dock(TOP)
        lbl:SetFont("marauth.director.body")
        lbl:SetTextColor(MARAUTH_COLOR_WHITE)
        lbl:SetText(marauth.language:Get("director.inspector.empty"))
        lbl:SetTall(20)
        return
    end

    if ( !istable(selection) or selection.kind == "root" ) then
        self:RenderRoot(cutscene)
    elseif ( selection.kind == "camera" ) then
        self:RenderCameraKeyframe(cutscene, selection.index)
    elseif ( selection.kind == "overlay" ) then
        self:RenderOverlayClip(cutscene, selection.index)
    elseif ( selection.kind == "fade" ) then
        self:RenderFadeKeyframe(cutscene, selection.index)
    elseif ( selection.kind == "sound" ) then
        self:RenderSoundTrigger(cutscene, selection.index)
    end
end

--- Returns the timeline's current scrub time, falling back to 0 when the editor or timeline isn't around. New entries spawn here.
---@realm client
---@return number time The scrub time in seconds.
local function scrubTime()
    local editor = marauth.director.editor
    if ( IsValid(editor) and IsValid(editor.timeline) ) then
        return editor.timeline.scrub or 0
    end

    return 0
end

--- Appends `entry` to the named track, sorts, recomputes duration, and selects the newly added entry so the user can edit it immediately.
---@realm client
---@param cutscene table The cutscene being edited.
---@param trackKey string Track table key (e.g. "camera", "overlays").
---@param kind string Selection kind to emit for the new entry.
---@param entry table The track entry to append.
local function addAndSelect(cutscene, trackKey, kind, entry)
    local track = cutscene.tracks[trackKey]
    track[#track + 1] = entry

    marauth.director:SortTracks(cutscene)
    marauth.director:ComputeDuration(cutscene)

    local newIndex = 1
    for i, e in ipairs(track) do
        if ( e == entry ) then newIndex = i; break end
    end

    hook.Run("DirectorEditorCutsceneMutated")
    hook.Run("DirectorEditorSelected", { kind = kind, index = newIndex })
end

--- Renders the cutscene root fields (name, flags) and the "add to track" buttons.
---@realm client
---@param cutscene table The cutscene being edited.
function PANEL:RenderRoot(cutscene)
    self:AddSeparator(marauth.language:Get("director.inspector.section.cutscene"))

    self:AddTextEntry(marauth.language:Get("director.inspector.field.name"),        cutscene.name,        function(v) cutscene.name = v end)
    self:AddTextEntry(marauth.language:Get("director.inspector.field.description"), cutscene.description, function(v) cutscene.description = v end)

    self:AddTextEntry(marauth.language:Get("director.inspector.field.map"),   cutscene.map or "",   function(v)
        cutscene.map = ( v != "" ) and v or nil
    end)

    self:AddCheckbox(marauth.language:Get("director.inspector.field.skippable"), cutscene.skippable != false, function(v) cutscene.skippable = v end)
    self:AddCheckbox(marauth.language:Get("director.inspector.field.hidehud"),  cutscene.bHideHUD  != false, function(v) cutscene.bHideHUD = v end)
    self:AddCheckbox(marauth.language:Get("director.inspector.field.freeze"),    cutscene.bFreeze   != false, function(v) cutscene.bFreeze = v end)

    self:AddSeparator(marauth.language:Get("director.inspector.section.add"))

    self:AddButton(marauth.language:Get("director.inspector.action.camera"), function()
        local pos, ang, fov = marauth.director:CaptureFromView()
        addAndSelect(cutscene, "camera", "camera", {
            time = scrubTime(),
            pos = pos, ang = ang, fov = fov,
            easeOut = MARAUTH_DIRECTOR_DEFAULT_EASE,
        })
    end)

    self:AddButton(marauth.language:Get("director.inspector.action.letterbox"), function()
        addAndSelect(cutscene, "overlays", "overlay", {
            time = scrubTime(),
            duration = 2,
            type = "letterbox",
            top = 0.15, bottom = 0.15,
            fadeIn = 0.5, fadeOut = 0.5,
            nodes = {},
        })
    end)

    self:AddButton(marauth.language:Get("director.inspector.action.fade"), function()
        addAndSelect(cutscene, "fades", "fade", {
            time = scrubTime(),
            color = Color(0, 0, 0, 0),
        })
    end)

    self:AddButton(marauth.language:Get("director.inspector.action.sound"), function()
        addAndSelect(cutscene, "sounds", "sound", {
            time = scrubTime(),
            path = "ambient/atmosphere/cave_hit1.wav",
            volume = 1, level = 75,
        })
    end)
end

--- Renders the editor fields for one camera keyframe.
---@realm client
---@param cutscene table The cutscene being edited.
---@param index number Index into the camera track.
function PANEL:RenderCameraKeyframe(cutscene, index)
    local k = cutscene.tracks.camera[index]
    if ( !istable(k) ) then return end

    self:AddSeparator(marauth.language:Get("director.inspector.section.camera", index))

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.time"), k.time, function(v)
        k.time = math.max(0, v)
        marauth.director:SortTracks(cutscene)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
    end)

    self:AddVectorEntry(marauth.language:Get("director.inspector.field.position"), k.pos, function(v) k.pos = v end)
    self:AddAngleEntry(marauth.language:Get("director.inspector.field.angles"),    k.ang, function(v) k.ang = v end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.fov"), k.fov or MARAUTH_DIRECTOR_DEFAULT_FOV, function(v) k.fov = math.Clamp(v, 1, 179) end)

    self:AddDropdown(marauth.language:Get("director.inspector.field.easeout"), marauth.director:GetEasingNames(), k.easeOut or MARAUTH_DIRECTOR_DEFAULT_EASE,
        function(v) k.easeOut = v end)

    self:AddButton(marauth.language:Get("director.inspector.action.capture"), function()
        local pos, ang, fov = marauth.director:CaptureFromView()
        k.pos = pos
        k.ang = ang
        k.fov = fov
        hook.Run("DirectorEditorCutsceneMutated")
        self:SetSelection(cutscene, { kind = "camera", index = index })
    end)

    self:AddButton(marauth.language:Get("director.inspector.action.frame"), function()
        marauth.director.editor.armedKeyframe = { kind = "camera", index = index }
        marauth.director:ArmCapture()
    end)

    self:AddButton(marauth.language:Get("director.inspector.action.deletekeyframe"), function()
        table.remove(cutscene.tracks.camera, index)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
        hook.Run("DirectorEditorSelectionCleared")
    end)
end

--- Renders the editor fields for one overlay clip, including type-specific letterbox or text controls.
---@realm client
---@param cutscene table The cutscene being edited.
---@param index number Index into the overlays track.
function PANEL:RenderOverlayClip(cutscene, index)
    local o = cutscene.tracks.overlays[index]
    if ( !istable(o) ) then return end

    self:AddSeparator(marauth.language:Get("director.inspector.section.overlay", index))

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.time"),     o.time,     function(v) o.time = math.max(0, v); marauth.director:SortTracks(cutscene); marauth.director:ComputeDuration(cutscene); hook.Run("DirectorEditorCutsceneMutated") end)
    self:AddNumberEntry(marauth.language:Get("director.common.duration"), o.duration, function(v) o.duration = math.max(0.1, v); marauth.director:ComputeDuration(cutscene); hook.Run("DirectorEditorCutsceneMutated") end)
    self:AddDropdown(marauth.language:Get("director.inspector.field.type"), { "letterbox", "text" }, o.type or "letterbox", function(v) o.type = v end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.fadein"),  o.fadeIn  or 0, function(v) o.fadeIn  = math.max(0, v) end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.fadeout"), o.fadeOut or 0, function(v) o.fadeOut = math.max(0, v) end)

    if ( o.type == "letterbox" ) then
        self:AddNumberEntry(marauth.language:Get("director.inspector.field.top"),    o.top    or 0.15, function(v) o.top    = math.Clamp(v, 0, 0.5) end)
        self:AddNumberEntry(marauth.language:Get("director.inspector.field.bottom"), o.bottom or 0.15, function(v) o.bottom = math.Clamp(v, 0, 0.5) end)

        self:AddSeparator(marauth.language:Get("director.inspector.section.nodes"))

        o.nodes = o.nodes or {}
        for nodeIndex, node in ipairs(o.nodes) do
            self:RenderNodeBlock(o, nodeIndex, node)
        end

        self:AddButton(marauth.language:Get("director.inspector.action.node"), function()
            o.nodes[#o.nodes + 1] = {
                content = "...",
                style = "text",
                pos = { 0.05, 0.925 },
                alignX = TEXT_ALIGN_LEFT, alignY = TEXT_ALIGN_CENTER,
                font = "marauth.director.subtitle",
            }
            hook.Run("DirectorEditorCutsceneMutated")
            self:SetSelection(cutscene, { kind = "overlay", index = index })
        end)
    elseif ( o.type == "text" ) then
        self:AddTextEntry(marauth.language:Get("director.inspector.field.content"), o.content, function(v) o.content = v end)

        self:AddNumberEntry(marauth.language:Get("director.inspector.field.x"), ( o.pos and o.pos[1] ) or 0.5, function(v)
            o.pos = o.pos or {}
            o.pos[1] = math.Clamp(v, 0, 1)
        end)

        self:AddNumberEntry(marauth.language:Get("director.inspector.field.y"), ( o.pos and o.pos[2] ) or 0.5, function(v)
            o.pos = o.pos or {}
            o.pos[2] = math.Clamp(v, 0, 1)
        end)
    end

    self:AddButton(marauth.language:Get("director.inspector.action.deleteoverlay"), function()
        table.remove(cutscene.tracks.overlays, index)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
        hook.Run("DirectorEditorSelectionCleared")
    end)
end

--- Renders the editor fields for one letterbox text node within an overlay clip.
---@realm client
---@param overlay table The owning overlay clip.
---@param nodeIndex number Index into the overlay's `nodes` list.
---@param node table The text node table.
function PANEL:RenderNodeBlock(overlay, nodeIndex, node)
    self:AddSeparator(marauth.language:Get("director.inspector.section.node", nodeIndex))
    self:AddTextEntry(marauth.language:Get("director.inspector.field.content"), node.content, function(v) node.content = v end)
    self:AddDropdown(marauth.language:Get("director.inspector.field.style"), { "text", "typewriter" }, node.style or "text", function(v) node.style = v end)

    if ( node.style == "typewriter" ) then
        self:AddNumberEntry(marauth.language:Get("director.inspector.field.speed"), node.speed or 0.05, function(v) node.speed = math.max(0.01, v) end)
        self:AddNumberEntry(marauth.language:Get("director.inspector.field.delay"),      node.delay or 0,    function(v) node.delay = math.max(0, v) end)
    end

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.x"), ( node.pos and node.pos[1] ) or 0.5, function(v)
        node.pos = node.pos or {}
        node.pos[1] = math.Clamp(v, 0, 1)
    end)

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.y"), ( node.pos and node.pos[2] ) or 0.5, function(v)
        node.pos = node.pos or {}
        node.pos[2] = math.Clamp(v, 0, 1)
    end)

    local alignNames = { "TEXT_ALIGN_LEFT", "TEXT_ALIGN_CENTER", "TEXT_ALIGN_RIGHT" }
    local alignVals  = { TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT }

    local function pickAlign(current)
        for i, v in ipairs(alignVals) do
            if ( v == current ) then return alignNames[i] end
        end

        return alignNames[2]
    end

    local function applyAlign(name)
        for i, v in ipairs(alignNames) do
            if ( v == name ) then return alignVals[i] end
        end

        return TEXT_ALIGN_CENTER
    end

    self:AddDropdown(marauth.language:Get("director.inspector.field.alignx"), alignNames, pickAlign(node.alignX), function(v) node.alignX = applyAlign(v) end)
    self:AddDropdown(marauth.language:Get("director.inspector.field.aligny"), alignNames, pickAlign(node.alignY), function(v) node.alignY = applyAlign(v) end)

    self:AddButton(marauth.language:Get("director.inspector.action.deletenode", nodeIndex), function()
        table.remove(overlay.nodes, nodeIndex)
        hook.Run("DirectorEditorCutsceneMutated")
        hook.Run("DirectorEditorSelectionCleared")
    end)
end

--- Renders the editor fields for one fade keyframe.
---@realm client
---@param cutscene table The cutscene being edited.
---@param index number Index into the fades track.
function PANEL:RenderFadeKeyframe(cutscene, index)
    local f = cutscene.tracks.fades[index]
    if ( !istable(f) ) then return end

    self:AddSeparator(marauth.language:Get("director.inspector.section.fade", index))

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.time"), f.time, function(v)
        f.time = math.max(0, v)
        marauth.director:SortTracks(cutscene)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
    end)

    f.color = f.color or Color(0, 0, 0, 0)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.r"), f.color.r, function(v) f.color.r = math.Clamp(v, 0, 255) end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.g"), f.color.g, function(v) f.color.g = math.Clamp(v, 0, 255) end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.b"), f.color.b, function(v) f.color.b = math.Clamp(v, 0, 255) end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.a"), f.color.a, function(v) f.color.a = math.Clamp(v, 0, 255) end)

    self:AddDropdown(marauth.language:Get("director.inspector.field.ease"), marauth.director:GetEasingNames(), f.ease or MARAUTH_DIRECTOR_DEFAULT_EASE,
        function(v) f.ease = v end)

    self:AddButton(marauth.language:Get("director.inspector.action.deletefade"), function()
        table.remove(cutscene.tracks.fades, index)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
        hook.Run("DirectorEditorSelectionCleared")
    end)
end

--- Renders the editor fields for one sound trigger.
---@realm client
---@param cutscene table The cutscene being edited.
---@param index number Index into the sounds track.
function PANEL:RenderSoundTrigger(cutscene, index)
    local s = cutscene.tracks.sounds[index]
    if ( !istable(s) ) then return end

    self:AddSeparator(marauth.language:Get("director.inspector.section.sound", index))

    self:AddNumberEntry(marauth.language:Get("director.inspector.field.time"), s.time, function(v)
        s.time = math.max(0, v)
        marauth.director:SortTracks(cutscene)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
    end)

    self:AddTextEntry(marauth.language:Get("director.inspector.field.path"), s.path, function(v) s.path = v end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.volume"),  s.volume or 1,  function(v) s.volume = math.Clamp(v, 0, 1) end)
    self:AddNumberEntry(marauth.language:Get("director.inspector.field.level"),   s.level  or 75, function(v) s.level  = math.Clamp(v, 0, 180) end)

    self:AddButton(marauth.language:Get("director.inspector.action.deletesound"), function()
        table.remove(cutscene.tracks.sounds, index)
        marauth.director:ComputeDuration(cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
        hook.Run("DirectorEditorSelectionCleared")
    end)
end

function PANEL:Paint(w, h)
    marauth.render().Rect(0, 0, w, h):Color(20, 20, 24, 230):Draw()
end

vgui.Register("marauth.director.inspector", PANEL, "DPanel")
