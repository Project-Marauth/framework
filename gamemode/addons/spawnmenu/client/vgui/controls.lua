--- All inline controls used by ControlPanel (color picker, numpad binder, rope material, list box, preset combo + editor). Mirror of `sandbox/spawnmenu/controls/*.lua` collapsed into one file for the marauth addon.
---@realm client

list.Set("RopeMaterials", "#ropematerial.rope",     "cable/rope")
list.Set("RopeMaterials", "#ropematerial.cable",    "cable/cable2")
list.Set("RopeMaterials", "#ropematerial.xbeam",    "cable/xbeam")
list.Set("RopeMaterials", "#ropematerial.laser",    "cable/redlaser")
list.Set("RopeMaterials", "#ropematerial.electric", "cable/blue_elec")
list.Set("RopeMaterials", "#ropematerial.physbeam", "cable/physbeam")
list.Set("RopeMaterials", "#ropematerial.hydra",    "cable/hydra")

-- ---------------------------------------------------------------------------
-- RopeMaterial
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    function PANEL:Init()
        self:SetItemWidth(0.14)
        self:SetItemHeight(0.3)
        self:SetAutoHeight(true)

        for k, v in pairs(list.Get("RopeMaterials")) do
            self:AddMaterial(k, v)
        end
    end

    function PANEL:Paint(w, h)
        marauth.render.Draw(4, 0, 0, w, h, Color(128, 128, 128, 255))
    end

    vgui.Register("RopeMaterial", PANEL, "MatSelect")
end

-- ---------------------------------------------------------------------------
-- CtrlNumPad
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    AccessorFunc(PANEL, "m_ConVar1", "ConVar1")
    AccessorFunc(PANEL, "m_ConVar2", "ConVar2")

    function PANEL:Init()
        self.NumPad1 = vgui.Create("DBinder", self)
        self.Label1 = vgui.Create("DLabel", self)
        self.Label1:SetDark(true)

        self.NumPad2 = vgui.Create("DBinder", self)
        self.Label2 = vgui.Create("DLabel", self)
        self.Label2:SetDark(true)

        self:SetPaintBackground(false)
        self:SetHeight(200)
    end

    function PANEL:SetLabel1(txt) if ( txt ) then self.Label1:SetText(txt) end end
    function PANEL:SetLabel2(txt) if ( txt ) then self.Label2:SetText(txt) end end

    --- Binds the first numpad binder to a console variable.
    ---@realm client
    ---@param cvar string ConVar the first binder writes to.
    function PANEL:SetConVar1(cvar)
        self.NumPad1:SetConVar(cvar)
        self.m_ConVar1 = cvar
    end

    --- Binds the second numpad binder to a console variable.
    ---@realm client
    ---@param cvar string ConVar the second binder writes to.
    function PANEL:SetConVar2(cvar)
        self.NumPad2:SetConVar(cvar)
        self.m_ConVar2 = cvar
    end

    --- Returns the key bound by the first binder, or KEY_NONE if unbound.
    ---@realm client
    ---@return number key The bound key code.
    function PANEL:GetValue1()
        if ( !self.m_ConVar1 or !IsValid(self.NumPad1) ) then return KEY_NONE end

        return self.NumPad1:GetValue()
    end

    --- Returns the key bound by the second binder, or KEY_NONE if unbound.
    ---@realm client
    ---@return number key The bound key code.
    function PANEL:GetValue2()
        if ( !self.m_ConVar2 or !IsValid(self.NumPad2) ) then return KEY_NONE end

        return self.NumPad2:GetValue()
    end

    function PANEL:PerformLayout()
        self:SetTall(70)

        self.NumPad1:InvalidateLayout(true)
        self.NumPad1:SetSize(110, 50)

        if ( self.m_ConVar2 ) then
            self.NumPad2:InvalidateLayout(true)
            self.NumPad2:SetSize(110, 50)
        end

        if ( !self.m_ConVar2 ) then
            self.Label1:SizeToContents()

            self.NumPad2:SetVisible(false)
            self.Label2:SetVisible(false)

            self.NumPad1:CenterHorizontal(0.5)
            self.NumPad1:AlignTop(20)

            self.Label1:CenterHorizontal()
            self.Label1:AlignTop(0)
        else
            self.Label1:SizeToContents()
            self.Label2:SizeToContents()

            self.NumPad2:SetVisible(true)
            self.Label2:SetVisible(true)

            self.NumPad1:CenterHorizontal(0.25)
            self.Label1:CenterHorizontal(0.25)
            self.NumPad1:AlignTop(20)

            self.NumPad2:CenterHorizontal(0.75)
            self.Label2:CenterHorizontal(0.75)
            self.NumPad2:AlignTop(20)
            self.Label2:AlignTop(0)
        end
    end

    vgui.Register("CtrlNumPad", PANEL, "DPanel")
end

-- ---------------------------------------------------------------------------
-- CtrlColor
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    function PANEL:Init()
        self.Mixer = vgui.Create("DColorMixer", self)
        self.Mixer:Dock(FILL)
        self:SetTall(245)
    end

    function PANEL:PerformLayout(x, y)
        local targetWidth = 272
        local s = math.max((self:GetWide() - targetWidth) / 2, 0)
        self.Mixer:DockMargin(s, 8, s, 0)

        self.OldMixerW = self.OldMixerW or self.Mixer:GetWide()

        local colorRows = math.ceil(#self.Mixer.Palette:GetChildren() / 3)
        local bSize = math.floor(self:GetWide() / colorRows)
        self.Mixer.Palette:SetButtonSize(math.min(bSize, 17))
    end

    function PANEL:Paint() end

    function PANEL:SetLabel(text) self.Mixer:SetLabel(text) end
    function PANEL:SetConVarR(cvar) self.Mixer:SetConVarR(cvar) end
    function PANEL:SetConVarG(cvar) self.Mixer:SetConVarG(cvar) end
    function PANEL:SetConVarB(cvar) self.Mixer:SetConVarB(cvar) end
    function PANEL:SetConVarA(cvar) self.Mixer:SetConVarA(cvar) end
    function PANEL:GetConVarR() return self.Mixer:GetConVarR() end
    function PANEL:GetConVarG() return self.Mixer:GetConVarG() end
    function PANEL:GetConVarB() return self.Mixer:GetConVarB() end
    function PANEL:GetConVarA() return self.Mixer:GetConVarA() end

    vgui.Register("CtrlColor", PANEL, "DPanel")
end

-- ---------------------------------------------------------------------------
-- CtrlListBox
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    function PANEL:Init()
        self.ConVars = {}
        self.Options = {}
    end

    --- Adds a selectable option that applies a set of console variable values.
    ---@realm client
    ---@param strName string Display name of the option.
    ---@param tabConVars table Map of ConVar name to value applied on selection.
    function PANEL:AddOption(strName, tabConVars)
        self:AddChoice(strName, tabConVars)

        for k in pairs(tabConVars) do
            self.ConVars[k] = 1
        end
    end

    --- Applies the selected option's console variable values.
    ---@realm client
    ---@param index number Index of the selected option.
    ---@param value string Display text of the selected option.
    ---@param data table Map of ConVar name to value for the selection.
    function PANEL:OnSelect(index, value, data)
        for k, v in pairs(data) do
            RunConsoleCommand(k, tostring(v))
        end
    end

    function PANEL:Think()
        self:CheckConVarChanges()
    end

    function PANEL:ConVarsChanged()
        for k in pairs(self.ConVars) do
            if ( self[k] == nil ) then return true end
            if ( self[k] != GetConVarString(k) ) then return true end
        end

        return false
    end

    function PANEL:CheckForMatch(cvars)
        if ( table.IsEmpty(cvars) ) then return false end

        for k, v in pairs(cvars) do
            if ( tostring(v) != GetConVarString(k) ) then return false end
        end

        return true
    end

    function PANEL:CheckConVarChanges()
        if ( !self:ConVarsChanged() ) then return end

        for k in pairs(self.ConVars) do
            self[k] = GetConVarString(k)
        end

        for k, v in pairs(self.Data) do
            if ( self:CheckForMatch(v) ) then
                self:SetText(self:GetOptionText(k))
                return
            end
        end
    end

    vgui.Register("CtrlListBox", PANEL, "DComboBox")
end

-- ---------------------------------------------------------------------------
-- PresetEditor + ControlPresets
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    AccessorFunc(PANEL, "m_strType",        "Type")
    AccessorFunc(PANEL, "m_ConVars",        "ConVars")
    AccessorFunc(PANEL, "m_PresetControl",  "PresetControl")

    function PANEL:Init()
        self:SetSize(450, 350)
        self:SetMinWidth(450)
        self:SetMinHeight(350)
        self:SetSizable(true)
        self:SetTitle("#preset.editor")
        self:DockPadding(6, 29, 6, 6)

        local pnlTop = vgui.Create("Panel", self)
        pnlTop:Dock(FILL)
        pnlTop:DockMargin(0, 0, 0, 5)

        self.PresetList = vgui.Create("DListView", pnlTop)
        self.PresetList:Dock(LEFT)
        self.PresetList:DockMargin(0, 0, 5, 0)
        self.PresetList:SetWide(150)
        self.PresetList:SetMultiSelect(false)
        self.PresetList:SetSortable(false)
        self.PresetList.OnRowSelected = function(s, idx, pnl) self:OnPresetSelected(pnl) end

        local pnlEditor = vgui.Create("DPanel", pnlTop)
        pnlEditor:Dock(FILL)

        self.pnlDetails = vgui.Create("DProperties", pnlEditor)
        self.pnlDetails:Dock(FILL)
        self.pnlDetails:DockMargin(5, 5, 5, 5)

        local pnlModify = vgui.Create("Panel", pnlEditor)
        pnlModify:Dock(BOTTOM)
        pnlModify:SetTall(20)
        pnlModify:DockMargin(5, 0, 5, 5)

        local btnDelete = vgui.Create("DButton", pnlModify)
        btnDelete.DoClick = function() self:Delete() end
        btnDelete:SetTooltip("#preset.delete")
        btnDelete:SetImage("icon16/bin.png")
        btnDelete:SetText("")
        btnDelete:Dock(RIGHT)
        btnDelete:SetWide(25)
        btnDelete:SetEnabled(false)

        self.txtRename = vgui.Create("DTextEntry", pnlModify)
        self.txtRename:Dock(FILL)
        self.txtRename:SetEnabled(false)
        self.txtRename:SetTooltip("#preset.rename")

        local btnRename = vgui.Create("DButton", pnlModify)
        btnRename:SetTooltip("#preset.save")
        btnRename:SetImage("icon16/disk.png")
        btnRename:SetText("")
        btnRename:Dock(RIGHT)
        btnRename:DockMargin(5, 0, 5, 0)
        btnRename:SetWide(24)
        btnRename.DoClick = function() self:SaveChanges() end
        btnRename:SetEnabled(false)

        local bottom = vgui.Create("Panel", self)
        bottom:Dock(BOTTOM)
        bottom:SetTall(30)

        self.pnlAdd = vgui.Create("DPanel", bottom)
        self.pnlAdd:Dock(FILL)
        self.pnlAdd:DockPadding(5, 5, 5, 5)
        self.pnlAdd:DockMargin(0, 0, 5, 0)

        self.txtName = vgui.Create("DTextEntry", self.pnlAdd)
        self.txtName:SetTooltip("#preset.addnew_field")
        self.txtName:Dock(FILL)
        self.txtName:DockMargin(0, 0, 5, 0)
        self.txtName.OnChange = function(s) self.btnAdd:SetEnabled(s:GetText():Trim() != "") end

        self.btnAdd = vgui.Create("DButton", self.pnlAdd)
        self.btnAdd:SetText("#preset.addnew")
        self.btnAdd:Dock(RIGHT)
        self.btnAdd:SetEnabled(false)
        self.btnAdd.DoClick = function() self:Add() end

        local pnlClose = vgui.Create("DPanel", bottom)
        pnlClose:Dock(RIGHT)
        pnlClose:SetWide(100)
        pnlClose:DockPadding(5, 5, 5, 5)

        local btnCloseIt = vgui.Create("DButton", pnlClose)
        btnCloseIt:SetText("#preset.close")
        btnCloseIt:Dock(FILL)
        btnCloseIt.DoClick = function() self:Remove() end
    end

    --- Sets the preset group this editor manages and refreshes the list.
    ---@realm client
    ---@param strType string Preset group name.
    function PANEL:SetType(strType)
        self.m_strType = strType
        self.PresetList:AddColumn(self:GetType())
        self:Update()
    end

    --- Populates the detail editor with the selected preset's console variables.
    ---@realm client
    ---@param item Panel The selected list-view line.
    function PANEL:OnPresetSelected(item)
        local name = item:GetValue(1)

        self.txtRename:SetText(name)
        for _, pnl in ipairs(self.txtRename:GetParent():GetChildren()) do pnl:SetEnabled(true) end

        self.pnlDetails:Clear()

        for cvar, val in SortedPairs(item:GetTable().Data) do
            local Row = self.pnlDetails:CreateRow(name, cvar:lower())

            if ( tonumber(val) != nil and false ) then
                Row:Setup("Float", { min = 0, max = 1000 })
                Row:SetValue(val)
            else
                Row:Setup("Generic")
            end

            Row:SetValue(val)
            Row.__Value = val
            Row.DataChanged = function(s, value) Row.__Value = value end
        end
    end

    --- Rebuilds the preset list from saved presets for the current group.
    ---@realm client
    function PANEL:Update()
        self.PresetList:Clear()
        self.pnlDetails:Clear()
        self.txtRename:SetText("")

        local Presets = presets.GetTable(self:GetType())
        local sortedPresets, i = {}, 1
        for name in pairs(Presets) do
            sortedPresets[i] = name
            i = i + 1
        end

        table.sort(sortedPresets)

        for _, name in ipairs(sortedPresets) do
            local item = self.PresetList:AddLine(name)
            item.Data = Presets[name]
        end
    end

    --- Selects the list line matching the given preset name.
    ---@realm client
    ---@param name string Preset name to select.
    function PANEL:SelectPresetByName(name)
        for _, line in pairs(self.PresetList:GetLines()) do
            if ( line:GetValue(1) != name ) then continue end

            self.PresetList:SelectItem(line)
        end
    end

    --- Deletes the currently selected preset.
    ---@realm client
    function PANEL:Delete()
        if ( !self.PresetList:GetSelectedLine() or !IsValid(self.PresetList:GetLine(self.PresetList:GetSelectedLine())) ) then return end

        local selected = self.PresetList:GetLine(self.PresetList:GetSelectedLine()):GetValue(1):Trim()
        if ( selected == "" ) then return end

        presets.Remove(self:GetType(), selected)
        self:Update()

        if ( self:GetPresetControl() ) then self:GetPresetControl():Update() end
    end

    --- Renames a preset and saves the edited console variable values under the new name.
    ---@realm client
    ---@param selected string Current preset name.
    ---@param toName string New preset name.
    function PANEL:SaveChangesInternal(selected, toName)
        local tabValues = {}
        local cat = self.pnlDetails:GetCategory(selected)

        for _, v in pairs(self:GetConVars()) do
            if ( cat:GetRow(v:lower()) ) then
                tabValues[v:lower()] = cat:GetRow(v:lower()).__Value
            end
        end

        presets.Rename(self:GetType(), selected, toName)
        presets.Add(self:GetType(), toName, tabValues)

        self:Update()
        self.txtRename:SetText("")
        self:SelectPresetByName(toName)

        if ( self:GetPresetControl() ) then self:GetPresetControl():Update() end
    end

    --- Validates the rename field and saves changes, prompting on overwrite.
    ---@realm client
    function PANEL:SaveChanges()
        if ( !self.PresetList:GetSelectedLine() or !IsValid(self.PresetList:GetLine(self.PresetList:GetSelectedLine())) ) then return end

        local selected = self.PresetList:GetLine(self.PresetList:GetSelectedLine()):GetValue(1):Trim()
        if ( selected == "" ) then return end

        local toName = self.txtRename:GetValue():Trim()
        if ( !toName or toName == "" ) then presets.BadNameAlert() return end

        if ( presets.Exists(self:GetType(), toName) and selected != toName ) then
            presets.OverwritePresetPrompt(function() self:SaveChangesInternal(selected, toName) end)
            return
        end

        self:SaveChangesInternal(selected, toName)
    end

    --- Saves the current console variable values as a new preset.
    ---@realm client
    ---@param toName string Name for the new preset.
    function PANEL:InternalAdd(toName)
        local tabValues = {}
        for _, v in pairs(self:GetConVars()) do
            tabValues[v] = GetConVarString(v:lower())
        end

        presets.Add(self:GetType(), toName, tabValues)
        self:Update()
        self.txtName:SetText("")
        self:SelectPresetByName(toName)

        if ( self:GetPresetControl() ) then self:GetPresetControl():Update() end
    end

    --- Validates the new-preset name field and adds it, prompting on overwrite.
    ---@realm client
    function PANEL:Add()
        if ( !self:GetConVars() ) then return end

        local toName = self.txtName:GetValue():Trim()
        if ( !toName or toName == "" ) then presets.BadNameAlert() return end

        if ( presets.Exists(self:GetType(), toName) ) then
            presets.OverwritePresetPrompt(function() self:InternalAdd(toName) end)
            return
        end

        self:InternalAdd(toName)
    end

    vgui.Register("PresetEditor", PANEL, "DFrame")
end

do
    local PANEL = {}

    function PANEL:Init()
        self.DropDown = vgui.Create("DComboBox", self)
        self.DropDown.OnSelect = function(dropdown, index, value, data) self:OnSelect(index, value, data) end
        self.DropDown:SetText(marauth.language:Get("spawnmenu.controls.presets"))
        self.DropDown:Dock(FILL)

        self.Button = vgui.Create("DImageButton", self)
        self.Button.DoClick = function() self:OpenPresetEditor() end
        self.Button:Dock(RIGHT)
        self.Button:SetToolTip("#preset.edit")
        self.Button:SetImage("icon16/wrench.png")
        self.Button:SetStretchToFit(false)
        self.Button:SetSize(20, 20)
        self.Button:DockMargin(0, 0, 0, 0)

        self.AddButton = vgui.Create("DImageButton", self)
        self.AddButton.DoClick = function()
            if ( !IsValid(self) ) then return end

            self:QuickSavePreset()
        end

        self.AddButton:Dock(RIGHT)
        self.AddButton:SetToolTip("#preset.add")
        self.AddButton:SetImage("icon16/add.png")
        self.AddButton:SetStretchToFit(false)
        self.AddButton:SetSize(20, 20)
        self.AddButton:DockMargin(2, 0, 0, 0)

        self:SetTall(20)

        self.Options = {}
        self.ConVars = {}
    end

    --- Sets the label text of the preset control.
    ---@realm client
    ---@param strName string Label text.
    function PANEL:SetLabel(strName)
        self.Label:SetText(strName)
    end

    --- Adds a built-in option to the preset dropdown.
    ---@realm client
    ---@param strName string Display name of the option.
    ---@param data table Map of ConVar name to value applied on selection.
    function PANEL:AddOption(strName, data)
        self.DropDown:AddChoice(strName, data)
        self.Options[strName] = data
    end

    --- Merges a table of built-in options into the preset control.
    ---@realm client
    ---@param options? table Map of option name to ConVar data table.
    function PANEL:SetOptions(options)
        if ( options ) then
            table.Merge(self.Options, options)
        end
    end

    --- Applies the selected preset's console variable values.
    ---@realm client
    ---@param index number Index of the selected option.
    ---@param value string Display text of the selected option.
    ---@param data table Map of ConVar name to value for the selection.
    function PANEL:OnSelect(index, value, data)
        if ( !data ) then return end

        for k, v in pairs(data) do
            RunConsoleCommand(k, v)
        end
    end

    --- Saves the current console variable values as a preset under the given name.
    ---@realm client
    ---@param text string Name for the new preset.
    function PANEL:QuickSaveInternal(text)
        local tabValues = {}
        for _, v in pairs(self:GetConVars()) do
            tabValues[v] = GetConVarString(v)
        end

        presets.Add(self.m_strPreset, text, tabValues)
        self:Update()
    end

    --- Prompts the user for a name and quick-saves the current settings as a preset.
    ---@realm client
    function PANEL:QuickSavePreset()
        Derma_StringRequest("#preset.saveas_title", "#preset.saveas_desc", "", function(text)
            if ( !text or text:Trim() == "" ) then presets.BadNameAlert() return end

            if ( presets.Exists(self.m_strPreset, text) ) then
                presets.OverwritePresetPrompt(function() self:QuickSaveInternal(text) end)
                return
            end

            self:QuickSaveInternal(text)
        end)
    end

    --- Opens the full preset editor window for this control's preset group.
    ---@realm client
    function PANEL:OpenPresetEditor()
        if ( !self.m_strPreset ) then return end

        self.Window = vgui.Create("PresetEditor")
        self.Window:MakePopup()
        self.Window:Center()
        self.Window:SetType(self.m_strPreset)
        self.Window:SetConVars(self:GetConVars())
        self.Window:SetPresetControl(self)
    end

    --- Registers a console variable tracked by this preset control.
    ---@realm client
    ---@param convar string ConVar name to track.
    function PANEL:AddConVar(convar)
        table.insert(self.ConVars, convar)
    end

    --- Returns the list of console variables tracked by this control.
    ---@realm client
    ---@return table convars Array of ConVar names.
    function PANEL:GetConVars()
        return self.ConVars
    end

    --- Sets the preset group and reloads the dropdown.
    ---@realm client
    ---@param strName string Preset group name.
    function PANEL:SetPreset(strName)
        self.m_strPreset = strName
        self:ReloadPresets()
    end

    --- Rebuilds the dropdown from built-in options and saved presets.
    ---@realm client
    function PANEL:ReloadPresets()
        self:Clear()

        for name, data in pairs(self.Options) do
            self:AddOption(name, data)
        end

        local Presets = presets.GetTable(self.m_strPreset)
        local sortedPresets, i = {}, 1
        for name in pairs(Presets) do
            sortedPresets[i] = name
            i = i + 1
        end

        table.sort(sortedPresets)

        for _, name in ipairs(sortedPresets) do
            self.DropDown:AddChoice(name, Presets[name])
        end
    end

    function PANEL:Update()
        self:ReloadPresets()
    end

    function PANEL:Clear()
        self.DropDown:Clear()
    end

    vgui.Register("ControlPresets", PANEL, "Panel")
end
