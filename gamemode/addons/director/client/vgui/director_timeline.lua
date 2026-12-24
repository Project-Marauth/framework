--- Bottom timeline panel. Four horizontal track rows: camera (keyframes as dots), overlays (clips as bars), fades (keyframes), sounds (keyframes). The panel paints itself from the cutscene table set with `:SetCutscene` and emits selection events when the user clicks an element. Click an empty area on a row to insert a new entry at that time. Drag a keyframe to move it.

local PANEL = {}

local TOOLBAR_H    = 22
local RULER_H      = 18
local TRACK_HEIGHT = 32
local TRACK_LABEL_W = 80
local TIME_PADDING = 12
local TRACK_TOP    = TOOLBAR_H + RULER_H

local COLOR_BG          = Color(16, 16, 20, 240)
local COLOR_TRACK_A     = Color(26, 26, 30, 255)
local COLOR_TRACK_B     = Color(22, 22, 26, 255)
local COLOR_TRACK_LABEL = Color(40, 40, 46, 255)
local COLOR_RULER_BG    = Color(28, 28, 34, 255)
local COLOR_RULER_TEXT  = Color(220, 220, 220, 255)
local COLOR_GRID_MAJOR  = Color(60, 60, 70, 255)
local COLOR_GRID_MINOR  = Color(40, 40, 48, 255)
local COLOR_GRID_MICRO  = Color(30, 30, 36, 255)
local COLOR_END_MARKER  = Color(255, 200, 80, 200)
local COLOR_SCRUB       = Color(255, 80, 80, 220)
local COLOR_HOVER       = Color(140, 220, 255, 90)

local TRACKS = {
    { key = "camera",   label = "director.timeline.track.camera",   color = Color(120, 200, 255) },
    { key = "overlays", label = "director.timeline.track.overlays", color = Color(255, 200, 120) },
    { key = "fades",    label = "director.timeline.track.fades",    color = Color(200, 200, 200) },
    { key = "sounds",   label = "director.timeline.track.sounds",   color = Color(180, 255, 180) },
}

function PANEL:Init()
    self.cutscene = nil
    self.scrub = 0
    self.zoom = 80
    self.dragging = nil
    self.bPlaying = false
    self.playbackStart = 0
    self.hoverX = nil

    self:SetTall(TRACK_HEIGHT * #TRACKS + TRACK_TOP + 4)
    self:SetMouseInputEnabled(true)
    self:SetCursor("hand")

    self.toolbar = vgui.Create("DPanel", self)
    self.toolbar:Dock(TOP)
    self.toolbar:SetTall(TOOLBAR_H)
    self.toolbar.Paint = function() end

    self.btnPlay = vgui.Create("marauth.button.general", self.toolbar)
    self.btnPlay:Dock(LEFT)
    self.btnPlay:SetContentXPadding(2)
    self.btnPlay:SetContentYPadding(2)
    self.btnPlay:SetFont("marauth.director.body")
    self.btnPlay:SetTextColor(MARAUTH_COLOR_WHITE)
    self.btnPlay:SetText(marauth.language:Get("director.preview"))
    self.btnPlay:SetWide(60)
    self.btnPlay.DoClick = function() self:TogglePreview() end

    self.btnStop = vgui.Create("marauth.button.general", self.toolbar)
    self.btnStop:Dock(LEFT)
    self.btnStop:DockMargin(4, 0, 0, 0)
    self.btnStop:SetContentXPadding(2)
    self.btnStop:SetContentYPadding(2)
    self.btnStop:SetFont("marauth.director.body")
    self.btnStop:SetTextColor(MARAUTH_COLOR_WHITE)
    self.btnStop:SetText(marauth.language:Get("director.timeline.stop"))
    self.btnStop:SetWide(50)
    self.btnStop.DoClick = function() self:StopPreview() end

    self.zoomLabel = vgui.Create("marauth.text", self.toolbar)
    self.zoomLabel:Dock(LEFT)
    self.zoomLabel:DockMargin(12, 0, 4, 0)
    self.zoomLabel:SetFont("marauth.director.body")
    self.zoomLabel:SetTextColor(MARAUTH_COLOR_WHITE)
    self.zoomLabel:SetText(marauth.language:Get("director.timeline.zoom"))

    self.zoomSlider = vgui.Create("DNumSlider", self.toolbar)
    self.zoomSlider:Dock(LEFT)
    self.zoomSlider:SetWide(220)
    self.zoomSlider:SetMin(20)
    self.zoomSlider:SetMax(400)
    self.zoomSlider:SetDecimals(0)
    self.zoomSlider:SetValue(self.zoom)
    self.zoomSlider:SetText("")
    self.zoomSlider.OnValueChanged = function(_, v) self.zoom = v end

    self.infoLabel = vgui.Create("marauth.text", self.toolbar)
    self.infoLabel:Dock(FILL)
    self.infoLabel:DockMargin(12, 0, 8, 0)
    self.infoLabel:SetFont("marauth.director.body")
    self.infoLabel:SetTextColor(MARAUTH_COLOR_WHITE)
    self.infoLabel:SetContentAlignment(6)
end

--- Binds a cutscene to the timeline, stopping any preview and resetting the scrub and selection.
---@realm client
---@param cutscene table|nil The cutscene to display, or nil to clear.
function PANEL:SetCutscene(cutscene)
    self.cutscene = cutscene
    self:StopPreview()
    self.scrub = 0
    self.selection = nil
end

--- Sets which timeline element is highlighted as selected.
---@realm client
---@param selection table|nil Selection descriptor with `kind` and `index`, or nil.
function PANEL:SetSelection(selection)
    self.selection = selection
end

--- Returns the top Y pixel of the given track row.
---@realm client
---@param trackIndex number 1-based track row index.
---@return number y Pixel Y of the row top.
function PANEL:GetTrackY(trackIndex)
    return TRACK_TOP + ( trackIndex - 1 ) * TRACK_HEIGHT
end

--- Converts a time in seconds to an X pixel on the timeline.
---@realm client
---@param t number Time in seconds.
---@return number x Pixel X position.
function PANEL:TimeToX(t)
    return TRACK_LABEL_W + TIME_PADDING + t * self.zoom
end

--- Converts an X pixel on the timeline to a snapped, non-negative time in seconds.
---@realm client
---@param x number Pixel X position.
---@return number t Snapped time in seconds.
function PANEL:XToTime(x)
    local raw = ( x - TRACK_LABEL_W - TIME_PADDING ) / self.zoom
    if ( raw < 0 ) then raw = 0 end

    return math.Round(raw / MARAUTH_DIRECTOR_TIME_SNAP) * MARAUTH_DIRECTOR_TIME_SNAP
end

--- Returns the (major, minor, micro) tick steps appropriate for the current zoom. Major ticks get a labelled grid line; minor ticks get a thinner line; micro get an even thinner subdivision and only render when there is room.
---@realm client
---@return number major Major tick step in seconds.
---@return number minor Minor tick step in seconds.
---@return number micro Micro tick step in seconds.
function PANEL:GetTickSteps()
    local zoom = self.zoom
    if ( zoom < 30 )  then return 10,  5,    1    end
    if ( zoom < 60 )  then return  5,  1,    0.5  end
    if ( zoom < 120 ) then return  1,  0.5,  0.1  end
    if ( zoom < 240 ) then return  1,  0.25, 0.05 end

    return 0.5, 0.1, 0.05
end

--- Finds the timeline element under the given cursor position.
---@realm client
---@param mx number Cursor X.
---@param my number Cursor Y.
---@return table|nil hit Descriptor with `kind`, `index`, `trackIndex`, and `entry`, or nil for empty space.
function PANEL:HitTest(mx, my)
    if ( !self.cutscene ) then return nil end

    for trackIdx, track in ipairs(TRACKS) do
        local trackY = self:GetTrackY(trackIdx)
        if ( my < trackY or my > trackY + TRACK_HEIGHT ) then continue end

        local entries = self.cutscene.tracks[track.key]
        if ( !istable(entries) ) then continue end

        for i, entry in ipairs(entries) do
            local x = self:TimeToX(entry.time or 0)
            if ( track.key == "overlays" ) then
                local x2 = self:TimeToX(( entry.time or 0 ) + ( entry.duration or 0 ))
                if ( mx >= x - 4 and mx <= x2 + 4 ) then
                    return { kind = "overlay", index = i, trackIndex = trackIdx, entry = entry }
                end
            else
                if ( math.abs(mx - x) <= 6 ) then
                    return { kind = self:KindForTrack(track.key), index = i, trackIndex = trackIdx, entry = entry }
                end
            end
        end
    end

    return nil
end

--- Maps a track table key to its selection kind.
---@realm client
---@param trackKey string Track table key.
---@return string kind The selection kind for that track.
function PANEL:KindForTrack(trackKey)
    if ( trackKey == "camera" ) then return "camera" end
    if ( trackKey == "fades" )  then return "fade"   end
    if ( trackKey == "sounds" ) then return "sound"  end

    return trackKey
end

--- Handles clicks: scrubbing on the ruler, selecting/dragging elements, shift-click to insert, and a right-click context menu.
---@realm client
---@param code number Mouse button code (MOUSE_LEFT / MOUSE_RIGHT).
function PANEL:OnMousePressed(code)
    if ( !self.cutscene ) then return end

    local mx, my = self:CursorPos()
    if ( my < TOOLBAR_H ) then return end

    if ( my >= TOOLBAR_H and my < TRACK_TOP ) then
        self.scrub = self:XToTime(mx)
        return
    end

    local hit = self:HitTest(mx, my)

    if ( code == MOUSE_LEFT ) then
        if ( hit ) then
            local x = self:TimeToX(hit.entry.time or 0)
            self.dragging = {
                kind = hit.kind, index = hit.index,
                trackKey = TRACKS[hit.trackIndex].key,
                offsetX = mx - x,
            }
            self:MouseCapture(true)
            hook.Run("DirectorEditorSelected", { kind = hit.kind, index = hit.index })
        else
            local t = self:XToTime(mx)
            if ( input.IsShiftDown() ) then
                self:InsertAtTime(t, my)
            else
                self.scrub = t
                hook.Run("DirectorEditorSelectionCleared")
            end
        end
    elseif ( code == MOUSE_RIGHT and hit ) then
        local menu = DermaMenu()
        menu:AddOption(marauth.language:Get("director.delete"), function()
            local trackKey = TRACKS[hit.trackIndex].key
            table.remove(self.cutscene.tracks[trackKey], hit.index)
            marauth.director:ComputeDuration(self.cutscene)
            hook.Run("DirectorEditorCutsceneMutated")
            hook.Run("DirectorEditorSelectionCleared")
        end)

        menu:AddOption(marauth.language:Get("director.timeline.menu.duplicate"), function()
            local trackKey = TRACKS[hit.trackIndex].key
            local copy = table.Copy(hit.entry)
            copy.time = ( copy.time or 0 ) + 0.5
            table.insert(self.cutscene.tracks[trackKey], copy)
            marauth.director:SortTracks(self.cutscene)
            marauth.director:ComputeDuration(self.cutscene)
            hook.Run("DirectorEditorCutsceneMutated")
        end)

        menu:Open()
    end
end

--- Inserts a new default entry at time `t` on whichever track row the cursor Y lands in.
---@realm client
---@param t number Insertion time in seconds.
---@param my number Cursor Y used to pick the track row.
function PANEL:InsertAtTime(t, my)
    if ( !self.cutscene ) then return end

    for trackIdx, track in ipairs(TRACKS) do
        local trackY = self:GetTrackY(trackIdx)
        if ( my < trackY or my > trackY + TRACK_HEIGHT ) then continue end

        local entries = self.cutscene.tracks[track.key]
        if ( track.key == "camera" ) then
            local pos, ang, fov = marauth.director:CaptureFromView()
            entries[#entries + 1] = { time = t, pos = pos, ang = ang, fov = fov, easeOut = MARAUTH_DIRECTOR_DEFAULT_EASE }
        elseif ( track.key == "overlays" ) then
            entries[#entries + 1] = {
                time = t, duration = 2,
                type = "letterbox",
                top = 0.15, bottom = 0.15, fadeIn = 0.5, fadeOut = 0.5,
                nodes = {},
            }
        elseif ( track.key == "fades" ) then
            entries[#entries + 1] = { time = t, color = Color(0, 0, 0, 255) }
        elseif ( track.key == "sounds" ) then
            entries[#entries + 1] = { time = t, path = "ambient/atmosphere/cave_hit1.wav", volume = 1, level = 75 }
        end

        marauth.director:SortTracks(self.cutscene)
        marauth.director:ComputeDuration(self.cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
        return
    end
end

--- Ends an in-progress keyframe drag, re-sorting tracks and committing the mutation.
---@realm client
---@param code number Mouse button code.
function PANEL:OnMouseReleased(code)
    if ( self.dragging ) then
        self:MouseCapture(false)
        self.dragging = nil
        marauth.director:SortTracks(self.cutscene)
        marauth.director:ComputeDuration(self.cutscene)
        hook.Run("DirectorEditorCutsceneMutated")
    end
end

function PANEL:Think()
    if ( self.dragging ) then
        local mx = self:CursorPos()
        local entries = self.cutscene.tracks[self.dragging.trackKey]
        local entry = entries and entries[self.dragging.index]
        if ( entry ) then
            entry.time = math.max(0, self:XToTime(mx - self.dragging.offsetX))
        end
    end

    if ( self.bPlaying ) then
        self.scrub = CurTime() - self.playbackStart
        if ( self.cutscene and self.scrub >= ( self.cutscene.duration or 0 ) ) then
            self:StopPreview()
        end
    end

    if ( self:IsHovered() and self.cutscene ) then
        local mx, my = self:CursorPos()
        if ( mx >= TRACK_LABEL_W and my >= TOOLBAR_H ) then
            self.hoverX = mx
        else
            self.hoverX = nil
        end
    else
        self.hoverX = nil
    end

    if ( IsValid(self.infoLabel) ) then
        if ( self.cutscene ) then
            local d = self.cutscene.duration or 0
            self.infoLabel:SetText(marauth.language:Get("director.timeline.time", string.format("%.2f", self.scrub), string.format("%.2f", d)))
        else
            self.infoLabel:SetText("")
        end
    end
end

--- Toggles in-world preview playback: saves the cutscene, asks the server to play it for the local viewer, and starts the local scrub clock.
---@realm client
function PANEL:TogglePreview()
    if ( !self.cutscene ) then return end

    if ( self.bPlaying ) then
        self:StopPreview()
        return
    end

    local payload = marauth.director:SerializeCutscene(self.cutscene)

    net.Start("marauth.director.editor.save")
        net.WriteTable(payload)
    net.SendToServer()

    timer.Simple(0.1, function()
        if ( !IsValid(self) ) then return end

        local request = { id = self.cutscene.id, target = "self" }

        net.Start("marauth.director.editor.play")
            net.WriteTable(request)
        net.SendToServer()
    end)

    self.bPlaying = true
    self.playbackStart = CurTime()
end

--- Stops preview playback, requesting an early skip if the director is currently active.
---@realm client
function PANEL:StopPreview()
    self.bPlaying = false

    if ( marauth.director:IsActive() ) then
        marauth.director:RequestSkip()
    end
end

-- Painting -------------------------------------------------------------------

function PANEL:Paint(w, h)
    marauth.render.Draw(0, 0, 0, w, h, COLOR_BG)

    if ( !self.cutscene ) then
        draw.SimpleText(marauth.language:Get("director.timeline.empty"), "marauth.director.body", w / 2, h / 2,
            MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    self:PaintTrackBackgrounds(w, h)
    self:PaintGrid(w, h)
    self:PaintRuler(w, h)
    self:PaintEndMarker(w, h)
    self:PaintTracks(w, h)
    self:PaintHover(w, h)
    self:PaintScrub(w, h)
end

-- Striped backgrounds + label gutter so empty rows aren't a wall of black.
function PANEL:PaintTrackBackgrounds(w, h)
    marauth.render.Draw(0, 0, TRACK_TOP, TRACK_LABEL_W, TRACK_HEIGHT * #TRACKS, COLOR_TRACK_LABEL)

    for trackIdx in ipairs(TRACKS) do
        local y = self:GetTrackY(trackIdx)
        local bg = ( trackIdx % 2 == 1 ) and COLOR_TRACK_A or COLOR_TRACK_B
        marauth.render.Draw(0, TRACK_LABEL_W, y, w - TRACK_LABEL_W, TRACK_HEIGHT, bg)
    end
end

function PANEL:PaintGrid(w, h)
    local major, minor, micro = self:GetTickSteps()
    local duration = math.max(self.cutscene.duration or 0, 5)
    local maxTime = duration + ( w - self:TimeToX(duration) ) / self.zoom + 1

    local trackBottom = TRACK_TOP + TRACK_HEIGHT * #TRACKS

    if ( micro and self.zoom * micro >= 4 ) then
        surface.SetDrawColor(COLOR_GRID_MICRO)
        local t = 0
        while ( t <= maxTime ) do
            local x = self:TimeToX(t)
            if ( x > w ) then break end

            if ( x >= TRACK_LABEL_W ) then
                surface.DrawLine(x, TRACK_TOP, x, trackBottom)
            end

            t = t + micro
        end
    end

    surface.SetDrawColor(COLOR_GRID_MINOR)
    local t = 0
    while ( t <= maxTime ) do
        local x = self:TimeToX(t)
        if ( x > w ) then break end

        if ( x >= TRACK_LABEL_W ) then
            surface.DrawLine(x, TRACK_TOP, x, trackBottom)
        end

        t = t + minor
    end

    surface.SetDrawColor(COLOR_GRID_MAJOR)
    t = 0
    while ( t <= maxTime ) do
        local x = self:TimeToX(t)
        if ( x > w ) then break end

        if ( x >= TRACK_LABEL_W ) then
            surface.DrawLine(x, TRACK_TOP, x, trackBottom)
        end

        t = t + major
    end
end

function PANEL:PaintRuler(w, h)
    marauth.render.Draw(0, 0, TOOLBAR_H, w, RULER_H, COLOR_RULER_BG)

    surface.SetDrawColor(COLOR_GRID_MAJOR)
    surface.DrawLine(0, TRACK_TOP - 1, w, TRACK_TOP - 1)

    local major, minor = self:GetTickSteps()
    local duration = math.max(self.cutscene.duration or 0, 5)
    local maxTime = duration + ( w - self:TimeToX(duration) ) / self.zoom + 1

    surface.SetDrawColor(COLOR_GRID_MINOR)
    local t = 0
    while ( t <= maxTime ) do
        local x = self:TimeToX(t)
        if ( x > w ) then break end

        if ( x >= TRACK_LABEL_W ) then
            surface.DrawLine(x, TRACK_TOP - 4, x, TRACK_TOP - 1)
        end

        t = t + minor
    end

    surface.SetDrawColor(COLOR_GRID_MAJOR)
    t = 0
    while ( t <= maxTime ) do
        local x = self:TimeToX(t)
        if ( x > w ) then break end

        if ( x >= TRACK_LABEL_W ) then
            surface.DrawLine(x, TOOLBAR_H + 2, x, TRACK_TOP - 1)

            local label

            if ( major >= 1 ) then
                label = string.format("%ds", math.floor(t + 0.5))
            else
                label = string.format("%.1fs", t)
            end

            draw.SimpleText(label, "marauth.director.body", x + 2, TOOLBAR_H + 2,
                COLOR_RULER_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        t = t + major
    end
end

function PANEL:PaintEndMarker(w, h)
    local duration = self.cutscene.duration or 0
    if ( duration <= 0 ) then return end

    local x = self:TimeToX(duration)
    if ( x < TRACK_LABEL_W or x > w ) then return end

    surface.SetDrawColor(COLOR_END_MARKER)
    surface.DrawLine(x, TOOLBAR_H, x, h)

    draw.SimpleText(marauth.language:Get("director.timeline.end", string.format("%.2f", duration)), "marauth.director.body",
        x + 4, TOOLBAR_H + 2, COLOR_END_MARKER, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

function PANEL:PaintTracks(w, h)
    for trackIdx, track in ipairs(TRACKS) do
        local y = self:GetTrackY(trackIdx)

        surface.SetDrawColor(40, 40, 46, 255)
        surface.DrawLine(0, y + TRACK_HEIGHT, w, y + TRACK_HEIGHT)

        marauth.render().Rect(0, y, 3, TRACK_HEIGHT):Color(track.color.r, track.color.g, track.color.b, 200):Draw()

        draw.SimpleText(marauth.language:Get(track.label), "marauth.director.body", 10, y + TRACK_HEIGHT / 2,
            MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local entries = self.cutscene.tracks[track.key]
        if ( !istable(entries) ) then continue end

        local selKind = self.selection and self.selection.kind
        local selIdx  = self.selection and self.selection.index
        local kindForTrack = self:KindForTrack(track.key)

        if ( track.key == "overlays" ) then
            for i, entry in ipairs(entries) do
                local x1 = self:TimeToX(entry.time or 0)
                local x2 = self:TimeToX(( entry.time or 0 ) + ( entry.duration or 0 ))
                local bSelected = ( selKind == kindForTrack and selIdx == i )

                marauth.render().Rect(x1, y + 6, x2 - x1, TRACK_HEIGHT - 12):Color(track.color.r, track.color.g, track.color.b, bSelected and 255 or 200):Draw()

                if ( bSelected ) then
                    marauth.render.DrawOutlined(0, x1 - 1, y + 5, x2 - x1 + 2, TRACK_HEIGHT - 10, MARAUTH_COLOR_WHITE, 1)
                end

                draw.SimpleText(entry.type or "?", "marauth.director.timeline",
                    x1 + 4, y + TRACK_HEIGHT / 2, MARAUTH_COLOR_BLACK, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        else
            for i, entry in ipairs(entries) do
                local x = self:TimeToX(entry.time or 0)
                local bSelected = ( selKind == kindForTrack and selIdx == i )

                marauth.render().Rect(x - 4, y + TRACK_HEIGHT / 2 - 4, 8, 8):Color(track.color.r, track.color.g, track.color.b, 255):Draw()

                if ( bSelected ) then
                    marauth.render.DrawOutlined(0, x - 6, y + TRACK_HEIGHT / 2 - 6, 12, 12, MARAUTH_COLOR_WHITE, 1)
                end
            end
        end
    end
end

function PANEL:PaintHover(w, h)
    if ( !self.hoverX ) then return end

    surface.SetDrawColor(COLOR_HOVER)
    surface.DrawLine(self.hoverX, TRACK_TOP, self.hoverX, h)

    local t = self:XToTime(self.hoverX)
    draw.SimpleText(string.format("%.2fs", t), "marauth.director.body",
        self.hoverX + 4, TRACK_TOP + 2, COLOR_HOVER, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

function PANEL:PaintScrub(w, h)
    local x = self:TimeToX(self.scrub)
    if ( x < TRACK_LABEL_W ) then return end

    surface.SetDrawColor(COLOR_SCRUB)
    surface.DrawLine(x, TOOLBAR_H, x, h)

    marauth.render.Draw(0, x - 3, TOOLBAR_H, 7, 6, COLOR_SCRUB)

    draw.SimpleText(string.format("%.2fs", self.scrub), "marauth.director.body",
        x + 4, h - 14, COLOR_SCRUB, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
end

vgui.Register("marauth.director.timeline", PANEL, "DPanel")
