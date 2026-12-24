--- Spawnmenu creation-tab content panels and shared icon types. Consolidates `sandbox/spawnmenu/creationmenu/content/{content,contentcontainer,contentheader,contenticon,contentsearch,contentsidebar,contentsidebartoolbox,postprocessicon}.lua` into one file.
---@realm client

-- ---------------------------------------------------------------------------
-- ContentHeader (DLabelEditable based label used between sections in lists)
-- ---------------------------------------------------------------------------
surface.CreateFont("ContentHeader", {
    font   = "Helvetica",
    size   = 50,
    weight = 1000,
})

do
    local PANEL = {}

    function PANEL:Init()
        self:SetFont("ContentHeader")
        self:SetBright(true)
        self:SetExpensiveShadow(2, Color(0, 0, 0, 130))

        self:SetSize(64, 64)

        self.OwnLine = true
        self:SetAutoStretch(true)
    end

    function PANEL:PerformLayout()
        self:SizeToContents()
    end

    function PANEL:SizeToContents()
        local w = self:GetContentSize()

        if ( IsValid(self:GetParent()) ) then
            w = math.min(w, self:GetParent():GetWide() - 32)
        end

        self:SetSize(math.max(w, 64) + 16, 64)
    end

    function PANEL:ToTable(bigtable)
        table.insert(bigtable, { type = "header", text = self:GetText() })
    end

    function PANEL:Copy()
        local copy = vgui.Create("ContentHeader", self:GetParent())
        copy:SetText(self:GetText())
        copy:CopyBounds(self)

        return copy
    end

    function PANEL:PaintOver(w, h)
        self:DrawSelections()
    end

    function PANEL:OnLabelTextChanged(txt)
        hook.Run("SpawnlistContentChanged")
        return txt
    end

    function PANEL:IsEnabled()
        return !IsValid(self:GetParent()) or !self:GetParent().GetReadOnly or !self:GetParent():GetReadOnly()
    end

    function PANEL:DoRightClick()
        local pCanvas = self:GetSelectionCanvas()
        if ( IsValid(pCanvas) and pCanvas:NumSelectedChildren() > 0 and self:IsSelected() ) then
            return hook.Run("SpawnlistOpenGenericMenu", pCanvas)
        end

        self:OpenMenu()
    end

    function PANEL:UpdateColours(skin)
        if ( self:GetHighlight() ) then return self:SetTextStyleColor(skin.Colours.Label.Highlight) end
        if ( self:GetBright() ) then return self:SetTextStyleColor(skin.Colours.Label.Bright) end
        if ( self:GetDark() ) then return self:SetTextStyleColor(skin.Colours.Label.Dark) end

        return self:SetTextStyleColor(skin.Colours.Label.Default)
    end

    function PANEL:OpenMenu()
        if ( IsValid(self:GetParent()) and self:GetParent().GetReadOnly and self:GetParent():GetReadOnly() ) then return end

        local menu = DermaMenu()
        menu:AddOption("#spawnmenu.menu.delete", function() self:Remove() hook.Run("SpawnlistContentChanged") end):SetIcon("icon16/bin_closed.png")
        menu:Open()
    end

    vgui.Register("ContentHeader", PANEL, "DLabelEditable")
end

spawnmenu.AddContentType("header", function(container, obj)
    if ( !obj.text or !isstring(obj.text) ) then return end

    local label = vgui.Create("ContentHeader", container)
    label:SetText(obj.text)

    container:Add(label)

    return label
end)

-- ---------------------------------------------------------------------------
-- ContentIcon (the 128x128 spawnable item button)
-- ---------------------------------------------------------------------------
do
    AddCSLuaFile()

    local PANEL = {}

    local matOverlay_Normal           = Material("gui/ContentIcon-normal.png")
    local matOverlay_Hovered          = Material("gui/ContentIcon-hovered.png")
    local matOverlay_AdminOnly        = Material("icon16/shield.png")
    local matOverlay_NPCWeapon        = Material("icon16/monkey.png")
    local matOverlay_NPCWeaponSelected = Material("icon16/monkey_tick.png")

    AccessorFunc(PANEL, "m_Color",       "Color")
    AccessorFunc(PANEL, "m_Type",        "ContentType")
    AccessorFunc(PANEL, "m_SpawnName",   "SpawnName")
    AccessorFunc(PANEL, "m_NPCWeapon",   "NPCWeapon")
    AccessorFunc(PANEL, "m_bAdminOnly",  "AdminOnly")
    AccessorFunc(PANEL, "m_bIsNPCWeapon","IsNPCWeapon")

    --- Opens the shared right-click menu for a content icon: copy spawn name, any per-icon extra options, and a delete entry when the parent list is editable.
    ---@realm client
    function PANEL:OpenGenericSpawnmenuRightClickMenu()
        local menu = DermaMenu()

        if ( self:GetSpawnName() and self:GetSpawnName() != "" ) then
            menu:AddOption("#spawnmenu.menu.copy", function() SetClipboardText(self:GetSpawnName()) end):SetIcon("icon16/page_copy.png")
        end

        if ( isfunction(self.OpenMenuExtra) ) then
            self:OpenMenuExtra(menu)
        end

        hook.Run("SpawnmenuIconMenuOpen", menu, self, self:GetContentType())

        if ( !IsValid(self:GetParent()) or !self:GetParent().GetReadOnly or !self:GetParent():GetReadOnly() ) then
            menu:AddSpacer()

            menu:AddOption("#spawnmenu.menu.delete", function()
                self:Remove()
                hook.Run("SpawnlistContentChanged")
            end):SetIcon("icon16/bin_closed.png")
        end

        menu:Open()
    end

    function PANEL:Init()
        self:SetPaintBackground(false)
        self:SetSize(128, 128)
        self:SetText("")
        self:SetDoubleClickingEnabled(false)

        self.Image = self:Add("DImage")
        self.Image:SetPos(3, 3)
        self.Image:SetSize(128 - 6, 128 - 6)
        self.Image:SetVisible(false)

        self.Border = 0
    end

    --- Sets the icon's display name, also using it as the tooltip.
    ---@realm client
    ---@param name string The nice name shown under the icon.
    function PANEL:SetName(name)
        self.m_NiceName = name
        self.m_DisplayName = marauth.language:Translate(name)
        self:SetTooltip(self.m_DisplayName)
    end

    --- Sets the icon material, falling back to the VGUI entities path when the requested material is missing.
    ---@realm client
    ---@param name string The material path to display.
    function PANEL:SetMaterial(name)
        self.m_MaterialName = name

        local mat = Material(name)

        if ( !mat or mat:IsError() ) then
            name = name:Replace("entities/", "VGUI/entities/")
            name = name:Replace(".png", "")
            mat = Material(name)
        end

        if ( !mat or mat:IsError() ) then return end

        self.Image:SetMaterial(mat)
    end

    function PANEL:DoRightClick()
        local pCanvas = self:GetSelectionCanvas()
        if ( IsValid(pCanvas) and pCanvas:NumSelectedChildren() > 0 and self:IsSelected() ) then
            return hook.Run("SpawnlistOpenGenericMenu", pCanvas)
        end

        self:OpenMenu()
    end

    function PANEL:DoClick() end
    function PANEL:OpenMenu() end
    function PANEL:OnDepressionChanged(b) end

    local shadowColor = Color(0, 0, 0, 200)
    local function DrawTextShadow(text, x, y)
        draw.SimpleText(text, "DermaDefault", x + 1, y + 1, shadowColor)
        draw.SimpleText(text, "DermaDefault", x, y, color_white)
    end

    function PANEL:Paint(w, h)
        if ( self.Depressed and !self.Dragging ) then
            if ( self.Border != 8 ) then
                self.Border = 8
                self:OnDepressionChanged(true)
            end
        else
            if ( self.Border != 0 ) then
                self.Border = 0
                self:OnDepressionChanged(false)
            end
        end

        render.PushFilterMag(TEXFILTER.ANISOTROPIC)
        render.PushFilterMin(TEXFILTER.ANISOTROPIC)

        self.Image:PaintAt(3 + self.Border, 3 + self.Border, 128 - 8 - self.Border * 2, 128 - 8 - self.Border * 2)

        render.PopFilterMin()
        render.PopFilterMag()

        surface.SetDrawColor(255, 255, 255, 255)

        local drawText = false
        if ( !dragndrop.IsDragging() and (self:IsHovered() or self.Depressed or self:IsChildHovered()) ) then
            surface.SetMaterial(matOverlay_Hovered)
        else
            surface.SetMaterial(matOverlay_Normal)
            drawText = true
        end

        surface.DrawTexturedRect(self.Border, self.Border, w - self.Border * 2, h - self.Border * 2)

        if ( self:GetAdminOnly() ) then
            surface.SetMaterial(matOverlay_AdminOnly)
            surface.DrawTexturedRect(self.Border + 8, self.Border + 8, 16, 16)
        end

        if ( self:GetIsNPCWeapon() ) then
            surface.SetMaterial(matOverlay_NPCWeapon)

            if ( self:GetSpawnName() == GetConVarString("gmod_npcweapon") ) then
                surface.SetMaterial(matOverlay_NPCWeaponSelected)
            end

            surface.DrawTexturedRect(w - self.Border - 24, self.Border + 8, 16, 16)
        end

        self:ScanForNPCWeapons()

        if ( drawText ) then
            local buffere = self.Border + 10

            local px, py = self:LocalToScreen(buffere, 0)
            local pw, ph = self:LocalToScreen(w - buffere, h)
            render.SetScissorRect(px, py, pw, ph, true)

            surface.SetFont("DermaDefault")
            local tW, tH = surface.GetTextSize(self.m_DisplayName)

            local x = w / 2 - tW / 2
            if ( tW > (w - buffere * 2) ) then
                local mx = self:ScreenToLocal(input.GetCursorPos())
                local diff = tW - w + buffere * 2

                x = buffere + math.Remap(math.Clamp(mx, 0, w), 0, w, 0, -diff)
            end

            DrawTextShadow(self.m_DisplayName, x, h - tH - 9)

            render.SetScissorRect(0, 0, 0, 0, false)
        end
    end

    function PANEL:ScanForNPCWeapons()
        if ( self.HasScanned ) then return end

        self.HasScanned = true

        for _, v in pairs(list.Get("NPCUsableWeapons")) do
            if ( v.class == self:GetSpawnName() ) then
                self:SetIsNPCWeapon(true)
                break
            end
        end
    end

    function PANEL:PaintOver(w, h)
        self:DrawSelections()
    end

    function PANEL:ToTable(bigtable)
        table.insert(bigtable, {
            type      = self:GetContentType(),
            nicename  = self.m_NiceName,
            material  = self.m_MaterialName,
            admin     = self:GetAdminOnly(),
            spawnname = self:GetSpawnName(),
            weapon    = self:GetNPCWeapon(),
        })
    end

    function PANEL:Copy()
        local copy = vgui.Create("ContentIcon", self:GetParent())

        copy:SetContentType(self:GetContentType())
        copy:SetSpawnName(self:GetSpawnName())
        copy:SetName(self.m_NiceName)
        copy:SetMaterial(self.m_MaterialName)
        copy:SetNPCWeapon(self:GetNPCWeapon())
        copy:SetAdminOnly(self:GetAdminOnly())
        copy:CopyBase(self)
        copy.DoClick = self.DoClick
        copy.OpenMenu = self.OpenMenu
        copy.OpenMenuExtra = self.OpenMenuExtra
        copy:SetTooltip(self:GetTooltip())

        return copy
    end

    vgui.Register("ContentIcon", PANEL, "DButton")
end

--- Built-in content types: entity, vehicle, npc, weapon. They funnel client clicks to the corresponding gm_spawn* concommands, which are admin-gated server-side.
---@realm client
---@param container Panel The content container the icon is added to.
---@param obj table Icon descriptor with material, nicename, spawnname and admin fields.
---@return Panel|nil icon The created ContentIcon, or nil if the descriptor is invalid.
spawnmenu.AddContentType("entity", function(container, obj)
    if ( !obj.material or !obj.nicename or !obj.spawnname ) then return end

    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType("entity")
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename)
    icon:SetMaterial(obj.material)
    icon:SetAdminOnly(obj.admin)
    icon:SetColor(Color(205, 92, 92, 255))

    local toolTip = marauth.language:Translate(language.GetPhrase(obj.nicename))
    local ENTinfo = scripted_ents.Get(obj.spawnname)
    if ( !ENTinfo ) then ENTinfo = list.GetEntry("SpawnableEntities", obj.spawnname) end

    if ( ENTinfo ) then
        local extra = ""
        if ( ENTinfo.Information and ENTinfo.Information != "" ) then extra = extra .. "\n" .. marauth.language:Translate(ENTinfo.Information) end
        if ( ENTinfo.Author and ENTinfo.Author != "" ) then extra = extra .. "\n" .. language.GetPhrase("entityinfo.author") .. " " .. ENTinfo.Author end
        if ( #extra > 0 ) then toolTip = toolTip .. "\n" .. extra end
    end

    icon:SetTooltip(toolTip)

    icon.DoClick = function()
        RunConsoleCommand("gm_spawnsent", obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenuExtra = function(self, menu)
        menu:AddOption("#spawnmenu.menu.spawn_with_toolgun", function()
            RunConsoleCommand("gmod_tool", "creator")
            RunConsoleCommand("creator_type", "0")
            RunConsoleCommand("creator_name", obj.spawnname)
        end):SetIcon("icon16/brick_add.png")
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    if ( IsValid(container) ) then container:Add(icon) end

    return icon
end)

--- Vehicle content type: builds a ContentIcon that spawns the vehicle through `gm_spawnvehicle`.
---@realm client
---@param container Panel The content container the icon is added to.
---@param obj table Icon descriptor with material, nicename, spawnname and admin fields.
---@return Panel|nil icon The created ContentIcon, or nil if the descriptor is invalid.
spawnmenu.AddContentType("vehicle", function(container, obj)
    if ( !obj.material or !obj.nicename or !obj.spawnname ) then return end

    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType("vehicle")
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename)
    icon:SetMaterial(obj.material)
    icon:SetAdminOnly(obj.admin)
    icon:SetColor(Color(0, 0, 0, 255))

    local toolTip = marauth.language:Translate(language.GetPhrase(obj.nicename))
    local VehInfo = list.GetEntry("Vehicles", obj.spawnname)
    if ( VehInfo ) then
        local extra = ""
        if ( VehInfo.Information and VehInfo.Information != "" ) then extra = extra .. "\n" .. marauth.language:Translate(VehInfo.Information) end
        if ( VehInfo.Author and VehInfo.Author != "" ) then extra = extra .. "\n" .. language.GetPhrase("entityinfo.author") .. " " .. VehInfo.Author end
        if ( #extra > 0 ) then toolTip = toolTip .. "\n" .. extra end
    end

    icon:SetTooltip(toolTip)

    icon.DoClick = function()
        RunConsoleCommand("gm_spawnvehicle", obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenuExtra = function(self, menu)
        menu:AddOption("#spawnmenu.menu.spawn_with_toolgun", function()
            RunConsoleCommand("gmod_tool", "creator")
            RunConsoleCommand("creator_type", "1")
            RunConsoleCommand("creator_name", obj.spawnname)
        end):SetIcon("icon16/brick_add.png")
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    if ( IsValid(container) ) then container:Add(icon) end

    return icon
end)

local gmod_npcweapon = GetConVar("gmod_npcweapon") or CreateConVar("gmod_npcweapon", "", { FCVAR_ARCHIVE, FCVAR_USERINFO }, "Overrides the weapon all spawnmenu NPCs will spawn with. Set to \"\" to not override.")

--- NPC content type: builds a ContentIcon that spawns the NPC (optionally with a weapon) through `gmod_spawnnpc`.
---@realm client
---@param container Panel The content container the icon is added to.
---@param obj table Icon descriptor with material, nicename, spawnname, weapon and admin fields.
---@return Panel|nil icon The created ContentIcon, or nil if the descriptor is invalid.
spawnmenu.AddContentType("npc", function(container, obj)
    if ( !obj.material or !obj.nicename or !obj.spawnname ) then return end

    if ( !obj.weapon ) then obj.weapon = {} end

    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType("npc")
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename)
    icon:SetMaterial(obj.material)
    icon:SetAdminOnly(obj.admin)
    icon:SetNPCWeapon(obj.weapon)
    icon:SetColor(Color(244, 164, 96, 255))

    local toolTip = marauth.language:Translate(language.GetPhrase(obj.nicename))
    local NPCinfo = scripted_ents.Get(obj.spawnname)
    if ( !NPCinfo ) then NPCinfo = list.GetEntry("NPC", obj.spawnname) end

    if ( NPCinfo ) then
        local extra = ""
        if ( NPCinfo.Information and NPCinfo.Information != "" ) then extra = extra .. "\n" .. marauth.language:Translate(NPCinfo.Information) end
        if ( NPCinfo.Author and NPCinfo.Author != "" ) then extra = extra .. "\n" .. language.GetPhrase("entityinfo.author") .. " " .. NPCinfo.Author end
        if ( #extra > 0 ) then toolTip = toolTip .. "\n" .. extra end
    end

    icon:SetTooltip(toolTip)

    icon.DoClick = function()
        local weapon = table.Random(obj.weapon) or ""
        if ( gmod_npcweapon:GetString() != "" ) then weapon = gmod_npcweapon:GetString() end

        RunConsoleCommand("gmod_spawnnpc", obj.spawnname, weapon)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenuExtra = function(self, menu)
        local creatorOption = menu:AddOption("#spawnmenu.menu.spawn_with_toolgun", function()
            RunConsoleCommand("gmod_tool", "creator")
            RunConsoleCommand("creator_type", "2")
            RunConsoleCommand("creator_name", obj.spawnname)
            RunConsoleCommand("creator_override", "")
        end)

        creatorOption:SetIcon("icon16/brick_add.png")

        if ( table.IsEmpty(obj.weapon) ) then return end

        local creatorMenu = creatorOption:AddSubMenu()
        local wepMenu, swg = menu:AddSubMenu("#spawnmenu.menu.spawn_with_weapon")
        swg:SetIcon("icon16/gun.png")

        local function addWeps(menu1, menu2, weps)
            if ( table.Count(weps) < 1 ) then return end

            menu1:AddSpacer()

            for title, info in SortedPairs(weps) do
                menu1:AddOption(title, function() RunConsoleCommand("gmod_spawnnpc", obj.spawnname, info.class) end):SetIcon(info.icon)
            end

            menu2:AddSpacer()

            for title, info in SortedPairs(weps) do
                menu2:AddOption(title, function()
                    RunConsoleCommand("gmod_tool", "creator")
                    RunConsoleCommand("creator_type", "2")
                    RunConsoleCommand("creator_name", obj.spawnname)
                    RunConsoleCommand("creator_override", info.class)
                end):SetIcon(info.icon)
            end
        end

        local weaps = {}
        for _, class in pairs(obj.weapon) do
            if ( class == "" ) then continue end

            weaps[language.GetPhrase(class)] = { class = class, icon = "icon16/gun.png" }
        end

        addWeps(wepMenu, creatorMenu, weaps)

        weaps = { ["#menubar.npcs.noweapon"] = { class = "none", icon = "icon16/cross.png" } }
        addWeps(wepMenu, creatorMenu, weaps)

        local groupedWeps = {}
        local CustomIcons = list.Get("ContentCategoryIcons")
        for _, v in pairs(list.Get("NPCUsableWeapons")) do
            if ( table.HasValue(obj.weapon, v.class) ) then continue end

            local cat = (v.category or ""):lower()
            groupedWeps[cat] = groupedWeps[cat] or {}
            groupedWeps[cat][language.GetPhrase(v.title)] = { class = v.class, icon = CustomIcons[v.category or ""] or "icon16/gun.png" }
        end

        for _, items in SortedPairs(groupedWeps) do
            addWeps(wepMenu, creatorMenu, items)
        end
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    if ( IsValid(container) ) then container:Add(icon) end

    return icon
end)

--- Weapon content type: builds a ContentIcon that gives the weapon on click (`gm_giveswep`) or spawns it on middle-click (`gm_spawnswep`).
---@realm client
---@param container Panel The content container the icon is added to.
---@param obj table Icon descriptor with material, nicename, spawnname and admin fields.
---@return Panel|nil icon The created ContentIcon, or nil if the descriptor is invalid.
spawnmenu.AddContentType("weapon", function(container, obj)
    if ( !obj.material or !obj.nicename or !obj.spawnname ) then return end

    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType("weapon")
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename)
    icon:SetMaterial(obj.material)
    icon:SetAdminOnly(obj.admin)
    icon:SetColor(Color(135, 206, 250, 255))

    local toolTip = marauth.language:Translate(language.GetPhrase(obj.nicename))
    local SWEPinfo = weapons.Get(obj.spawnname)
    if ( !SWEPinfo ) then SWEPinfo = list.GetEntry("Weapon", obj.spawnname) end

    if ( SWEPinfo ) then
        if ( SWEPinfo.Purpose and SWEPinfo.Purpose != "" ) then toolTip = toolTip .. "\n" .. marauth.language:Translate(SWEPinfo.Purpose) end
        if ( SWEPinfo.Instructions and SWEPinfo.Instructions != "" ) then toolTip = toolTip .. "\n" .. marauth.language:Translate(SWEPinfo.Instructions) end
        if ( SWEPinfo.Author and SWEPinfo.Author != "" ) then toolTip = toolTip .. "\n" .. language.GetPhrase("entityinfo.author") .. " " .. SWEPinfo.Author end
    end

    toolTip = toolTip .. "\n\n" .. language.GetPhrase("spawnmenu.mmb_weapons")

    icon:SetTooltip(toolTip)

    icon.DoClick = function()
        RunConsoleCommand("gm_giveswep", obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.DoMiddleClick = function()
        RunConsoleCommand("gm_spawnswep", obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenuExtra = function(self, menu)
        menu:AddOption("#spawnmenu.menu.spawn_with_toolgun", function()
            RunConsoleCommand("gmod_tool", "creator")
            RunConsoleCommand("creator_type", "3")
            RunConsoleCommand("creator_name", obj.spawnname)
        end):SetIcon("icon16/brick_add.png")

        if ( self:GetIsNPCWeapon() ) then
            local opt = menu:AddOption("#spawnmenu.menu.use_as_npc_gun", function() RunConsoleCommand("gmod_npcweapon", self:GetSpawnName()) end)
            if ( self:GetSpawnName() == GetConVarString("gmod_npcweapon") ) then
                opt:SetIcon("icon16/monkey_tick.png")
            else
                opt:SetIcon("icon16/monkey.png")
            end
        end
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    if ( IsValid(container) ) then container:Add(icon) end

    return icon
end)

-- ---------------------------------------------------------------------------
-- PostProcessIcon
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    function PANEL:Init()
        self:SetPaintBackground(false)
        self:SetSize(128, 128)
        self:SetText("")
    end

    function PANEL:OnDepressionChanged(b)
        if ( IsValid(self.checkbox) ) then
            self.checkbox:SetVisible(!b)
        end
    end

    --- Configures the post-process icon from a PostProcess list entry, wiring up its click handler and optional convar checkbox.
    ---@realm client
    ---@param name string The PostProcess list key.
    ---@param icon string The icon material path.
    ---@param label? string Display label; defaults to the name.
    function PANEL:Setup(name, icon, label)
        self.label = label
        self.name = name
        self.icon = icon

        self:SetMaterial(icon)
        self:SetName(label or name)

        self.PP = list.GetEntry("PostProcess", name)
        if ( !self.PP ) then return end

        self.DoClick = function()
            if ( self.PP.onclick ) then
                return self.PP.onclick()
            end

            if ( !self.PP.cpanel ) then return end

            if ( !IsValid(self.cp) ) then
                self.cp = vgui.Create("ControlPanel")
                self.cp:SetName(name)
                self.PP.cpanel(self.cp)
            end

            spawnmenu.ActivateToolPanel(1, self.cp)
        end

        if ( self.PP.convar ) then
            self.checkbox = self:Add("DCheckBox")
            self.checkbox:SetConVar(self.PP.convar)
            self.checkbox:SetSize(20, 20)
            self.checkbox:SetPos(self:GetWide() - 20 - 8, 8)

            self.Enabled = function() return self.checkbox:GetChecked() end
        elseif ( self.ConVars ) then
            self.checkbox = self:Add("DCheckBox")
            self.checkbox:SetSize(20, 20)
            self.checkbox:SetPos(self:GetWide() - 20 - 8, 8)

            self.checkbox.OnChange = function(pnl, on)
                for k, v in pairs(self.ConVars) do
                    if ( on ) then
                        RunConsoleCommand(k, v.on)
                    else
                        RunConsoleCommand(k, v.off or "")
                    end
                end
            end

            self.checkbox.Think = function(pnl)
                local good = true
                for k, v in pairs(self.ConVars) do
                    if ( GetConVarString(k) != v.on ) then good = false end
                end

                pnl:SetChecked(good)
            end

            self.Enabled = function() return self.checkbox:GetChecked() end
        end
    end

    function PANEL:OpenMenu()
        self:OpenGenericSpawnmenuRightClickMenu()
    end

    function PANEL:Enabled()
        return false
    end

    function PANEL:ToTable(bigtable)
        table.insert(bigtable, {
            type    = "postprocess",
            name    = self.name,
            label   = self.label,
            icon    = self.icon,
            convars = self.ConVars,
        })
    end

    function PANEL:Copy()
        local copy = vgui.Create("PostProcessIcon", self:GetParent())
        copy:CopyBounds(self)
        copy.ConVars = self.ConVars
        copy:Setup(self.name, self.icon, self.label)

        return copy
    end

    vgui.Register("PostProcessIcon", PANEL, "ContentIcon")
end

--- Post-process content type: builds a PostProcessIcon configured from the named PostProcess list entry.
---@realm client
---@param container Panel The content container the icon is added to.
---@param obj table Icon descriptor with name, icon, label and convars fields.
---@return Panel|nil icon The created PostProcessIcon, or nil if the descriptor is invalid.
spawnmenu.AddContentType("postprocess", function(container, obj)
    if ( !obj.name or !obj.icon ) then return end

    local icon = vgui.Create("PostProcessIcon", container)

    if ( obj.convars ) then
        icon.ConVars = obj.convars
    end

    icon:Setup(obj.name, obj.icon, obj.label)

    container:Add(icon)

    return icon
end)

-- ---------------------------------------------------------------------------
-- ContentContainer (a DScrollPanel that hosts an IconList of ContentIcons)
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    DEFINE_BASECLASS("DScrollPanel")

    AccessorFunc(PANEL, "m_pControllerPanel",       "ControllerPanel")
    AccessorFunc(PANEL, "m_strCategoryName",        "CategoryName")
    AccessorFunc(PANEL, "m_bTriggerSpawnlistChange","TriggerSpawnlistChange")

    function PANEL:Init()
        self:SetPaintBackground(false)

        self.IconList = vgui.Create("DTileLayout", self:GetCanvas())
        self.IconList:SetBaseSize(64)
        self.IconList:MakeDroppable("SandboxContentPanel", true)
        self.IconList:SetSelectionCanvas(true)
        self.IconList:Dock(TOP)
        self.IconList.OnModified = function() self:OnModified() end

        self.IconList.OnMousePressed = function(s, btn)
            s:EndBoxSelection()
            if ( btn != MOUSE_RIGHT ) then DPanel.OnMousePressed(s, btn) end
        end

        self.IconList.OnMouseReleased = function(s, btn)
            DPanel.OnMouseReleased(s, btn)

            if ( btn != MOUSE_RIGHT or s:GetReadOnly() ) then return end

            local menu = DermaMenu()
            menu:AddOption("#spawnmenu.newlabel", function()
                local label = vgui.Create("ContentHeader")
                self:Add(label)

                local x, y = self.IconList:ScreenToLocal(input.GetCursorPos())
                label:MoveToAfter(self.IconList:GetClosestChild(self:GetCanvas():GetWide(), y))

                self:OnModified()
            end):SetIcon("icon16/text_heading_1.png")

            menu:Open()
        end

        self.IconList.ContentContainer = self
    end

    --- Adds a panel to the container's icon list and installs its menu if it provides one.
    ---@realm client
    ---@param pnl Panel The panel to add.
    function PANEL:Add(pnl)
        self.IconList:Add(pnl)

        if ( pnl.InstallMenu ) then
            pnl:InstallMenu(self)
        end

        self:Layout()
    end

    function PANEL:Layout()
        self.IconList:Layout()
        self:InvalidateLayout()
    end

    function PANEL:PerformLayout(w, h)
        BaseClass.PerformLayout(self, w, h)
        self.IconList:SetMinHeight(self:GetTall() - 16)
    end

    function PANEL:RebuildAll(proppanel)
        for _, v in ipairs(self.IconList:GetChildren()) do
            v:RebuildSpawnIcon()
        end
    end

    function PANEL:GetCount()
        return #self.IconList:GetChildren()
    end

    function PANEL:Clear()
        self.IconList:Clear()
    end

    function PANEL:SetTriggerSpawnlistChange(bTrigger)
        self.m_bTriggerSpawnlistChange = bTrigger
        self.IconList:SetReadOnly(!bTrigger)
    end

    function PANEL:OnModified()
        if ( !self:GetTriggerSpawnlistChange() ) then return end

        hook.Run("SpawnlistContentChanged")
    end

    --- Serialises every child icon into a flat table for spawnlist saving.
    ---@realm client
    ---@return table contents The serialised list of icon descriptors.
    function PANEL:ContentsToTable(contentpanel)
        local tab = {}
        for _, v in ipairs(self.IconList:GetChildren()) do
            v:ToTable(tab)
        end

        return tab
    end

    function PANEL:Copy()
        local copy = vgui.Create("ContentContainer", self:GetParent())
        copy:CopyBase(self)
        copy.IconList:CopyContents(self.IconList)

        return copy
    end

    vgui.Register("ContentContainer", PANEL, "DScrollPanel")
end

hook.Add("SpawnlistOpenGenericMenu", "marauth.spawnmenu.DragAndDropSelectionMenu", function(canvas)
    if ( canvas:GetReadOnly() ) then return end

    local selected = canvas:GetSelectedChildren()
    local menu = DermaMenu()

    local spawnicons = 0
    local icon = nil
    for _, pnl in pairs(selected) do
        if ( pnl.InternalAddResizeMenu ) then
            spawnicons = spawnicons + 1
            icon = pnl
        end
    end

    if ( spawnicons > 0 ) then
        icon:InternalAddResizeMenu(menu, function(w, h)
            for _, pnl in pairs(selected) do
                if ( !pnl.InternalAddResizeMenu ) then continue end

                pnl:SetSize(w, h)
                pnl:InvalidateLayout(true)
                pnl:GetParent():OnModified()
                pnl:GetParent():Layout()
                pnl:SetModel(pnl:GetModelName(), pnl:GetSkinID(), pnl:GetBodyGroup())
            end
        end, language.GetPhrase("spawnmenu.menu.resizex"):format(spawnicons))

        menu:AddOption(language.GetPhrase("spawnmenu.menu.rerenderx"):format(spawnicons), function()
            for _, pnl in pairs(selected) do
                if ( !pnl.RebuildSpawnIcon ) then continue end

                pnl:RebuildSpawnIcon()
            end
        end):SetIcon("icon16/picture.png")
    end

    menu:AddSpacer()

    menu:AddOption(language.GetPhrase("spawnmenu.menu.deletex"):format(#selected), function()
        for _, v in pairs(selected) do
            v:Remove()
        end

        hook.Run("SpawnlistContentChanged")
    end):SetIcon("icon16/bin_closed.png")

    menu:Open()
end)

-- ---------------------------------------------------------------------------
-- ContentSearch (the text-entry + results panel)
-- ---------------------------------------------------------------------------
do
    AddCSLuaFile()

    local PANEL = {}
    PANEL.Base = "Panel"

    function PANEL:Init()
        self.CurrentSearch = ""
        self.OldResults = -1
        self.RebuildResults = false

        self:Dock(TOP)
        self:SetHeight(20)
        self:DockMargin(0, 0, 0, 3)

        self.Search = self:Add("DTextEntry")
        self.Search:Dock(FILL)
        self.Search:SetPlaceholderText("#spawnmenu.search")

        self.Search.OnEnter = function() self:RefreshResults() end
        self.Search.OnFocusChanged = function(_, b) if ( b ) then self.ContentPanel:SwitchPanel(self.PropPanel) end end
        self.Search:SetTooltip("#spawnmenu.enter_search")

        local btn = self.Search:Add("DImageButton")
        btn:SetImage("icon16/magnifier.png")
        btn:SetText("")
        btn:Dock(RIGHT)
        btn:DockMargin(4, 2, 4, 2)
        btn:SetSize(16, 16)
        btn:SetTooltip("#spawnmenu.press_search")
        btn.DoClick = function() self:RefreshResults() end

        self.Search.OnKeyCode = function(p, code)
            local bind = input.LookupBinding("+menu", true)
            local menuKey = bind and input.GetKeyCode(bind)

            if ( code == menuKey or ( !menuKey and code == KEY_Q ) ) then hook.Run("OnSpawnMenuClose") end
            if ( code == KEY_ESCAPE ) then hook.Run("OnSpawnMenuClose") end
        end

        self.PropPanel = vgui.Create("ContentContainer", self)
        self.PropPanel:SetVisible(false)
        self.PropPanel:SetTriggerSpawnlistChange(false)

        local Header = self:Add("ContentHeader")
        Header:SetText("#spawnmenu.enter_search")
        self.PropPanel:Add(Header)
    end

    function PANEL:Paint()
        if ( self.RebuildResults ) then
            self.RebuildResults = false
            self:RefreshResults(self.CurrentSearch)
        end
    end

    --- Binds this search panel to a search type and the populate hook that owns it, wiring up the content panel reference and search refresh triggers.
    ---@realm client
    ---@param stype string The search type passed to `search.GetResults`.
    ---@param hookname string The populate hook name this search panel belongs to.
    function PANEL:SetSearchType(stype, hookname)
        self.m_strSearchType = stype

        hook.Add(hookname, "AddSearchContent_" .. hookname, function(pnlContent, tree, node)
            self.ContentPanel = pnlContent
        end)

        hook.Add("SearchUpdate", "SearchUpdate_" .. hookname, function()
            if ( !g_SpawnMenu:IsVisible() ) then self.RebuildResults = true return end

            self:RefreshResults(self.CurrentSearch)
        end)

        if ( hookname != "PopulateContent" ) then return end

        g_SpawnMenu.SearchPropPanel = self.PropPanel

        hook.Add("StartSearch", "StartSearch", function()
            if ( g_SpawnMenu:IsVisible() ) then return hook.Run("OnSpawnMenuClose") end
            if ( gui.IsGameUIVisible() ) then return end

            hook.Run("OnSpawnMenuOpen")
            hook.Run("OnTextEntryGetFocus", self.Search)

            self.Search:RequestFocus()
            self.Search:SetText("")

            timer.Simple(0.1, function() g_SpawnMenu:SetHangOpen(false) end)

            self.ContentPanel:SwitchPanel(self.PropPanel)
        end)
    end

    --- Re-runs the current search and rebuilds the results panel, reusing the existing list when the result count is unchanged.
    ---@realm client
    ---@param str? string The search text; defaults to the text-entry contents.
    function PANEL:RefreshResults(str)
        if ( !str ) then
            self.CurrentSearch = self.Search:GetText()
            str = self.CurrentSearch
            self.OldResults = -1
        else
            if ( self.ContentPanel.SelectedPanel != self.PropPanel ) then return end
        end

        if ( !str or str == "" ) then return end

        local results = search.GetResults(str, self.m_strSearchType, GetConVarNumber("sbox_search_maxresults"))
        for _, result in ipairs(results) do
            if ( !IsValid(result.icon) ) then
                marauth.util:PrintWarning("Failed to create icon for " .. tostring(result.text))
                continue
            end

            result.icon:SetParent(vgui.GetWorldPanel())
        end

        if ( self.OldResults == #results ) then
            for _, result in ipairs(results) do
                if ( IsValid(result.icon) ) then result.icon:Remove() end
            end

            return
        end

        self.OldResults = #results

        self.PropPanel:Clear()

        local Header = self:Add("ContentHeader")
        Header:SetText(marauth.language:GetPlural("spawnmenu.search.results", #results, str))
        self.PropPanel:Add(Header)

        for _, v in ipairs(results) do
            self:AddSearchResult(v.text, v.func, v.icon)
        end

        self.PropPanel:SetParent(self.ContentPanel)
        self.ContentPanel:SwitchPanel(self.PropPanel)
    end

    function PANEL:AddSearchResult(text, func, icon)
        if ( !IsValid(icon) ) then return end

        icon:SetParent(self.PropPanel)
        self.PropPanel:Add(icon)
    end

    vgui.Register("MarauthContentSearch", PANEL, "Panel")
end

-- ---------------------------------------------------------------------------
-- ContentSidebarToolbox
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    Derma_Hook(PANEL, "Paint", "Paint", "Tree")
    PANEL.m_bBackground = true

    function PANEL:Init()
        self:SetOpenSize(200)
        self:DockPadding(5, 5, 5, 5)

        local label = vgui.Create("DTextEntry", self)
        label:Dock(TOP)
        label:SetZPos(1)
        label:DockMargin(0, 0, 0, 2)
        label:SetTooltip("#spawnmenu.listname_tooltip")

        local panel = vgui.Create("DPanel", self)
        panel:Dock(TOP)
        panel:SetZPos(2)
        panel:SetSize(24, 24)
        panel:DockPadding(2, 2, 2, 2)

        local Button = vgui.Create("DImageButton", panel)
        Button:SetImage("icon16/text_heading_1.png")
        Button:Dock(LEFT)
        Button:SetStretchToFit(false)
        Button:SetSize(20, 20)
        Button:SetCursor("sizeall")
        Button:SetTooltip("#spawnmenu.header_tooltip")
        Button:Droppable("SandboxContentPanel")

        Button.OnDrop = function(s, target)
            local newLabel = vgui.Create("ContentHeader", target)
            return newLabel
        end

        local inner = vgui.Create("Panel", self)
        inner:Dock(FILL)
        inner:SetZPos(3)

        local iconFilter = vgui.Create("DTextEntry", inner)
        iconFilter:Dock(TOP)
        iconFilter:SetUpdateOnType(true)
        iconFilter:SetPlaceholderText("#spawnmenu.quick_filter")
        iconFilter:DockMargin(0, 2, 0, 1)

        local icons = vgui.Create("DIconBrowser", inner)
        icons:Dock(FILL)

        iconFilter.OnValueChange = function(s, str)
            icons:FilterByText(str)
        end

        local overlay = vgui.Create("DPanel", self)
        overlay:SetZPos(9999)

        overlay.Paint = function(s, w, h)
            marauth.render.Draw(4, 0, 0, w, h, Color(0, 0, 0, 200))
        end

        self.Overlay = overlay

        hook.Add("ContentSidebarSelection", "SidebarToolboxSelection", function(pnlContent, node)
            if ( !IsValid(node) or !IsValid(label) or !IsValid(icons) ) then return end

            if ( node.CustomSpawnlist ) then
                label:SetText(node:GetText())
                icons:SelectIcon(node:GetIcon())
                icons:ScrollToSelected()
                overlay:SetVisible(false)
            else
                label:SetText("")
                overlay:SetVisible(true)
            end

            label.OnChange = function()
                if ( !node.CustomSpawnlist ) then return end

                node:SetText(label:GetText())
                hook.Run("SpawnlistContentChanged")
            end

            icons.OnChange = function()
                if ( !node.CustomSpawnlist ) then return end

                node:SetIcon(icons:GetSelectedIcon())
                hook.Run("SpawnlistContentChanged")
            end
        end)
    end

    function PANEL:PerformLayout()
        self.Overlay:SetSize(self:GetSize())
    end

    vgui.Register("ContentSidebarToolbox", PANEL, "DDrawer")
end

-- ---------------------------------------------------------------------------
-- ContentSidebar
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    local pnlSearch = vgui.GetControlTable("MarauthContentSearch")

    function PANEL:Init()
        self.Tree = vgui.Create("DTree", self)
        self.Tree:SetClickOnDragHover(true)
        self.Tree.OnNodeSelected = function(Tree, Node) hook.Call("ContentSidebarSelection", GAMEMODE, self:GetParent(), Node) end
        self.Tree:Dock(FILL)
        self.Tree:SetBackgroundColor(Color(240, 240, 240, 255))

        self:SetPaintBackground(false)
    end

    --- Creates the sidebar's search panel and binds it to the given search type and populate hook.
    ---@realm client
    ---@param stype string The search type passed to `search.GetResults`.
    ---@param hookname? string The populate hook name; defaults to "PopulateContent".
    function PANEL:EnableSearch(stype, hookname)
        self.Search = vgui.CreateFromTable(pnlSearch, self)
        self.Search:SetSearchType(stype, hookname or "PopulateContent")
    end

    --- Enables search, the save/revert notification bar and the spawnlist editing toolbox for this sidebar.
    ---@realm client
    function PANEL:EnableModify()
        self:EnableSearch()
        self:CreateSaveNotification()

        self.Toolbox = vgui.Create("ContentSidebarToolbox", self)
        self.Toolbox:Dock(BOTTOM)

        hook.Add("OpenToolbox", "OpenToolbox", function()
            if ( !IsValid(self.Toolbox) ) then return end

            self.Toolbox:Open()
        end)
    end

    function PANEL:CreateSaveNotification()
        local SavePanel = vgui.Create("Panel", self)
        SavePanel:Dock(TOP)
        SavePanel:SetVisible(false)
        SavePanel:DockMargin(8, 1, 8, 4)

        local SaveButton = vgui.Create("DButton", SavePanel)
        SaveButton:Dock(FILL)
        SaveButton:SetIcon("icon16/disk.png")
        SaveButton:SetText("#spawnmenu.savechanges")

        SaveButton.DoClick = function()
            SavePanel:SlideUp(0.2)
            hook.Run("OnSaveSpawnlist")
        end

        local RevertButton = vgui.Create("DButton", SavePanel)
        RevertButton:Dock(RIGHT)
        RevertButton:SetIcon("icon16/arrow_rotate_clockwise.png")
        RevertButton:SetText("")
        RevertButton:SetTooltip("#spawnmenu.revert_tooptip")
        RevertButton:SetWide(26)
        RevertButton:DockMargin(4, 0, 0, 0)

        RevertButton.DoClick = function()
            SavePanel:SlideUp(0.2)
            hook.Run("OnRevertSpawnlist")
        end

        hook.Add("SpawnlistContentChanged", "ShowSaveButton", function()
            if ( SavePanel:IsVisible() ) then return end

            SavePanel:SlideDown(0.2)
        end)
    end

    vgui.Register("ContentSidebar", PANEL, "DPanel")
end

-- ---------------------------------------------------------------------------
-- SpawnmenuContentPanel (the main "Browse" tab container)
-- ---------------------------------------------------------------------------
do
    local PANEL = {}

    AccessorFunc(PANEL, "m_pSelectedPanel", "SelectedPanel")

    function PANEL:Init()
        self:SetPaintBackground(false)

        self.CategoryTable = {}

        self.HorizontalDivider = vgui.Create("DHorizontalDivider", self)
        self.HorizontalDivider:Dock(FILL)
        self.HorizontalDivider:SetLeftWidth(192)
        self.HorizontalDivider:SetLeftMin(100)
        self.HorizontalDivider:SetRightMin(100)
        self.HorizontalDivider:SetDividerWidth(6)
        self.HorizontalDivider:SetCookieName("SpawnMenuCreationMenuDiv")

        if ( ScrW() >= 1024 ) then
            self.HorizontalDivider:SetLeftMin(192)
            self.HorizontalDivider:SetRightMin(400)
        end

        self.ContentNavBar = vgui.Create("ContentSidebar", self.HorizontalDivider)
        self.HorizontalDivider:SetLeft(self.ContentNavBar)
    end

    function PANEL:EnableModify()
        self.ContentNavBar:EnableModify()
    end

    function PANEL:EnableSearch(...)
        self.ContentNavBar:EnableSearch(...)
    end

    --- Calls the given populate hook with this panel, its sidebar tree and the browse spawnlist node.
    ---@realm client
    ---@param HookName string The populate hook to run (e.g. "PopulateContent").
    function PANEL:CallPopulateHook(HookName)
        hook.Call(HookName, GAMEMODE, self, self.ContentNavBar.Tree, self.OldSpawnlists)
    end

    --- Shows the given panel on the right side of the divider, hiding any previously selected panel.
    ---@realm client
    ---@param panel Panel The content panel to display.
    function PANEL:SwitchPanel(panel)
        if ( IsValid(self.SelectedPanel) ) then
            self.SelectedPanel:SetVisible(false)
            self.SelectedPanel = nil
        end

        self.SelectedPanel = panel

        if ( !IsValid(panel) ) then return end

        self.HorizontalDivider:SetRight(self.SelectedPanel)
        self.HorizontalDivider:InvalidateLayout(true)

        self.SelectedPanel:SetVisible(true)
        self:InvalidateParent()
    end

    function PANEL:OnSizeChanged()
        self.HorizontalDivider:LoadCookies()
    end

    vgui.Register("SpawnmenuContentPanel", PANEL, "DPanel")
end

local function CreateContentPanel()
    local ctrl = vgui.Create("SpawnmenuContentPanel")

    ctrl.OldSpawnlists = ctrl.ContentNavBar.Tree:AddNode("#spawnmenu.category.browse", "icon16/cog.png")

    ctrl:EnableModify()
    hook.Call("PopulatePropMenu", GAMEMODE)
    ctrl:CallPopulateHook("PopulateContent")

    ctrl.OldSpawnlists:MoveToFront()
    ctrl.OldSpawnlists:SetExpanded(true)

    return ctrl
end

spawnmenu.AddCreationTab("#spawnmenu.content_tab", CreateContentPanel, "icon16/application_view_tile.png", -10)
