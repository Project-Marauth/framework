--- IconEditor VGUI: opens when right-clicking a spawnicon and choosing "Edit Icon". Used to re-render spawnmenu thumbnails with custom camera/lighting setups. Ported directly from `sandbox/gamemode/gui/IconEditor.lua`.
---@realm client

local PANEL = {}

AccessorFunc(PANEL, "m_strModel",     "Model")
AccessorFunc(PANEL, "m_pOrigin",      "Origin")
AccessorFunc(PANEL, "m_bCustomIcon",  "CustomIcon")

function PANEL:Init()
    self:SetSize(762, 502)
    self:SetTitle("#smwidget.icon_editor")

    self:SetSizable(true)
    self:SetMinWidth(650)
    self:SetMinHeight(270)

    local left = self:Add("Panel")
    left:Dock(FILL)
    self.LeftPanel = left

    local previewCont = left:Add("Panel")
    previewCont:Dock(FILL)
    previewCont:DockMargin(0, 0, 0, 4)

    self.SpawnIcon = previewCont:Add("SpawnIcon")

    local previewBG = previewCont:Add("Panel")
    previewBG:DockMargin(0, 0, 0, 4)
    previewBG.Paint = function(s, w, h) marauth.render.Draw(0, 0, 0, w, h, Color(0, 0, 0, 128)) end

    function previewBG.PerformLayout(thisPnl)
        local icnW, icnH = self.SpawnIcon:GetSize()
        local scale = math.min(previewCont:GetWide() / icnW, previewCont:GetTall() / icnH)

        thisPnl:SetSize(icnW * scale, icnH * scale)
        thisPnl:Center()
    end

    function previewCont.PerformLayout()
        previewBG:PerformLayout()
    end

    self.ModelPanel = previewBG:Add("DAdjustableModelPanel")
    self.ModelPanel.FarZ = 32768
    self.ModelPanel:Dock(FILL)

    local matWireframe = Material("models/wireframe")
    function self.ModelPanel.PostDrawModel(mdlpnl, ent)
        if ( self.ShowOriginPnl:GetChecked() ) then
            render.DrawLine(vector_origin, Vector(0, 0, 100), Color(0, 0, 255))
            render.DrawLine(vector_origin, Vector(0, 100, 0), Color(0, 255, 0))
            render.DrawLine(vector_origin, Vector(100, 0, 0), Color(255, 0, 0))
        end

        if ( self.ShowBBoxPnl:GetChecked() ) then
            local mins, maxs = ent:GetRenderBounds()
            matWireframe:SetVector("$color", Vector(1, 1, 1))
            render.SetMaterial(matWireframe)

            render.DrawBox(ent:GetPos(), ent:GetAngles(), mins, maxs)
        end
    end

    local controls = left:Add("Panel")
    controls:SetTall(64)
    controls:Dock(BOTTOM)

    local controlsAnim = controls:Add("Panel")
    controlsAnim:SetTall(20)
    controlsAnim:Dock(TOP)
    controlsAnim:DockMargin(0, 0, 0, 4)
    controlsAnim:MoveToBack()

    self.AnimTrack = controlsAnim:Add("DSlider")
    self.AnimTrack:Dock(FILL)
    self.AnimTrack:SetNotches(100)
    self.AnimTrack:SetTrapInside(true)
    self.AnimTrack:SetLockY(0.5)

    self.AnimPause = controlsAnim:Add("DImageButton")
    self.AnimPause:SetImage("icon16/control_pause_blue.png")
    self.AnimPause:SetStretchToFit(false)
    self.AnimPause:SetPaintBackground(true)
    self.AnimPause:SetIsToggle(true)
    self.AnimPause:SetToggle(false)
    self.AnimPause:Dock(LEFT)
    self.AnimPause:SetWide(32)

    local BestGuess = controls:Add("DImageButton")
    BestGuess:SetImage("icon32/wand.png")
    BestGuess:SetStretchToFit(false)
    BestGuess:SetPaintBackground(true)
    BestGuess.DoClick = function() self:BestGuessLayout() end
    BestGuess:Dock(LEFT)
    BestGuess:SetWide(50)
    BestGuess:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.best_guess"))

    local FullFrontal = controls:Add("DImageButton")
    FullFrontal:SetImage("icon32/hand_point_090.png")
    FullFrontal:SetStretchToFit(false)
    FullFrontal:SetPaintBackground(true)
    FullFrontal.DoClick = function() self:FullFrontalLayout() end
    FullFrontal:Dock(LEFT)
    FullFrontal:DockMargin(2, 0, 0, 0)
    FullFrontal:SetWide(50)
    FullFrontal:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.front"))

    local Above = controls:Add("DImageButton")
    Above:SetImage("icon32/hand_property.png")
    Above:SetStretchToFit(false)
    Above:SetPaintBackground(true)
    Above.DoClick = function() self:AboveLayout() end
    Above:Dock(LEFT)
    Above:DockMargin(2, 0, 0, 0)
    Above:SetWide(50)
    Above:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.above"))

    local Right = controls:Add("DImageButton")
    Right:SetImage("icon32/hand_point_180.png")
    Right:SetStretchToFit(false)
    Right:SetPaintBackground(true)
    Right.DoClick = function() self:RightLayout() end
    Right:Dock(LEFT)
    Right:DockMargin(2, 0, 0, 0)
    Right:SetWide(50)
    Right:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.right"))

    local Origin = controls:Add("DImageButton")
    Origin:SetImage("icon32/hand_point_090.png")
    Origin:SetStretchToFit(false)
    Origin:SetPaintBackground(true)
    Origin.DoClick = function() self:OriginLayout() end
    Origin:Dock(LEFT)
    Origin:DockMargin(2, 0, 0, 0)
    Origin:SetWide(50)
    Origin:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.center"))

    local Render = controls:Add("DButton")
    Render:SetText(marauth.language:Get("spawnmenu.iconeditor.render"))
    Render.DoClick = function() self:RenderIcon() end
    Render:Dock(RIGHT)
    Render:DockMargin(2, 0, 0, 0)
    Render:SetWide(50)
    Render:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.render_tip"))

    local Picker = controls:Add("DImageButton")
    Picker:SetImage("icon32/color_picker.png")
    Picker:SetStretchToFit(false)
    Picker:SetPaintBackground(true)
    Picker:Dock(RIGHT)
    Picker:DockMargin(2, 0, 0, 0)
    Picker:SetWide(50)
    Picker:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.picker_tip"))

    Picker.DoClick = function()
        self:SetVisible(false)

        util.worldpicker.Start(function(tr)
            self:SetVisible(true)
            if ( !IsValid(tr.Entity) ) then return end

            self:SetFromEntity(tr.Entity)
        end)
    end

    local right = self:Add("DPropertySheet")
    right:Dock(RIGHT)
    right:SetPadding(0)
    right:DockMargin(4, 0, 0, 0)
    right:SetWide(268)
    self.PropertySheet = right

    local anims = right:Add("Panel")
    anims:Dock(FILL)
    anims:DockPadding(2, 0, 2, 2)
    right:AddSheet("#smwidget.animations", anims, "icon16/monkey.png")

    self.AnimList = anims:Add("DListView")
    self.AnimList:AddColumn(marauth.language:Get("spawnmenu.iconeditor.column_name"))
    self.AnimList:Dock(FILL)
    self.AnimList:SetMultiSelect(false)
    self.AnimList:SetHideHeaders(true)

    self.AnimList.OnRowSelected = function(_, _, line)
        local ent = self.ModelPanel:GetEntity()
        if ( !IsValid(ent) ) then return end

        local speed = ent:GetPlaybackRate()
        ent:ResetSequence(line:GetColumnText(1))
        ent:SetCycle(0)
        ent:SetPlaybackRate(speed)
        if ( speed < 0 ) then ent:SetCycle(1) end
    end

    self.AnimList.OnRowRightClick = function(_, _, line)
        local menu = DermaMenu(false, line)
        menu:AddOption("#spawnmenu.menu.copy", function()
            SetClipboardText(line:GetColumnText(1))
        end):SetIcon("icon16/page_copy.png")

        menu:Open()
    end

    self.AnimSearch = anims:Add("DTextEntry")
    self.AnimSearch:Dock(TOP)
    self.AnimSearch:DockMargin(0, 0, 0, 2)
    self.AnimSearch:SetPlaceholderText("#spawnmenu.filter")

    self.AnimSearch.OnChange = function(p)
        local ent = self.ModelPanel:GetEntity()
        if ( !IsValid(ent) ) then return end

        self:FillAnimations(ent, p:GetText())
    end

    local pnl = right:Add("Panel")
    pnl:Dock(FILL)
    pnl:DockPadding(7, 0, 7, 7)

    self.BodygroupTab = right:AddSheet("#smwidget.bodygroups", pnl, "icon16/brick.png")

    self.BodyList = pnl:Add("DScrollPanel")
    self.BodyList:Dock(FILL)

    local settings = right:Add("Panel")
    settings:Dock(FILL)
    settings:DockPadding(7, 0, 7, 7)
    right:AddSheet("#smwidget.settings", settings, "icon16/cog.png")

    local bbox = settings:Add("DCheckBoxLabel")
    bbox:SetText(marauth.language:Get("spawnmenu.iconeditor.bounding_box"))
    bbox:Dock(TOP)
    bbox:DockMargin(0, 0, 0, 3)
    bbox:SetDark(true)
    bbox:SetCookieName("model_editor_bbox")
    self.ShowBBoxPnl = bbox

    local origin = settings:Add("DCheckBoxLabel")
    origin:SetText(marauth.language:Get("spawnmenu.iconeditor.origin"))
    origin:Dock(TOP)
    origin:SetDark(true)
    origin:SetCookieName("model_editor_origin")
    self.ShowOriginPnl = origin

    local playSpeed = settings:Add("DNumSlider")
    playSpeed:SetText(marauth.language:Get("spawnmenu.iconeditor.playback_speed"))
    playSpeed:Dock(TOP)
    playSpeed:SetValue(1)
    playSpeed:SetMinMax(-1, 2)
    playSpeed:SetDark(true)

    playSpeed.OnValueChanged = function(s, value)
        self.ModelPanel:GetEntity():SetPlaybackRate(value)
    end

    local moveSpeed = settings:Add("DNumSlider")
    moveSpeed:SetText(marauth.language:Get("spawnmenu.iconeditor.move_speed"))
    moveSpeed:Dock(TOP)
    moveSpeed:SetMinMax(0.5, 8)
    moveSpeed:SetValue(1)
    moveSpeed:SetDark(true)

    moveSpeed.OnValueChanged = function(p)
        self.ModelPanel:SetMovementScale(p:GetValue())
    end

    moveSpeed:SetCookieName("iconeditor_movespeed")

    local angle = settings:Add("DTextEntry")
    angle:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.entity_angles"))
    angle:Dock(TOP)
    angle:DockMargin(0, 0, 0, 3)
    angle:SetZPos(100)

    angle.OnChange = function(p)
        self.ModelPanel:GetEntity():SetAngles(Angle(p:GetText()))
    end

    self.TargetAnglePanel = angle

    local camAngle = settings:Add("DTextEntry")
    camAngle:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.camera_angles"))
    camAngle:Dock(TOP)
    camAngle:DockMargin(0, 0, 0, 3)
    camAngle:SetZPos(101)

    camAngle.OnChange = function(p)
        self.ModelPanel:SetLookAng(Angle(p:GetText()))
    end

    self.TargetCamAnglePanel = camAngle

    local camPos = settings:Add("DTextEntry")
    camPos:SetTooltip(marauth.language:Get("spawnmenu.iconeditor.camera_position"))
    camPos:Dock(TOP)
    camPos:DockMargin(0, 0, 0, 3)
    camPos:SetZPos(102)

    camPos.OnChange = function(p)
        self.ModelPanel:SetCamPos(Vector(p:GetText()))
    end

    self.TargetCamPosPanel = camPos

    local camFov = settings:Add("DNumSlider")
    camFov:SetText(marauth.language:Get("spawnmenu.iconeditor.camera_fov"))
    camFov:Dock(TOP)
    camFov:DockMargin(0, 0, 0, 3)
    camFov:SetZPos(103)
    camFov:SetMinMax(0.001, 179)
    camFov:SetDark(true)

    camFov.OnValueChanged = function(p)
        self.ModelPanel:SetFOV(p:GetValue())
    end

    self.TargetCamFOVPanel = camFov

    local copypasteCam = settings:Add("Panel")
    copypasteCam:SetTall(20)
    copypasteCam:Dock(TOP)
    copypasteCam:SetZPos(104)
    copypasteCam:DockMargin(0, 0, 0, 4)

    local copy = copypasteCam:Add("DButton")
    copy:Dock(FILL)
    copy:SetText(marauth.language:Get("spawnmenu.iconeditor.copy_camera"))
    copy:DockMargin(0, 0, 3, 0)

    copy.DoClick = function() SetClipboardText(util.TableToJSON({
        pos = self.ModelPanel:GetCamPos(),
        ang = self.ModelPanel:GetLookAng(),
        fov = self.ModelPanel:GetFOV(),
        mdl_ang = self.ModelPanel:GetEntity():GetAngles(),
    })) end

    local paste = copypasteCam:Add("DTextEntry")
    paste:SetWide(140)
    paste:Dock(RIGHT)
    paste:SetPlaceholderText(marauth.language:Get("spawnmenu.iconeditor.paste_camera"))

    paste.OnChange = function(p)
        local tabl = util.JSONToTable(p:GetText())
        if ( tabl ) then
            self.ModelPanel:SetCamPos(tabl.pos)
            self.ModelPanel:SetLookAng(tabl.ang)
            self.ModelPanel:SetFOV(tabl.fov)
            self.ModelPanel:GetEntity():SetAngles(tabl.mdl_ang)
        end

        p:SetText("")
    end

    local labels = { marauth.language:Get("spawnmenu.iconeditor.pitch"), marauth.language:Get("spawnmenu.iconeditor.yaw"), marauth.language:Get("spawnmenu.iconeditor.roll") }
    for i = 1, 3 do
        local rotate45 = settings:Add("DButton")
        rotate45:SetText(marauth.language:Get("spawnmenu.iconeditor.rotate", labels[i]))
        rotate45:Dock(TOP)
        rotate45:DockMargin(0, 0, 0, 3)
        rotate45:SetZPos(110 + i)

        rotate45.DoClick = function()
            local aang = self.ModelPanel:GetEntity():GetAngles()
            aang[i] = aang[i] + 45
            self.ModelPanel:GetEntity():SetAngles(aang)
        end

        rotate45.DoRightClick = function()
            local aang = self.ModelPanel:GetEntity():GetAngles()
            aang[i] = aang[i] - 45
            self.ModelPanel:GetEntity():SetAngles(aang)
        end
    end
end

--- Moves the animation list selection up or down on arrow-key presses.
---@realm client
---@param code number Key code that was pressed.
function PANEL:OnKeyCodePressed(code)
    if ( code != KEY_UP and code != KEY_DOWN ) then return end

    local line = self.AnimList:GetSelectedLine()
    if ( !line ) then return end

    local direction = code == KEY_UP and -1 or 1

    line = self.AnimList:GetLine(line + direction)
    if ( !IsValid(line) ) then return end

    self.AnimList:ClearSelection()
    self.AnimList:SelectItem(line)
end

--- Applies the default directional and ambient lighting setup to the model preview.
---@realm client
function PANEL:SetDefaultLighting()
    self.ModelPanel:SetAmbientLight(Color(255 * 0.3, 255 * 0.3, 255 * 0.3))

    self.ModelPanel:SetDirectionalLight(BOX_FRONT,  Color(255 * 1.3, 255 * 1.3, 255 * 1.3))
    self.ModelPanel:SetDirectionalLight(BOX_BACK,   Color(255 * 0.2, 255 * 0.2, 255 * 0.2))
    self.ModelPanel:SetDirectionalLight(BOX_RIGHT,  Color(255 * 0.2, 255 * 0.2, 255 * 0.2))
    self.ModelPanel:SetDirectionalLight(BOX_LEFT,   Color(255 * 0.2, 255 * 0.2, 255 * 0.2))
    self.ModelPanel:SetDirectionalLight(BOX_TOP,    Color(255 * 2.3, 255 * 2.3, 255 * 2.3))
    self.ModelPanel:SetDirectionalLight(BOX_BOTTOM, Color(255 * 0.1, 255 * 0.1, 255 * 0.1))
end

--- Positions the camera using the engine's automatic spawnicon framing guess.
---@realm client
function PANEL:BestGuessLayout()
    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    local pos = ent:GetPos()
    local ang = ent:GetAngles()

    local tab = PositionSpawnIcon(ent, pos, true)

    ent:SetAngles(ang)

    if ( tab ) then
        self.ModelPanel:SetCamPos(tab.origin)
        self.ModelPanel:SetFOV(tab.fov)
        self.ModelPanel:SetLookAng(tab.angles)
    end
end

--- Positions the camera to face the model head-on from the front.
---@realm client
function PANEL:FullFrontalLayout()
    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    local campos = ent:GetPos() + Vector(-200, 0, 0)

    self.ModelPanel:SetCamPos(campos)
    self.ModelPanel:SetFOV(45)
    self.ModelPanel:SetLookAng((campos * -1):Angle())
end

--- Positions the camera directly above the model looking down.
---@realm client
function PANEL:AboveLayout()
    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    local campos = ent:GetPos() + Vector(0, 0, 200)

    self.ModelPanel:SetCamPos(campos)
    self.ModelPanel:SetFOV(45)
    self.ModelPanel:SetLookAng((campos * -1):Angle())
end

--- Positions the camera to the right side of the model.
---@realm client
function PANEL:RightLayout()
    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    local campos = ent:GetPos() + Vector(0, 200, 0)

    self.ModelPanel:SetCamPos(campos)
    self.ModelPanel:SetFOV(45)
    self.ModelPanel:SetLookAng((campos * -1):Angle())
end

--- Positions the camera at the model's origin point.
---@realm client
function PANEL:OriginLayout()
    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    self.ModelPanel:SetCamPos(ent:GetPos() + vector_origin)
    self.ModelPanel:SetFOV(45)
    self.ModelPanel:SetLookAng(Angle(0, -180, 0))
end

--- Per-frame update: syncs the entity's eye target, the settings text fields, and advances animation playback.
---@realm client
---@param ent Entity The preview model entity.
function PANEL:UpdateEntity(ent)
    ent:SetEyeTarget(self.ModelPanel:GetCamPos())

    if ( IsValid(self.TargetAnglePanel) and !self.TargetAnglePanel:IsEditing() and !self.TargetAnglePanel:IsHovered() ) then
        self.TargetAnglePanel:SetText(tostring(ent:GetAngles()))
    end

    if ( IsValid(self.TargetCamAnglePanel) and !self.TargetCamAnglePanel:IsEditing() and !self.TargetCamAnglePanel:IsHovered() ) then
        self.TargetCamAnglePanel:SetText(tostring(self.ModelPanel:GetLookAng()))
    end

    if ( IsValid(self.TargetCamPosPanel) and !self.TargetCamPosPanel:IsEditing() and !self.TargetCamPosPanel:IsHovered() ) then
        self.TargetCamPosPanel:SetText(tostring(self.ModelPanel:GetCamPos()))
    end

    if ( IsValid(self.TargetCamFOVPanel) and !self.TargetCamFOVPanel:IsEditing() and !self.TargetCamFOVPanel:IsHovered() ) then
        self.TargetCamFOVPanel:SetValue(self.ModelPanel:GetFOV())
    end

    if ( self.AnimTrack:GetDragging() ) then
        ent:SetCycle(self.AnimTrack:GetSlideX())
        self.AnimPause:SetToggle(true)
    elseif ( ent:GetCycle() != self.AnimTrack:GetSlideX() ) then
        local cyc = ent:GetCycle()
        if ( cyc < 0 ) then cyc = cyc + 1 end
        self.AnimTrack:SetSlideX(cyc)
    end

    if ( !self.AnimPause:GetToggle() ) then
        ent:FrameAdvance(FrameTime())
    end
end

--- Re-renders the spawnicon thumbnail using the current camera settings.
---@realm client
function PANEL:RenderIcon()
    self.SpawnIcon:RebuildSpawnIconEx({
        ent     = self.ModelPanel:GetEntity(),
        cam_pos = self.ModelPanel:GetCamPos(),
        cam_ang = self.ModelPanel:GetLookAng(),
        cam_fov = self.ModelPanel:GetFOV(),
    })
end

--- Loads a spawnicon into the editor, sizing the window and preview to match.
---@realm client
---@param icon Panel The SpawnIcon panel being edited.
function PANEL:SetIcon(icon)
    if ( !IsValid(icon) ) then return end

    local model = icon:GetModelName()
    self:SetOrigin(icon)

    self.SpawnIcon:SetSize(icon:GetSize())
    self.SpawnIcon:InvalidateLayout(true)

    local w, h = icon:GetSize()
    if ( w / h < 1 ) then
        self:SetSize(700, 502 + 400)
        self.LeftPanel:SetWide(400)
    elseif ( w / h > 1 ) then
        self:SetSize(900, 502 - 100)
        self.LeftPanel:SetWide(600)
    else
        self:SetSize(700, 502)
        self.LeftPanel:SetWide(400)
    end

    if ( !model or model == "" ) then
        self:SetModel("error.mdl")
        self.SpawnIcon:SetSpawnIcon(icon:GetIconName())
        self:SetCustomIcon(true)
    else
        self:SetModel(model)
        self.SpawnIcon:SetModel(model, icon:GetSkinID(), icon:GetBodyGroup())
        self:SetCustomIcon(false)
    end

    if ( IsValid(g_SpawnMenu) ) then g_SpawnMenu:SetHangOpen(true) end
end

--- Rebuilds the model preview, animation list and lighting for the current model.
---@realm client
function PANEL:Refresh()
    CloseDermaMenus()

    if ( !self:GetModel() ) then return end

    self.ModelPanel:SetModel(self:GetModel())
    self.ModelPanel.LayoutEntity = function() self:UpdateEntity(self.ModelPanel:GetEntity()) end

    local ent = self.ModelPanel:GetEntity()
    if ( !IsValid(ent) ) then return end

    ent:SetSkin(self.SpawnIcon:GetSkinID())
    ent:SetBodyGroups(self.SpawnIcon:GetBodyGroup())
    ent:SetLOD(0)

    self:BestGuessLayout()
    self:FillAnimations(ent, self.AnimSearch:GetText())
    self:SetDefaultLighting()
end

--- Populates the animation list and bodygroup/skin sliders for an entity, optionally filtered.
---@realm client
---@param ent Entity The preview model entity.
---@param filter? string Case-insensitive substring filter for sequence names.
function PANEL:FillAnimations(ent, filter)
    self.AnimList:Clear()

    local sequences = {}
    for i = 0, ent:GetSequenceCount() - 1 do
        local seq = ent:GetSequenceName(i)
        if ( !seq ) then continue end

        seq = string.lower(seq)

        if ( filter and !string.find(seq:lower(), filter:lower(), 1, true) ) then continue end

        table.insert(sequences, seq)
    end

    for _, v in SortedPairsByValue(sequences) do
        self.AnimList:AddLine(v)
    end

    self.BodyList:Clear()
    local newItems = 0

    if ( ent:SkinCount() > 1 ) then
        local skinSlider = self.BodyList:Add("DNumSlider")
        skinSlider:Dock(TOP)
        skinSlider:DockMargin(0, 0, 0, 3)
        skinSlider:SetText(marauth.language:Get("spawnmenu.iconeditor.skin"))
        skinSlider:SetDark(true)
        skinSlider:SetDecimals(0)
        skinSlider:SetMinMax(0, ent:SkinCount() - 1)
        skinSlider:SetValue(ent:GetSkin())

        skinSlider.OnValueChanged = function(s, newVal)
            newVal = math.Round(newVal)
            ent:SetSkin(newVal)

            if ( IsValid(self:GetOrigin()) ) then self:GetOrigin():SkinChanged(newVal) end

            if ( !self:GetCustomIcon() ) then
                self.SpawnIcon:SetModel(self.SpawnIcon:GetModelName(), newVal, self.SpawnIcon:GetBodyGroup())
            end
        end

        newItems = newItems + 1
    end

    for k = 0, ent:GetNumBodyGroups() - 1 do
        if ( ent:GetBodygroupCount(k) <= 1 ) then continue end

        local bgSlider = self.BodyList:Add("DNumSlider")
        bgSlider:Dock(TOP)
        bgSlider:DockMargin(0, 0, 0, 3)
        bgSlider:SetDark(true)
        bgSlider:SetDecimals(0)
        bgSlider:SetText(ent:GetBodygroupName(k))
        bgSlider:SetMinMax(0, ent:GetBodygroupCount(k) - 1)
        bgSlider:SetValue(ent:GetBodygroup(k))
        bgSlider.BodyGroupID = k

        bgSlider.OnValueChanged = function(s, newVal)
            newVal = math.Round(newVal)
            ent:SetBodygroup(s.BodyGroupID, newVal)

            if ( IsValid(self:GetOrigin()) ) then self:GetOrigin():BodyGroupChanged(s.BodyGroupID, newVal) end

            if ( !self:GetCustomIcon() ) then
                self.SpawnIcon:SetBodyGroup(s.BodyGroupID, newVal)
                self.SpawnIcon:SetModel(self.SpawnIcon:GetModelName(), self.SpawnIcon:GetSkinID(), self.SpawnIcon:GetBodyGroup())
            end
        end

        newItems = newItems + 1
    end

    if ( newItems > 0 ) then
        self.BodygroupTab.Tab:SetVisible(true)
    else
        self.BodygroupTab.Tab:SetVisible(false)
    end

    self.PropertySheet.tabScroller:InvalidateLayout()
end

--- Sets the editor's model, skin and bodygroups from an existing entity.
---@realm client
---@param ent Entity Entity to copy model data from.
function PANEL:SetFromEntity(ent)
    if ( !IsValid(ent) ) then return end

    local bodyStr = ""
    for i = 0, 8 do
        bodyStr = bodyStr .. math.min(ent:GetBodygroup(i) or 0, 9)
    end

    self.SpawnIcon:SetModel(ent:GetModel(), ent:GetSkin(), bodyStr)
    self:SetModel(ent:GetModel())
    self:Refresh()
end

vgui.Register("IconEditor", PANEL, "DFrame")
