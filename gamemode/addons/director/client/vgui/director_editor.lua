--- Top-level director editor frame. Hosts the browser (left), inspector (right), and timeline (bottom). Opens via the `marauth_director` console command (admin only).

local PANEL = {}

-- Persisted across reopens so we can auto-select the last edited cutscene.
marauth.director.editorState = marauth.director.editorState or {}

function PANEL:Init()
    self:SetTitle(marauth.language:Get("director.editor.title"))
    self:SetSize(1100, 720)
    self:Center()
    self:SetSizable(true)
    self:SetMinimumSize(800, 540)
    self:MakePopup()

    self.cutscene = nil
    self.selection = { kind = "root" }

    self.timeline = vgui.Create("marauth.director.timeline", self)
    self.timeline:Dock(BOTTOM)
    self.timeline:DockMargin(0, 4, 0, 0)
    self.timeline:SetTall(180)

    self.bottomBar = vgui.Create("DPanel", self)
    self.bottomBar:Dock(BOTTOM)
    self.bottomBar:SetTall(22)
    self.bottomBar:DockMargin(0, 4, 0, 0)
    self.bottomBar.Paint = function() end

    self.btnSave = vgui.Create("marauth.button.general", self.bottomBar)
    self.btnSave:Dock(LEFT)
    self.btnSave:SetContentXPadding(2)
    self.btnSave:SetContentYPadding(2)
    self.btnSave:SetFont("marauth.director.body")
    self.btnSave:SetTextColor(MARAUTH_COLOR_WHITE)
    self.btnSave:SetText(marauth.language:Get("director.editor.save"))
    self.btnSave:SetWide(50)
    self.btnSave.DoClick = function() self:Save() end

    self.btnImport = vgui.Create("marauth.button.general", self.bottomBar)
    self.btnImport:Dock(LEFT)
    self.btnImport:DockMargin(4, 0, 0, 0)
    self.btnImport:SetContentXPadding(2)
    self.btnImport:SetContentYPadding(2)
    self.btnImport:SetFont("marauth.director.body")
    self.btnImport:SetTextColor(MARAUTH_COLOR_WHITE)
    self.btnImport:SetText(marauth.language:Get("director.editor.import"))
    self.btnImport:SetWide(80)
    self.btnImport.DoClick = function() self:OpenImportDialog() end

    self.statusLabel = vgui.Create("marauth.text", self.bottomBar)
    self.statusLabel:Dock(FILL)
    self.statusLabel:DockMargin(8, 0, 0, 0)
    self.statusLabel:SetFont("marauth.director.body")
    self.statusLabel:SetTextColor(MARAUTH_COLOR_WHITE)
    self.statusLabel:SetText("")

    self.browser = vgui.Create("marauth.director.browser", self)
    self.browser:Dock(LEFT)
    self.browser:DockMargin(0, 0, 4, 0)
    self.browser:SetWide(220)

    self.inspector = vgui.Create("marauth.director.inspector", self)
    self.inspector:Dock(RIGHT)
    self.inspector:DockMargin(4, 0, 0, 0)
    self.inspector:SetWide(280)

    self.preview = vgui.Create("DPanel", self)
    self.preview:Dock(FILL)

    self.preview.Paint = function(_, w, h)
        marauth.render().Rect(0, 0, w, h):Color(10, 10, 12, 255):Draw()

        local cx, cy = w / 2, h / 2
        draw.SimpleText(marauth.language:Get("director.preview"), "marauth.director.title", cx, cy - 14,
            MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(marauth.language:Get("director.editor.preview.play"),
            "marauth.director.body", cx, cy + 4,
            MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(marauth.language:Get("director.editor.preview.insert"),
            "marauth.director.body", cx, cy + 18,
            MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(marauth.language:Get("director.editor.preview.retime"),
            "marauth.director.body", cx, cy + 32,
            MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    self.targetAlpha = 255
    self.currentAlpha = 255

    self:HookEditorEvents()
    marauth.director.editor = self
end

function PANEL:Think()
    if ( self.targetAlpha == self.currentAlpha ) then return end

    self.currentAlpha = math.Approach(self.currentAlpha, self.targetAlpha,
        ( MARAUTH_DIRECTOR_FADE_SPEED or 800 ) * FrameTime())

    self:SetAlpha(self.currentAlpha)
end

function PANEL:HookEditorEvents()
    local id = "marauth.director.editor." .. self:GetName()

    hook.Add("DirectorEditorLoaded", id, function(cutscene)
        if ( !IsValid(self) ) then return end

        self:LoadCutscene(cutscene)
    end)

    hook.Add("DirectorEditorSelected", id, function(selection)
        if ( !IsValid(self) ) then return end

        self.selection = selection
        self.inspector:SetSelection(self.cutscene, selection)

        if ( IsValid(self.timeline) ) then
            self.timeline:SetSelection(selection)
        end
    end)

    hook.Add("DirectorEditorSelectionCleared", id, function()
        if ( !IsValid(self) ) then return end

        self.selection = { kind = "root" }
        self.inspector:SetSelection(self.cutscene, self.selection)

        if ( IsValid(self.timeline) ) then
            self.timeline:SetSelection(nil)
        end
    end)

    hook.Add("DirectorEditorCutsceneMutated", id, function()
        if ( !IsValid(self) ) then return end

        self:SetStatus(marauth.language:Get("director.editor.status.saving"))
        self:QueueAutoSave()
    end)

    hook.Add("DirectorCaptureCommitted", id, function(pos, ang, fov)
        if ( !IsValid(self) ) then return end

        local armed = self.armedKeyframe
        if ( !istable(armed) ) then return end

        if ( armed.kind == "camera" ) then
            local k = self.cutscene and self.cutscene.tracks.camera[armed.index]
            if ( istable(k) ) then
                k.pos = pos
                k.ang = ang
                k.fov = fov
            end
        end

        self.armedKeyframe = nil
        hook.Run("DirectorEditorCutsceneMutated")
        self.inspector:SetSelection(self.cutscene, self.selection)
    end)
end

--- Loads a cutscene into the editor, resetting selection and updating the timeline, inspector, and browser.
---@realm client
---@param cutscene table A live cutscene table.
function PANEL:LoadCutscene(cutscene)
    self.cutscene = cutscene
    self.selection = { kind = "root" }
    self.timeline:SetCutscene(cutscene)
    self.inspector:SetSelection(cutscene, self.selection)
    self:SetStatus(marauth.language:Get("director.editor.status.loaded", tostring(cutscene.id)))

    marauth.director.editorState.lastID = cutscene.id

    if ( IsValid(self.browser) ) then
        self.browser:SelectByID(cutscene.id)
    end
end

--- Serializes the loaded cutscene and sends it to the server to persist.
---@realm client
function PANEL:Save()
    if ( !istable(self.cutscene) ) then
        self:SetStatus(marauth.language:Get("director.editor.status.nothing"))
        return
    end

    local payload = marauth.director:SerializeCutscene(self.cutscene)

    net.Start("marauth.director.editor.save")
        net.WriteTable(payload)
    net.SendToServer()

    self:SetStatus(marauth.language:Get("director.editor.status.sent"))
end

--- Debounced auto-save. Mutations restart the timer; once edits stop for the debounce window, send the save once. Keeps net traffic and server-side cooldowns happy while still feeling instant.
---@realm client
function PANEL:QueueAutoSave()
    if ( !istable(self.cutscene) ) then return end

    local id = "marauth.director.editor.autosave." .. self:GetName()
    timer.Create(id, 0.5, 1, function()
        if ( !IsValid(self) or !istable(self.cutscene) ) then return end

        local payload = marauth.director:SerializeCutscene(self.cutscene)

        net.Start("marauth.director.editor.save")
            net.WriteTable(payload)
        net.SendToServer()

        self:SetStatus(marauth.language:Get("director.editor.status.autosaved", os.date("%H:%M:%S")))
    end)
end

--- Updates the bottom status label text.
---@realm client
---@param text? string Status text; nil clears the label.
function PANEL:SetStatus(text)
    if ( IsValid(self.statusLabel) ) then
        self.statusLabel:SetText(text or "")
    end
end

--- Opens a dialog that compiles a pasted legacy scene Lua table, imports it via `marauth.director:ImportLegacy`, loads it, and persists it.
---@realm client
function PANEL:OpenImportDialog()
    local frame = vgui.Create("DFrame")
    frame:SetTitle(marauth.language:Get("director.editor.import.title"))
    frame:SetSize(600, 400)
    frame:Center()
    frame:MakePopup()

    local label = vgui.Create("marauth.text", frame)
    label:Dock(TOP)
    label:DockMargin(8, 8, 8, 4)
    label:SetFont("marauth.director.body")
    label:SetTextColor(MARAUTH_COLOR_WHITE)
    label:SetText(marauth.language:Get("director.editor.import.hint"))
    label:SetTall(20)
    label:SetWrap(true)
    label:SetAutoStretchVertical(true)

    local entry = vgui.Create("DTextEntry", frame)
    entry:Dock(FILL)
    entry:DockMargin(8, 4, 8, 4)
    entry:SetMultiline(true)
    entry:SetFont("marauth.director.body")

    local btnBar = vgui.Create("DPanel", frame)
    btnBar:Dock(BOTTOM)
    btnBar:DockMargin(8, 4, 8, 8)
    btnBar:SetTall(28)
    btnBar.Paint = function() end

    local btnImport = vgui.Create("marauth.button.general", btnBar)
    btnImport:Dock(RIGHT)
    btnImport:SetContentXPadding(4)
    btnImport:SetContentYPadding(2)
    btnImport:SetFont("marauth.director.body")
    btnImport:SetTextColor(MARAUTH_COLOR_WHITE)
    btnImport:SetText(marauth.language:Get("director.editor.import.confirm"))
    btnImport:SetWide(100)

    btnImport.DoClick = function()
        local source = entry:GetValue()
        if ( !isstring(source) or source == "" ) then return end

        local fn, err = CompileString("return " .. source, "director_legacy_import", false)
        if ( !isfunction(fn) ) then
            self:SetStatus(marauth.language:Get("director.editor.import.failed", tostring(err)))
            return
        end

        local ok, legacy = pcall(fn)
        if ( !ok or !istable(legacy) ) then
            self:SetStatus(marauth.language:Get("director.editor.import.invalid"))
            return
        end

        local cutscene = marauth.director:ImportLegacy(legacy)
        if ( !istable(cutscene) ) then
            self:SetStatus(marauth.language:Get("director.editor.import.empty"))
            return
        end

        local newId = cutscene.id or "imported"
        if ( marauth.director:Get(newId) ) then
            newId = newId .. "_" .. os.time()
            cutscene.id = newId
        end

        self:LoadCutscene(cutscene)

        local payload = marauth.director:SerializeCutscene(cutscene)

        net.Start("marauth.director.editor.save")
            net.WriteTable(payload)
        net.SendToServer()

        self:SetStatus(marauth.language:Get("director.editor.import.done", newId))
        frame:Close()
    end
end

function PANEL:OnRemove()
    local timerID = "marauth.director.editor.autosave." .. self:GetName()
    if ( timer.Exists(timerID) ) then
        timer.Remove(timerID)

        if ( istable(self.cutscene) ) then
            local payload = marauth.director:SerializeCutscene(self.cutscene)

            net.Start("marauth.director.editor.save")
                net.WriteTable(payload)
            net.SendToServer()
        end
    end

    local id = "marauth.director.editor." .. self:GetName()
    hook.Remove("DirectorEditorLoaded", id)
    hook.Remove("DirectorEditorSelected", id)
    hook.Remove("DirectorEditorSelectionCleared", id)
    hook.Remove("DirectorEditorCutsceneMutated", id)
    hook.Remove("DirectorCaptureCommitted", id)

    if ( marauth.director.editor == self ) then
        marauth.director.editor = nil
    end
end

function PANEL:Paint(width, height)
    if ( self.currentAlpha <= 0 ) then return end

    if ( math.Round(self.currentAlpha, 1) > 0.5 ) then
        marauth.render().Rect(0, 0, width, height)
            :Rad(4)
            :Blur(self.currentAlpha)
            :Draw()
    end

    marauth.render.Draw(4, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_BLACK, 200 * self.currentAlpha))
    marauth.render.DrawMaterial(4, -(width / 3), -(height / 3), width * 3, height * 3, ColorAlpha(MARAUTH_COLOR_WHITE, 100 * self.currentAlpha), MARAUTH_MATERIAL_GRADIENT_RADIAL)
    marauth.render.DrawOutlined(4, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_BLACK, 200 * self.currentAlpha), 2)
    marauth.render.Draw(4, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_GRAY_DARKER, 50 * self.currentAlpha))
end

vgui.Register("marauth.director.editor", PANEL, "DFrame")

-- Console command: marauth_director ------------------------------------------

concommand.Add("marauth_director", function()
    local client = marauth.client
    if ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_DIRECTOR) ) then
        marauth.util:PrintWarning("marauth_director requires the director editor privilege.")
        return
    end

    if ( IsValid(marauth.director.editor) and marauth.director:IsCaptureArmed() ) then
        marauth.director:FinishCapture()
        return
    end

    if ( IsValid(marauth.director.editor) ) then
        marauth.director.editor:Remove()
    end

    vgui.Create("marauth.director.editor")
end)
