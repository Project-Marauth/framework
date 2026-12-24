--- ControlPanel VGUI: a thin layer between the spawnmenu and DForm. Tool BuildCPanel functions are passed an instance of this and expected to call its helpers. Ported from `sandbox/spawnmenu/controlpanel.lua` with minimal changes.
---@realm client

local PANEL = {}

AccessorFunc(PANEL, "m_bInitialized", "Initialized")

function PANEL:Init()
    self:SetInitialized(false)
end

--- Removes every child control from the panel.
---@realm client
function PANEL:ClearControls()
    self:Clear()
end

--- Returns the panel that controls should be parented to (this panel itself).
---@realm client
---@return Panel
function PANEL:GetEmbeddedPanel()
    return self
end

--- Adds a single child panel as a full-width item and re-lays out.
---@realm client
---@param pnl Panel The panel to add.
function PANEL:AddPanel(pnl)
    self:AddItem(pnl, nil)
    self:InvalidateLayout()
end

--- Creates a MatSelect material gallery bound to a console variable.
---@realm client
---@param strConVar string ConVar the selection writes to.
---@param tblOptions? table Map of name to material path (or array of paths).
---@param bAutoStretch? boolean Whether the gallery auto-sizes its height.
---@param iWidth? number Item width in pixels.
---@param iHeight? number Item height in pixels.
---@return Panel matSelect The created MatSelect panel.
function PANEL:MatSelect(strConVar, tblOptions, bAutoStretch, iWidth, iHeight)
    local MatSelect = vgui.Create("MatSelect", self)
    Derma_Hook(MatSelect.List, "Paint", "Paint", "Panel")

    MatSelect:SetConVar(strConVar)

    if ( bAutoStretch != nil ) then MatSelect:SetAutoHeight(bAutoStretch) end
    if ( iWidth != nil ) then MatSelect:SetItemWidth(iWidth) end
    if ( iHeight != nil ) then MatSelect:SetItemHeight(iHeight) end

    if ( tblOptions != nil ) then
        for k, v in pairs(tblOptions) do
            local nam = isnumber(k) and v or k
            MatSelect:AddMaterial(nam, v)
        end
    end

    self:AddPanel(MatSelect)

    return MatSelect
end

--- Creates a rope material picker bound to a console variable.
---@realm client
---@param strConVar string ConVar the selection writes to.
---@return Panel ctrl The created RopeMaterial panel.
function PANEL:RopeSelect(strConVar)
    local ctrl = vgui.Create("RopeMaterial", self)
    ctrl:SetConVar(strConVar)
    self:AddPanel(ctrl)

    return ctrl
end

--- Creates a PropSelect model gallery bound to a console variable.
---@realm client
---@param label string Display label for the gallery.
---@param strConVar string ConVar the selection writes to.
---@param mdlList table Map of name to model path, or to a table with `model`/`skin` fields.
---@param height? number Number of rows to display.
---@return Panel propSelect The created PropSelect panel.
function PANEL:PropSelect(label, strConVar, mdlList, height)
    local PropSelect = vgui.Create("PropSelect", self)

    PropSelect:SetConVar(strConVar)
    PropSelect.Label:SetText(label or "")
    PropSelect.Height = height or 2

    local _, firstVal = next(mdlList)
    if ( istable(firstVal) and isstring(firstVal.model) ) then
        local tmp = {}
        for k, v in SortedPairsByMemberValue(mdlList, "model") do
            tmp[k] = v.model:lower() .. (v.skin or 0)
        end

        for k in SortedPairsByValue(tmp) do
            local v = mdlList[k]
            PropSelect:AddModelEx(k, v.model, v.skin or 0)
        end
    else
        for k, v in SortedPairs(mdlList) do
            PropSelect:AddModel(k, v)
        end
    end

    self:AddPanel(PropSelect)

    return PropSelect
end

--- Creates a preset combo box for the given preset group and console variables.
---@realm client
---@param group string Preset group name presets are saved under.
---@param cvarlist table Map of ConVar name to default value.
---@return Panel preset The created ControlPresets panel.
function PANEL:ToolPresets(group, cvarlist)
    local preset = vgui.Create("ControlPresets", self)

    preset:SetPreset(group)
    preset:AddOption("#preset.default", cvarlist)

    for k in pairs(cvarlist) do
        preset:AddConVar(k)
    end

    self:AddItem(preset)

    return preset
end

--- Creates a key binder panel with one or two numpad binders.
---@realm client
---@param label1 string Label for the first binder.
---@param convar1 string ConVar the first binder writes to.
---@param label2? string Label for the optional second binder.
---@param convar2? string ConVar the optional second binder writes to.
---@return Panel binder The created CtrlNumPad panel.
function PANEL:KeyBinder(label1, convar1, label2, convar2)
    local binder = vgui.Create("CtrlNumPad", self)

    binder:SetLabel1(label1)
    binder:SetConVar1(convar1)

    if ( label2 != nil and convar2 != nil ) then
        binder:SetLabel2(label2)
        binder:SetConVar2(convar2)
    end

    self:AddPanel(binder)

    return binder
end

--- Creates a color mixer bound to per-channel console variables.
---@realm client
---@param label string Display label for the picker.
---@param convarR string ConVar for the red channel.
---@param convarG string ConVar for the green channel.
---@param convarB string ConVar for the blue channel.
---@param convarA? string ConVar for the alpha channel.
---@return Panel color The created CtrlColor panel.
function PANEL:ColorPicker(label, convarR, convarG, convarB, convarA)
    local color = vgui.Create("CtrlColor", self)

    color:Dock(TOP)
    color:SetLabel(label)
    color:SetConVarR(convarR)
    color:SetConVarG(convarG)
    color:SetConVarB(convarB)

    if ( convarA != nil ) then
        color:SetConVarA(convarA)
    else
        color:SetConVarA(nil)
    end

    self:AddPanel(color)

    return color
end

--- Creates a labeled list box that runs console commands on selection.
---@realm client
---@param label string Display label shown above the list.
---@param choices? table Map of option name to ConVar data table.
---@return Panel cbox The created CtrlListBox panel.
---@return Panel labelPnl The created label panel.
function PANEL:ComboBoxMulti(label, choices)
    local labelPnl = vgui.Create("DLabel", self)
    labelPnl:SetText(label)
    labelPnl:SetDark(true)

    local cbox = vgui.Create("CtrlListBox", self)
    cbox:SetHeight(25)
    cbox:Dock(TOP)

    if ( choices ) then
        for k, v in pairs(choices) do
            cbox:AddOption(k, v)
        end
    end

    self:AddItem(labelPnl, cbox)

    return cbox, labelPnl
end

--- Populates the panel from a tool definition table by calling its build function.
---@realm client
---@param Table table Tool definition with `Text` and optional `ControlPanelBuildFunction`.
function PANEL:FillViaTable(Table)
    self:SetInitialized(true)
    self:SetName(Table.Text)

    if ( Table.ControlPanelBuildFunction ) then
        Table.ControlPanelBuildFunction(self)
    end
end

--- Populates the panel by invoking the given build function with this panel.
---@realm client
---@param func function Build function called with this panel as its argument.
function PANEL:FillViaFunction(func)
    func(self)
end

--- Applies generic control values (label, collapsed state) from a data table.
---@realm client
---@param data table Data table with optional `label` and `closed` fields.
function PANEL:ControlValues(data)
    if ( data.label ) then
        self:SetLabel(data.label)
    end

    if ( data.closed ) then
        self:SetExpanded(false)
    end
end

--- Creates and adds a control of the named type from a data table, dispatching on the control name.
---@realm client
---@param control string Control type name (header, textbox, slider, combobox, color, etc.).
---@param data table Configuration data for the control.
---@return Panel|nil ctrl The created control panel, or nil for controls that add nothing.
function PANEL:AddControl(control, data)
    data = table.LowerKeyNames(data)
    local original = control
    control = string.lower(control)

    if ( control == "header" ) then
        if ( data.description ) then
            return self:Help(marauth.language:Translate(data.description))
        end

        return
    end

    if ( control == "textbox" ) then
        return self:TextEntry(marauth.language:Translate(data.label or marauth.language:Get("spawnmenu.control.untitled")), data.command)
    end

    if ( control == "label" ) then
        return self:Help(marauth.language:Translate(data.text))
    end

    if ( control == "checkbox" or control == "toggle" ) then
        local ctrl = self:CheckBox(marauth.language:Translate(data.label or marauth.language:Get("spawnmenu.control.untitled")), data.command)

        if ( data.help ) then
            self:ControlHelp(data.label .. ".help")
        end

        return ctrl
    end

    if ( control == "slider" ) then
        local decimals = 0
        if ( data.type and string.lower(data.type) == "float" ) then decimals = 2 end

        local ctrl = self:NumSlider(marauth.language:Translate(data.label or marauth.language:Get("spawnmenu.control.untitled")), data.command, data.min or 0, data.max or 100, decimals)

        if ( data.help ) then
            self:ControlHelp(data.label .. ".help")
        end

        if ( data.default ) then
            ctrl:SetDefaultValue(data.default)
        end

        return ctrl
    end

    if ( control == "propselect" ) then
        local ctrl = vgui.Create("PropSelect", self)
        ctrl:ControlValues(data)
        self:AddPanel(ctrl)
        return ctrl
    end

    if ( control == "matselect" ) then
        local ctrl = vgui.Create("MatSelect", self)
        ctrl:ControlValues(data)
        self:AddPanel(ctrl)
        Derma_Hook(ctrl.List, "Paint", "Paint", "Panel")
        return ctrl
    end

    if ( control == "ropematerial" ) then
        local ctrl = vgui.Create("RopeMaterial", self)
        ctrl:SetConVar(data.convar)
        self:AddPanel(ctrl)
        return ctrl
    end

    if ( control == "button" ) then
        local ctrl = vgui.Create("DButton", self)
        if ( data.command ) then
            function ctrl:DoClick() marauth.client:ConCommand(data.command) end
        end

        ctrl:SetText(marauth.language:Translate(data.label or data.text or marauth.language:Get("spawnmenu.control.no_label")))
        self:AddPanel(ctrl)
        return ctrl
    end

    if ( control == "numpad" ) then
        local ctrl = vgui.Create("CtrlNumPad", self)
        ctrl:SetConVar1(data.command)
        ctrl:SetConVar2(data.command2)
        ctrl:SetLabel1(data.label)
        ctrl:SetLabel2(data.label2)
        self:AddPanel(ctrl)
        return ctrl
    end

    if ( control == "color" ) then
        local ctrl = vgui.Create("CtrlColor", self)
        ctrl:SetLabel(data.label)
        ctrl:SetConVarR(data.red)
        ctrl:SetConVarG(data.green)
        ctrl:SetConVarB(data.blue)
        ctrl:SetConVarA(data.alpha)
        self:AddPanel(ctrl)
        return ctrl
    end

    if ( control == "combobox" ) then
        if ( tostring(data.menubutton) == "1" ) then
            local ctrl = vgui.Create("ControlPresets", self)
            ctrl:SetPreset(data.folder)

            if ( data.options ) then
                for k, v in pairs(data.options) do
                    ctrl:AddOption(k, v)
                end
            end

            if ( data.cvars ) then
                for _, v in pairs(data.cvars) do
                    ctrl:AddConVar(v)
                end
            end

            self:AddPanel(ctrl)
            return ctrl
        end

        control = "listbox"
    end

    if ( control == "listbox" ) then
        if ( data.height ) then
            local ctrl = vgui.Create("DListView")
            ctrl:SetMultiSelect(false)
            ctrl:AddColumn(marauth.language:Translate(data.label or marauth.language:Get("spawnmenu.control.unknown")))

            if ( data.options ) then
                for k, v in pairs(data.options) do
                    local line = ctrl:AddLine(k)
                    line.data = v

                    for ck, cv in pairs(line.data) do
                        if ( GetConVarString(ck) == tostring(cv) ) then
                            line:SetSelected(true)
                        end
                    end
                end
            end

            ctrl:SetTall(data.height)
            ctrl:SortByColumn(1, false)

            function ctrl:OnRowSelected(LineID, Line)
                for k, v in pairs(Line.data) do
                    RunConsoleCommand(k, v)
                end
            end

            self:AddItem(ctrl)
            return ctrl
        end

        local left = vgui.Create("DLabel", self)
        left:SetText(data.label)
        left:SetDark(true)

        local ctrl = vgui.Create("CtrlListBox", self)
        ctrl:SetHeight(25)
        ctrl:Dock(TOP)

        if ( data.options ) then
            for k, v in pairs(data.options) do
                ctrl:AddOption(k, v)
            end
        end

        self:AddItem(left, ctrl)
        return ctrl
    end

    if ( control == "materialgallery" ) then
        local ctrl = vgui.Create("MatSelect", self)

        ctrl:SetItemWidth(data.width or 32)
        ctrl:SetItemHeight(data.height or 32)
        ctrl:SetNumRows(data.rows or 4)
        ctrl:SetConVar(data.convar or nil)

        Derma_Hook(ctrl.List, "Paint", "Paint", "Panel")

        for name, tab in pairs(data.options) do
            local mat = tab.material
            local value = tab.value
            tab.material = nil
            tab.value = nil
            ctrl:AddMaterialEx(name, mat, value, tab)
        end

        self:AddPanel(ctrl)
        return ctrl
    end

    local ctrl = vgui.Create(original, self)
    if ( !ctrl ) then
        ctrl = vgui.Create(control, self)
    end

    if ( ctrl ) then
        if ( ctrl.ControlValues ) then
            ctrl:ControlValues(data)
        end

        self:AddPanel(ctrl)
        return ctrl
    end

    MsgN("UNHANDLED CONTROL: ", control)
    PrintTable(data)
    MsgN("\n\n")
end

vgui.Register("ControlPanel", PANEL, "DForm")
