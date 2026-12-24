--- Icon camera editor. A developer tool: pick any registered item, dial in its `iconCamData` with live sliders against the actual model, and copy the resulting Lua snippet straight into the item file.
---
--- The viewport reuses `marauth.model` so the preview matches what the inventory slot actually renders: same entity-angle pinning, same camera fields applied verbatim. The right-hand pane mirrors the four-field shape of `iconCamData` and emits a snippet on every adjustment so the output stays in sync without a manual export step.
---@realm client

local DEFAULT_CAM = {
    pos    = Vector(-50, 0, 0),
    ang    = Angle(0, 0, 0),
    entAng = Angle(0, 0, 0),
    fov    = 45,
}

local POS_RANGE = 300
local FOV_MIN, FOV_MAX = 1, 179
local SLIDER_TALL = 18

-- Dark theme palette. Kept local: this is a dev tool, not part of the in-game UI, so it doesn't share the `MARAUTH_COLOR_*` namespace.
local COLOR_BG       = Color(20, 20, 22, 245)
local COLOR_PANEL    = Color(32, 32, 36, 245)
local COLOR_PANEL_HI = Color(44, 44, 50, 245)
local COLOR_TITLE    = Color(240, 240, 240)
local COLOR_TEXT     = Color(220, 220, 220)
local COLOR_MUTED    = Color(150, 150, 155)
local COLOR_ACCENT   = Color(120, 160, 220)

local function paintPanel(_, w, h)
    marauth.render.Draw(4, 0, 0, w, h, COLOR_PANEL)
end

local function paintEntry(self, w, h)
    marauth.render.Draw(2, 0, 0, w, h, COLOR_PANEL_HI)
    self:DrawTextEntryText(COLOR_TEXT, COLOR_ACCENT, COLOR_TEXT)
end

local function paintButton(self, w, h)
    local col = self:IsHovered() and COLOR_PANEL_HI or COLOR_PANEL
    marauth.render.Draw(2, 0, 0, w, h, col)
end

-- DButton internally paints text via `DButton.Paint`. Suppressing the default label render keeps our custom Paint from drawing the label twice (once via DButton, once via our paintButton).
local function blankText() end

-- DNumSlider styling. The widget's own children (label/wang/scratch) carry the colours; we override them post-construction so the accent is consistent without forking DNumSlider.
local function styleSlider(slider)
    if ( !IsValid(slider) ) then return end

    if ( IsValid(slider.Label) ) then
        slider.Label:SetTextColor(COLOR_TEXT)
    end

    if ( IsValid(slider.Wang) ) then
        slider.Wang:SetTextColor(COLOR_TEXT)
        slider.Wang.Paint = paintEntry
    end

    if ( IsValid(slider.Scratch) ) then
        slider.Scratch.Paint = nil
    end
end

---@class marauth.dev.iconCamEditor : Panel
local PANEL = {}

--- Initialises the editor frame: sizes/centres it, seeds the live camera from DEFAULT_CAM, and builds the layout.
---@realm client
function PANEL:Init()
    self:SetSize(ScrW() / 1.5, ScrH() / 1.5)
    self:Center()
    self:SetTitle("")
    self:SetDraggable(true)
    self:SetSizable(false)
    self:SetDeleteOnClose(true)
    self:ShowCloseButton(true)
    self:MakePopup()

    self.cam = {
        pos    = Vector(DEFAULT_CAM.pos),
        ang    = Angle(DEFAULT_CAM.ang),
        entAng = Angle(DEFAULT_CAM.entAng),
        fov    = DEFAULT_CAM.fov,
    }
    self.currentID = nil

    self:BuildLayout()
    self:PopulateItemList()
    self:RefreshSnippet()
end

function PANEL:Paint(w, h)
    marauth.render.Draw(4, 0, 0, w, h, COLOR_BG)
    marauth.render.Draw(0, 0, 0, w, 22, COLOR_PANEL)
    draw.SimpleText("Icon Camera Editor", "DermaDefaultBold", 8, 11,
        COLOR_TITLE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Constructs every child panel: the item list, snippet pane, button strip, slider columns, and the centred preview slot.
---@realm client
function PANEL:BuildLayout()
    self:DockPadding(6, 26, 6, 6)

    self.left = self:Add("DPanel")
    self.left:Dock(LEFT)
    self.left:SetWide(180)
    self.left:DockPadding(4, 4, 4, 4)
    self.left:DockMargin(0, 0, 6, 0)
    self.left.Paint = paintPanel

    self.search = self.left:Add("DTextEntry")
    self.search:Dock(TOP)
    self.search:SetTall(20)
    self.search:DockMargin(0, 0, 0, 4)
    self.search:SetPlaceholderText("filter…")
    self.search:SetTextColor(COLOR_TEXT)
    self.search.Paint = paintEntry

    self.search.OnChange = function()
        self:PopulateItemList(self.search:GetValue())
    end

    self.itemList = self.left:Add("DListView")
    self.itemList:Dock(FILL)
    self.itemList:SetMultiSelect(false)
    self.itemList:SetHeaderHeight(0)
    self.itemList:AddColumn("Item")
    self.itemList.Paint = paintPanel

    self.itemList.OnRowSelected = function(_, _, row)
        self:LoadItem(row:GetColumnText(1))
    end

    self.right = self:Add("DPanel")
    self.right:Dock(RIGHT)
    self.right:SetWide(240)
    self.right:DockPadding(6, 6, 6, 6)
    self.right:DockMargin(6, 0, 0, 0)
    self.right.Paint = paintPanel

    local btnRow = self.right:Add("DPanel")
    btnRow:Dock(BOTTOM)
    btnRow:SetTall(78)
    btnRow:DockMargin(0, 6, 0, 0)
    btnRow.Paint = function() end

    self.loadBtn = btnRow:Add("DButton")
    self.loadBtn:Dock(TOP)
    self.loadBtn:SetTall(22)
    self.loadBtn:DockMargin(0, 0, 0, 4)
    self.loadBtn:SetText("Reload From Item")
    self.loadBtn:SetTextColor(COLOR_TEXT)
    self.loadBtn:SetPaintBackground(false)
    self.loadBtn.Paint = paintButton
    self.loadBtn.SetText = self.loadBtn.SetText
    self.loadBtn.PaintOver = nil
    self.loadBtn.UpdateColours = blankText

    self.loadBtn.DoClick = function()
        if ( self.currentID ) then self:LoadItem(self.currentID) end
    end

    self.resetBtn = btnRow:Add("DButton")
    self.resetBtn:Dock(TOP)
    self.resetBtn:SetTall(22)
    self.resetBtn:DockMargin(0, 0, 0, 4)
    self.resetBtn:SetText("Reset Camera")
    self.resetBtn:SetTextColor(COLOR_TEXT)
    self.resetBtn:SetPaintBackground(false)
    self.resetBtn.Paint = paintButton
    self.resetBtn.UpdateColours = blankText

    self.resetBtn.DoClick = function()
        self:SetCamera(DEFAULT_CAM)
    end

    self.copyBtn = btnRow:Add("DButton")
    self.copyBtn:Dock(TOP)
    self.copyBtn:SetTall(24)
    self.copyBtn:SetText("Copy to Clipboard")
    self.copyBtn:SetTextColor(COLOR_TEXT)
    self.copyBtn:SetPaintBackground(false)
    self.copyBtn.Paint = paintButton
    self.copyBtn.UpdateColours = blankText

    self.copyBtn.DoClick = function()
        SetClipboardText(self.snippetText:GetValue())
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    self.snippetLabel = self.right:Add("DLabel")
    self.snippetLabel:Dock(TOP)
    self.snippetLabel:SetTall(16)
    self.snippetLabel:DockMargin(0, 0, 0, 2)
    self.snippetLabel:SetText("iconCamData snippet")
    self.snippetLabel:SetTextColor(COLOR_MUTED)

    self.snippetText = self.right:Add("DTextEntry")
    self.snippetText:Dock(FILL)
    self.snippetText:SetMultiline(true)
    self.snippetText:SetFont("DermaDefault")
    self.snippetText:SetTextColor(COLOR_TEXT)
    self.snippetText.Paint = paintEntry

    self.controls = self:Add("DPanel")
    self.controls:Dock(BOTTOM)
    self.controls:SetTall(210)
    self.controls:DockMargin(0, 6, 0, 0)
    self.controls:DockPadding(6, 6, 6, 6)
    self.controls.Paint = paintPanel

    self.posCol = self.controls:Add("DPanel")
    self.posCol:Dock(LEFT)
    self.posCol:SetWide(self:GetWide() / 4)
    self.posCol.Paint = function() end
    self:AddSliderHeader(self.posCol, "Camera position (pos)")
    self.sliderPosX = self:AddSlider(self.posCol, "X", -POS_RANGE, POS_RANGE, function(v) self.cam.pos.x = v end)
    self.sliderPosY = self:AddSlider(self.posCol, "Y", -POS_RANGE, POS_RANGE, function(v) self.cam.pos.y = v end)
    self.sliderPosZ = self:AddSlider(self.posCol, "Z", -POS_RANGE, POS_RANGE, function(v) self.cam.pos.z = v end)

    self.angCol = self.controls:Add("DPanel")
    self.angCol:Dock(LEFT)
    self.angCol:SetWide(self:GetWide() / 4)
    self.angCol.Paint = function() end
    self:AddSliderHeader(self.angCol, "Camera look angle (ang)")
    self.sliderAngP = self:AddSlider(self.angCol, "Pitch", -180, 180, function(v) self.cam.ang.p = v end)
    self.sliderAngY = self:AddSlider(self.angCol, "Yaw", -180, 180, function(v) self.cam.ang.y = v end)
    self.sliderAngR = self:AddSlider(self.angCol, "Roll", -180, 180, function(v) self.cam.ang.r = v end)

    self.entCol = self.controls:Add("DPanel")
    self.entCol:Dock(FILL)
    self.entCol.Paint = function() end
    self:AddSliderHeader(self.entCol, "Entity angle (entAng) + FOV")
    self.sliderEntP = self:AddSlider(self.entCol, "Pitch", -180, 180, function(v) self.cam.entAng.p = v end)
    self.sliderEntY = self:AddSlider(self.entCol, "Yaw", -180, 180, function(v) self.cam.entAng.y = v end)
    self.sliderEntR = self:AddSlider(self.entCol, "Roll", -180, 180, function(v) self.cam.entAng.r = v end)
    self.sliderFov = self:AddSlider(self.entCol, "FOV", FOV_MIN, FOV_MAX, function(v) self.cam.fov = v end, 1)

    self.previewFrame = self:Add("DPanel")
    self.previewFrame:Dock(FILL)
    self.previewFrame.Paint = function() end

    self.previewFrame.PerformLayout = function(_, w, h)
        if ( !IsValid(self.preview) ) then return end

        local size = math.min(w, h) - 12
        if ( size < 1 ) then size = 1 end
        self.preview:SetSize(size, size)
        self.preview:SetPos((w - size) / 2, (h - size) / 2)
    end

    self.preview = self.previewFrame:Add("marauth.inventory.slot")
    self.preview:SetStyle("plain")
    self.preview:SetMouseInputEnabled(false)
    self.preview:SetKeyboardInputEnabled(false)
    local function noop() end
    self.preview.OnCursorEntered = noop
    self.preview.OnCursorExited = noop
    self.preview.OnDepressed = noop
    self.preview.DoClick = noop
    self.preview.DoRightClick = noop
    self.preview.SetTooltip = noop
    self.preview:SetCursor("arrow")
end

--- Builds a styled DNumSlider in `parent` that pushes its value through `accessor` and refreshes the live preview and snippet.
---@realm client
---@param parent Panel Column panel the slider is docked into.
---@param label string Slider caption.
---@param min number Minimum slider value.
---@param max number Maximum slider value.
---@param accessor function Callback receiving the new value, used to write into `self.cam`.
---@param decimals? number Decimal precision (defaults to 2).
---@return Panel slider The created DNumSlider.
function PANEL:AddSlider(parent, label, min, max, accessor, decimals)
    local slider = parent:Add("DNumSlider")
    slider:Dock(TOP)
    slider:SetTall(SLIDER_TALL)
    slider:DockMargin(0, 2, 0, 0)
    slider:SetText(label)
    slider:SetMin(min)
    slider:SetMax(max)
    slider:SetDecimals(decimals or 2)

    slider.OnValueChanged = function(_, value)
        accessor(value)
        self:RefreshCamera()
        self:RefreshSnippet()
    end

    styleSlider(slider)

    return slider
end

--- Adds an accent-coloured section header label above a column of sliders.
---@realm client
---@param parent Panel Column panel the header is docked into.
---@param text string Header caption.
function PANEL:AddSliderHeader(parent, text)
    local header = parent:Add("DLabel")
    header:Dock(TOP)
    header:SetTall(14)
    header:DockMargin(0, 0, 0, 2)
    header:SetText(text)
    header:SetTextColor(COLOR_ACCENT)
    header:SetFont("DermaDefaultBold")
end

--- Refreshes the searchable item list with optional case-insensitive substring filter.
---@realm client
---@param filter? string Substring to match against item ids; empty or nil lists everything.
function PANEL:PopulateItemList(filter)
    self.itemList:Clear()

    local store = marauth.item and marauth.item.stored or {}
    local needle = isstring(filter) and string.lower(filter) or ""

    local rows = {}
    for id, definition in pairs(store) do
        if ( !isstring(definition.model) or definition.model == "" ) then continue end
        if ( rawget(definition, "isBase") == true ) then continue end
        if ( needle != "" and !string.find(string.lower(id), needle, 1, true) ) then continue end

        rows[#rows + 1] = id
    end

    table.sort(rows)

    for i = 1, #rows do
        self.itemList:AddLine(rows[i])
    end
end

--- Loads the named item: drives the inventory slot through its own public API (`SetItem`) so the slot builds the iconPanel exactly as it would in the backpack. Then seeds the sliders from whatever the definition declares in `iconCamData`, leaving DEFAULT_CAM to cover only the fields the item leaves out.
---@realm client
---@param id string Item registry id.
function PANEL:LoadItem(id)
    local definition = marauth.item and marauth.item:Get(id)
    if ( !istable(definition) ) then return end

    self.currentID = id

    self.preview:SetItem("")
    self.preview:SetItem(id)

    self:SetCamera(definition.iconCamData)
end

--- Writes the supplied camera table into the editor's live state and syncs every slider to match. Each field is taken from `cam` when the definition declares it and from DEFAULT_CAM otherwise, so a partial (or missing) iconCamData still lands the editor on a usable shot.
---@realm client
---@param cam? table Camera table with `pos` (Vector), `ang` (Angle), `entAng` (Angle), and `fov` (number) fields. Any field may be omitted; nil falls back to DEFAULT_CAM wholesale.
function PANEL:SetCamera(cam)
    if ( !istable(cam) ) then cam = DEFAULT_CAM end

    self.cam.pos    = isvector(cam.pos) and Vector(cam.pos) or Vector(DEFAULT_CAM.pos)
    self.cam.ang    = isangle(cam.ang) and Angle(cam.ang) or Angle(DEFAULT_CAM.ang)
    self.cam.entAng = isangle(cam.entAng) and Angle(cam.entAng) or Angle(DEFAULT_CAM.entAng)
    self.cam.fov    = tonumber(cam.fov) or DEFAULT_CAM.fov

    self.sliderPosX:SetValue(self.cam.pos.x)
    self.sliderPosY:SetValue(self.cam.pos.y)
    self.sliderPosZ:SetValue(self.cam.pos.z)
    self.sliderAngP:SetValue(self.cam.ang.p)
    self.sliderAngY:SetValue(self.cam.ang.y)
    self.sliderAngR:SetValue(self.cam.ang.r)
    self.sliderEntP:SetValue(self.cam.entAng.p)
    self.sliderEntY:SetValue(self.cam.entAng.y)
    self.sliderEntR:SetValue(self.cam.entAng.r)
    self.sliderFov:SetValue(self.cam.fov)

    self:RefreshCamera()
    self:RefreshSnippet()
end

--- Applies the current `self.cam` to the preview slot. We overwrite the slot's `iconCamData` field and trigger a layout pass so the slot's own RenderIcon routine pushes the camera onto its child `marauth.model`. entAng is written directly to the model child because the slot only reads it once during RefreshItemView; the model panel's LayoutEntity re-applies it each frame.
---@realm client
function PANEL:RefreshCamera()
    if ( !IsValid(self.preview) ) then return end

    self.preview.iconCamData = self.cam

    local icon = self.preview.iconPanel
    if ( IsValid(icon) ) then
        icon.entAng = self.cam.entAng

        if ( IsValid(icon.Entity) ) then
            icon.Entity:SetAngles(self.cam.entAng)
        end
    end

    self.preview:InvalidateLayout(true)
end

local function fmtVec(v)
    return string.format("Vector(%s, %s, %s)",
        tostring(math.Round(v.x * 100) / 100),
        tostring(math.Round(v.y * 100) / 100),
        tostring(math.Round(v.z * 100) / 100))
end

local function fmtAng(a)
    return string.format("Angle(%s, %s, %s)",
        tostring(math.Round(a.p * 100) / 100),
        tostring(math.Round(a.y * 100) / 100),
        tostring(math.Round(a.r * 100) / 100))
end

--- Regenerates the right-pane snippet from the current camera.
---@realm client
function PANEL:RefreshSnippet()
    local snippet = string.format(
        "ITEM.iconCamData = {\n" ..
        "    pos    = %s,\n" ..
        "    ang    = %s,\n" ..
        "    entAng = %s,\n" ..
        "    fov    = %s\n" ..
        "}",
        fmtVec(self.cam.pos),
        fmtAng(self.cam.ang),
        fmtAng(self.cam.entAng),
        tostring(math.Round(self.cam.fov))
    )

    if ( IsValid(self.snippetText) ) then
        self.snippetText:SetValue(snippet)
    end
end

vgui.Register("marauth.dev.iconCamEditor", PANEL, "DFrame")

concommand.Add("marauth_icon_cam_editor", function(_, _, args)
    if ( IsValid(marauth.devIconCamEditor) ) then
        marauth.devIconCamEditor:Remove()
    end

    marauth.devIconCamEditor = vgui.Create("marauth.dev.iconCamEditor")

    local id = args[1]
    if ( isstring(id) and id != "" ) then
        marauth.devIconCamEditor:LoadItem(id)
    end
end, nil, "Open the iconCamData editor. Optional argument: item id to load on open.")
