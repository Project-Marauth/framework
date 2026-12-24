--- Creation-menu population hooks for every content tab Sandbox provides. Consolidates `sandbox/spawnmenu/creationmenu/content/contenttypes/{npcs,weapons,entities,vehicles,postprocess,custom,gameprops,addonprops,saves,dupes}.lua`.
---@realm client

-- Built-in icon mappings for Sandbox category folders.
list.Set("ContentCategoryIcons", "Half-Life: Source", "games/16/hl1.png")
list.Set("ContentCategoryIcons", "Half-Life 2",       "games/16/hl2.png")
list.Set("ContentCategoryIcons", "Portal",            "games/16/portal.png")

-- ---------------------------------------------------------------------------
-- NPCs tab
-- ---------------------------------------------------------------------------
hook.Add("PopulateNPCs", "marauth.spawnmenu.PopulateNPCs", function(pnlContent, tree, browseNode)
    local NPCList = list.Get("NPC")
    local Categories = {}

    local TranslateNames = {
        ["Animals"] = "#spawnmenu.category.animals",
        ["Combine"] = "#spawnmenu.category.combine",
        ["Humans + Resistance"] = "#spawnmenu.category.humans_resistance",
        ["Zombies + Enemy Aliens"] = "#spawnmenu.category.zombies_aliens",
        ["Other"] = "#spawnmenu.category.other",
    }

    for k, v in pairs(NPCList) do
        local Category = language.GetPhrase(TranslateNames[v.Category] or v.Category or "#spawnmenu.category.other")
        if ( !isstring(Category) ) then Category = tostring(Category) end

        Categories[Category] = Categories[Category] or {}
        Categories[Category][k] = v
    end

    local CustomIcons = list.Get("ContentCategoryIcons")
    for CategoryName, v in SortedPairs(Categories) do
        local node = tree:AddNode(CategoryName, CustomIcons[CategoryName] or "icon16/monkey.png")

        node.DoPopulate = function(self)
            if ( self.PropPanel ) then return end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(false)

            for name, ent in SortedPairsByMemberValue(v, "Name") do
                spawnmenu.CreateContentIcon(ent.ScriptedEntityType or "npc", self.PropPanel, {
                    nicename  = ent.Name or name,
                    spawnname = name,
                    material  = ent.IconOverride or "entities/" .. name .. ".png",
                    weapon    = ent.Weapons,
                    admin     = ent.AdminOnly,
                })
            end
        end

        node.DoClick = function(self)
            self:DoPopulate()
            pnlContent:SwitchPanel(self.PropPanel)
        end
    end

    local FirstNode = tree:Root():GetChildNode(0)
    if ( IsValid(FirstNode) ) then
        FirstNode:InternalDoClick()
    end
end)

do
    local PANEL = {}

    Derma_Hook(PANEL, "Paint", "Paint", "Tree")
    PANEL.m_bBackground = true

    --- Adds a docked, convar-backed checkbox row to the NPC sidebar toolbox.
    ---@realm client
    ---@param text string The checkbox label (may be a language token).
    ---@param cvar string The convar the checkbox toggles.
    function PANEL:AddCheckbox(text, cvar)
        local DermaCheckbox = self:Add("DCheckBoxLabel", self)
        DermaCheckbox:Dock(TOP)
        DermaCheckbox:SetText(text)
        DermaCheckbox:SetDark(true)
        DermaCheckbox:SetConVar(cvar)
        DermaCheckbox:SizeToContents()
        DermaCheckbox:DockMargin(0, 5, 0, 0)
    end

    function PANEL:Init()
        self:SetOpenSize(150)
        self:DockPadding(15, 10, 15, 10)

        self:AddCheckbox("#menubar.npcs.disableai",      "ai_disabled")
        self:AddCheckbox("#menubar.npcs.ignoreplayers",  "ai_ignoreplayers")
        self:AddCheckbox("#menubar.npcs.keepcorpses",    "ai_serverragdolls")
        self:AddCheckbox("#menubar.npcs.autoplayersquad","npc_citizen_auto_player_squad")

        local label = vgui.Create("DLabel", self)
        label:Dock(TOP)
        label:DockMargin(0, 5, 0, 0)
        label:SetDark(true)
        label:SetText("#menubar.npcs.weapon")

        local DComboBox = vgui.Create("DComboBox", self)
        DComboBox:Dock(TOP)
        DComboBox:DockMargin(0, 0, 0, 0)
        DComboBox:SetConVar("gmod_npcweapon")
        DComboBox:SetSortItems(false)

        DComboBox:AddChoice("#menubar.npcs.defaultweapon", "",     false, "icon16/gun.png")
        DComboBox:AddChoice("#menubar.npcs.noweapon",      "none", false, "icon16/cross.png")

        local CustomIcons = list.Get("ContentCategoryIcons")
        local groupedWeps = {}
        for _, v in pairs(list.Get("NPCUsableWeapons")) do
            local cat = (v.category or ""):lower()
            groupedWeps[cat] = groupedWeps[cat] or {}
            groupedWeps[cat][v.class] = { title = language.GetPhrase(v.title), icon = CustomIcons[v.category or ""] or "icon16/gun.png" }
        end

        for _, items in SortedPairs(groupedWeps) do
            DComboBox:AddSpacer()

            for class, info in SortedPairsByMemberValue(items, "title") do
                DComboBox:AddChoice(info.title, class, false, info.icon)
            end
        end

        function DComboBox:OnSelect(index, value)
            self:ConVarChanged(self.Data[index])
        end

        self:Open()
    end

    function PANEL:PerformLayout()
    end

    vgui.Register("SpawnmenuNPCSidebarToolbox", PANEL, "DDrawer")
end

spawnmenu.AddCreationTab("#spawnmenu.category.npcs", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:EnableSearch("npcs", "PopulateNPCs")
    ctrl:CallPopulateHook("PopulateNPCs")

    local sidebar = ctrl.ContentNavBar
    sidebar.Options = vgui.Create("SpawnmenuNPCSidebarToolbox", sidebar)
    sidebar.Options:Dock(BOTTOM)

    return ctrl
end, "icon16/monkey.png", 20)

-- ---------------------------------------------------------------------------
-- Weapons tab
-- ---------------------------------------------------------------------------
--- Groups all spawnable weapons from the Weapon list by their (translated) category.
---@realm client
---@return table categorised Map of category name to a list of weapon entries.
local function BuildWeaponCategories()
    local categorised = {}
    for _, weapon in pairs(list.Get("Weapon")) do
        if ( !weapon.Spawnable ) then continue end

        local Category = language.GetPhrase(weapon.Category != "Other" and weapon.Category or "#spawnmenu.category.other")
        if ( !isstring(Category) ) then Category = tostring(Category) end
        categorised[Category] = categorised[Category] or {}
        table.insert(categorised[Category], weapon)
    end

    return categorised
end

--- Creates a content icon for a single weapon entry inside the given category panel.
---@realm client
---@param propPanel Panel The ContentContainer to add the icon to.
---@param ent table The weapon list entry.
---@return Panel icon The created content icon.
local function AddWeaponToCategory(propPanel, ent)
    return spawnmenu.CreateContentIcon(ent.ScriptedEntityType or "weapon", propPanel, {
        nicename  = ent.PrintName or ent.ClassName,
        spawnname = ent.ClassName,
        material  = ent.IconOverride or ("entities/" .. ent.ClassName .. ".png"),
        admin     = ent.AdminOnly,
    })
end

--- Adds a lazily-populated category node to the weapons tree for the given category.
---@realm client
---@param tree Panel The DTree the node is added to.
---@param cat string The category name.
---@return Panel node The created tree node.
local function AddWeaponCategoryNode(tree, cat)
    local CustomIcons = list.Get("ContentCategoryIcons")

    local node = tree:AddNode(cat, CustomIcons[cat] or "icon16/gun.png")
    tree.Categories[cat] = node

    node.DoPopulate = function(self)
        if ( IsValid(self.PropPanel) ) then return end

        self.PropPanel = vgui.Create("ContentContainer", tree.pnlContent)
        self.PropPanel:SetVisible(false)
        self.PropPanel:SetTriggerSpawnlistChange(false)

        local weps = BuildWeaponCategories()[cat]
        if ( !weps ) then return end

        for _, ent in SortedPairsByMemberValue(weps, "PrintName") do
            AddWeaponToCategory(self.PropPanel, ent)
        end
    end

    node.DoClick = function(self)
        self:DoPopulate()
        tree.pnlContent:SwitchPanel(self.PropPanel)
    end

    node.OnRemove = function(self)
        if ( IsValid(self.PropPanel) ) then self.PropPanel:Remove() end
    end

    return node
end

hook.Add("PopulateWeapons", "marauth.spawnmenu.PopulateWeapons", function(pnlContent, tree, browseNode)
    local categorised = BuildWeaponCategories()

    tree.Categories = {}
    tree.pnlContent = pnlContent

    for cat in SortedPairs(categorised) do
        AddWeaponCategoryNode(tree, cat)
    end

    local FirstNode = tree:Root():GetChildNode(0)
    if ( IsValid(FirstNode) ) then FirstNode:InternalDoClick() end
end)

spawnmenu.AddCreationTab("#spawnmenu.category.weapons", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:EnableSearch("weapons", "PopulateWeapons")
    ctrl:CallPopulateHook("PopulateWeapons")

    return ctrl
end, "icon16/gun.png", 10)

-- ---------------------------------------------------------------------------
-- Entities tab
-- ---------------------------------------------------------------------------
hook.Add("PopulateEntities", "marauth.spawnmenu.PopulateEntities", function(pnlContent, tree, browseNode)
    local categorised = {}
    local SpawnableEntities = list.Get("SpawnableEntities")
    if ( SpawnableEntities ) then
        local TranslateNames = {
            ["Editors"] = "#spawnmenu.category.editors",
            ["Fun + Games"] = "#spawnmenu.category.fun_games",
            ["Other"] = "#spawnmenu.category.other",
        }

        for k, v in pairs(SpawnableEntities) do
            local Category = language.GetPhrase(TranslateNames[v.Category] or v.Category or "#spawnmenu.category.other")
            if ( !isstring(Category) ) then Category = tostring(Category) end
            categorised[Category] = categorised[Category] or {}

            v.SpawnName = k
            table.insert(categorised[Category], v)
        end
    end

    categorised[MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY] = categorised[MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY] or {}

    local CustomIcons = list.Get("ContentCategoryIcons")
    for CategoryName, v in SortedPairs(categorised) do
        local node = tree:AddNode(CategoryName, CustomIcons[CategoryName] or "icon16/bricks.png")

        node.DoPopulate = function(self)
            if ( self.PropPanel ) then return end

            if ( CategoryName == MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY ) then
                marauth.spawnmenu:PopulateLootables(self, pnlContent)
                return
            end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(false)

            for _, ent in SortedPairsByMemberValue(v, "PrintName") do
                spawnmenu.CreateContentIcon(ent.ScriptedEntityType or "entity", self.PropPanel, {
                    nicename  = ent.PrintName or ent.ClassName,
                    spawnname = ent.SpawnName,
                    material  = ent.IconOverride or ("entities/" .. ent.SpawnName .. ".png"),
                    admin     = ent.AdminOnly,
                })
            end
        end

        node.DoClick = function(self)
            self:DoPopulate()
            pnlContent:SwitchPanel(self.PropPanel)
        end
    end

    local FirstNode = tree:Root():GetChildNode(0)
    if ( IsValid(FirstNode) ) then
        FirstNode:InternalDoClick()
    end
end)

spawnmenu.AddCreationTab("#spawnmenu.category.entities", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:EnableSearch("entities", "PopulateEntities")
    ctrl:CallPopulateHook("PopulateEntities")

    return ctrl
end, "icon16/bricks.png", 20)

-- ---------------------------------------------------------------------------
-- Vehicles tab
-- ---------------------------------------------------------------------------
hook.Add("PopulateVehicles", "marauth.spawnmenu.PopulateVehicles", function(pnlContent, tree, browseNode)
    local categorised = {}
    local Vehicles = list.Get("Vehicles")
    if ( Vehicles ) then
        local TranslateNames = {
            ["Chairs"] = "#spawnmenu.category.chairs",
            ["Other"] = "#spawnmenu.category.other",
        }

        for k, v in pairs(Vehicles) do
            local Category = language.GetPhrase(TranslateNames[v.Category] or v.Category or "#spawnmenu.category.other")
            if ( !isstring(Category) ) then Category = tostring(Category) end
            categorised[Category] = categorised[Category] or {}

            v.ClassName = k
            v.PrintName = v.Name
            v.ScriptedEntityType = "vehicle"
            table.insert(categorised[Category], v)
        end
    end

    local CustomIcons = list.Get("ContentCategoryIcons")
    for CategoryName, v in SortedPairs(categorised) do
        local node = tree:AddNode(CategoryName, CustomIcons[CategoryName] or "icon16/bricks.png")

        node.DoPopulate = function(self)
            if ( self.PropPanel ) then return end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(false)

            for _, ent in SortedPairsByMemberValue(v, "PrintName") do
                spawnmenu.CreateContentIcon(ent.ScriptedEntityType or "entity", self.PropPanel, {
                    nicename  = ent.PrintName or ent.ClassName,
                    spawnname = ent.ClassName,
                    material  = ent.IconOverride or "entities/" .. ent.ClassName .. ".png",
                    admin     = ent.AdminOnly,
                })
            end
        end

        node.DoClick = function(self)
            self:DoPopulate()
            pnlContent:SwitchPanel(self.PropPanel)
        end
    end

    local FirstNode = tree:Root():GetChildNode(0)
    if ( IsValid(FirstNode) ) then
        FirstNode:InternalDoClick()
    end
end)

spawnmenu.AddCreationTab("#spawnmenu.category.vehicles", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:EnableSearch("vehicles", "PopulateVehicles")
    ctrl:CallPopulateHook("PopulateVehicles")

    return ctrl
end, "icon16/car.png", 50)

-- ---------------------------------------------------------------------------
-- Post-process tab
-- ---------------------------------------------------------------------------
hook.Add("PopulatePostProcess", "marauth.spawnmenu.PopulatePostProcess", function(pnlContent, tree, node)
    local categorised = {}
    local PostProcess = list.Get("PostProcess")

    if ( PostProcess ) then
        local TranslateNames = {
            ["Effects"]   = "#effects_pp",
            ["Overlay"]   = "#overlay_pp",
            ["Shaders"]   = "#shaders_pp",
            ["Texturize"] = "#texturize_pp",
        }

        for k, v in pairs(PostProcess) do
            local Category = language.GetPhrase(TranslateNames[v.category] or v.category or "#spawnmenu.category.other")
            if ( !isstring(Category) ) then Category = tostring(Category) end
            categorised[Category] = categorised[Category] or {}

            v.name = k
            table.insert(categorised[Category], v)
        end
    end

    for CategoryName, v in SortedPairs(categorised) do
        local subnode = tree:AddNode(CategoryName, "icon16/picture.png")

        subnode.DoPopulate = function(self)
            if ( self.PropPanel ) then return end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(false)

            for _, pp in SortedPairsByMemberValue(v, "PrintName") do
                if ( pp.func ) then
                    pp.func(self.PropPanel)
                    continue
                end

                spawnmenu.CreateContentIcon("postprocess", self.PropPanel, {
                    name = pp.name,
                    icon = pp.icon,
                })
            end
        end

        subnode.DoClick = function(self)
            self:DoPopulate()
            pnlContent:SwitchPanel(self.PropPanel)
        end
    end

    local FirstNode = tree:Root():GetChildNode(0)
    if ( IsValid(FirstNode) ) then FirstNode:InternalDoClick() end
end)

spawnmenu.AddCreationTab("#spawnmenu.category.postprocess", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:CallPopulateHook("PopulatePostProcess")

    return ctrl
end, "icon16/picture.png", 100)

-- ---------------------------------------------------------------------------
-- Custom spawnlists (the "Browse" tab's editable folder tree)
-- ---------------------------------------------------------------------------
local AddCustomizableNode = nil
local AddPropsOfParent = nil

--- Wires up an editable custom-spawnlist tree node: right-click menu, lazy content panel and optional mounted-game gating.
---@realm client
---@param node Panel The tree node to configure.
---@param pnlContent Panel The owning content panel.
---@param needsapp? string Steam app folder the node's content requires, or nil.
local function SetupCustomNode(node, pnlContent, needsapp)
    node.CustomSpawnlist = !node.AddonSpawnlist

    if ( needsapp and needsapp != "" ) then
        node:SetVisible(IsMounted(needsapp))
        node.NeedsApp = needsapp

        if ( !IsMounted(needsapp) ) then
            node:SetAlpha(200)

            local name = language.GetPhrase("spawnmenu.mountablegame")
            for _, t in pairs(engine.GetGames()) do
                if ( needsapp == t.folder ) then name = t.title break end
            end

            node:SetTooltip(string.format(language.GetPhrase("spawnmenu.spawnlistnocontent"), name))
        end
    end

    node.SetupCopy = function(self, copy)
        SetupCustomNode(copy, pnlContent, needsapp)

        self:DoPopulate()

        copy.PropPanel = self.PropPanel:Copy()
        copy.PropPanel:SetVisible(false)
        copy.PropPanel:SetTriggerSpawnlistChange(true)

        copy.DoPopulate = function() end
    end

    if ( !node.AddonSpawnlist ) then
        node.OnModified = function()
            hook.Run("SpawnlistContentChanged")
        end

        node.DoRightClick = function(self)
            local menu = DermaMenu()
            menu:AddOption("#spawnmenu.menu.edit", function() self:InternalDoClick() hook.Run("OpenToolbox") end):SetIcon("icon16/folder_edit.png")
            menu:AddOption("#spawnmenu.menu.add_subcategory", function() AddCustomizableNode(pnlContent, "New Category", "", self) self:SetExpanded(true) hook.Run("SpawnlistContentChanged") end):SetIcon("icon16/folder_add.png")
            menu:AddSpacer()
            menu:AddOption("#spawnmenu.menu.delete", function() node:Remove() hook.Run("SpawnlistContentChanged") end):SetIcon("icon16/folder_delete.png")
            menu:Open()
        end
    end

    node.DoPopulate = function(self)
        if ( IsValid(self.PropPanel) ) then return end

        self.PropPanel = vgui.Create("ContentContainer", pnlContent)
        self.PropPanel:SetVisible(false)
        self.PropPanel:SetTriggerSpawnlistChange(true)
    end

    node.DoClick = function(self)
        self:DoPopulate()
        pnlContent:SwitchPanel(self.PropPanel)
    end
end

--- Creates a child node under the given parent and configures it as an editable custom spawnlist node.
---@realm client
---@param pnlContent Panel The owning content panel.
---@param name string The node label.
---@param icon string The node icon path.
---@param parent Panel The parent tree node.
---@param needsapp? string Steam app folder the node's content requires, or nil.
---@return Panel node The created tree node.
AddCustomizableNode = function(pnlContent, name, icon, parent, needsapp)
    local node = parent:AddNode(name, icon)
    node.AddonSpawnlist = parent.AddonSpawnlist

    SetupCustomNode(node, pnlContent, needsapp)

    return node
end

local function ReadSpawnlists(node, parentid)
    local tab = {
        name     = node:GetText(),
        icon     = node:GetIcon(),
        parentid = parentid,
        id       = SPAWNLIST_ID,
        version  = 3,
        needsapp = node.NeedsApp,
    }

    node:DoPopulate()

    if ( IsValid(node.PropPanel) ) then
        tab.contents = node.PropPanel:ContentsToTable()
    end

    if ( SPAWNLIST_ID > 0 ) then
        SPAWNLISTS[string.format("%03d", tab.id) .. "-" .. tab.name] = util.TableToKeyValues(tab)
    end

    SPAWNLIST_ID = SPAWNLIST_ID + 1

    if ( node.ChildNodes ) then
        for _, v in ipairs(node.ChildNodes:GetChildren()) do
            ReadSpawnlists(v, tab.id)
        end
    end
end

--- Walks the spawnlist tree under a node and serialises it into the keyvalues table written to text files.
---@realm client
---@param node Panel The root spawnlist node to serialise.
---@return table tab Map of spawnlist id+name to keyvalues strings.
local function ConstructSpawnlist(node)
    SPAWNLIST_ID = 0
    SPAWNLISTS = {}

    ReadSpawnlists(node, 0)
    local tab = SPAWNLISTS

    SPAWNLISTS = nil
    SPAWNLIST_ID = nil

    return tab
end

--- Recursively adds saved spawnlist nodes whose parent id matches, building their lazy content panels.
---@realm client
---@param pnlContent Panel The owning content panel.
---@param node Panel The parent tree node to add children under.
---@param parentid number The parent id to match against saved props.
---@param customProps? table Optional prop table to read from instead of the saved spawnlists.
AddPropsOfParent = function(pnlContent, node, parentid, customProps)
    local Props = customProps or spawnmenu.GetPropTable()

    for FileName, Info in SortedPairs(Props) do
        if ( parentid != Info.parentid ) then continue end

        local pnlnode = AddCustomizableNode(pnlContent, Info.name, Info.icon, node, Info.needsapp)
        pnlnode:SetExpanded(true)
        pnlnode.OnRemove = function(self) if ( IsValid(self.PropPanel) ) then self.PropPanel:Remove() end end

        pnlnode.DoPopulate = function(self)
            if ( IsValid(self.PropPanel) ) then return end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(true)
            if ( node.AddonSpawnlist ) then self.PropPanel.IconList:SetReadOnly(true) end

            for _, object in SortedPairs(Info.contents) do
                local cp = spawnmenu.GetContentType(object.type)
                if ( cp ) then cp(self.PropPanel, object) end
            end
        end

        AddPropsOfParent(pnlContent, pnlnode, Info.id, customProps)
    end
end

local function CheckIfAnyVisible(node)
    local pnlContent = node.SMContentPanel

    if ( node:GetChildNodeCount() < 1 ) then
        spawnmenu.PopulateFromEngineTextFiles()
        AddPropsOfParent(pnlContent, node, 0)
        node:SetExpanded(true)
        return
    end

    local visible = 0
    for _, pnl in pairs(node:GetChildNodes()) do
        if ( pnl:IsVisible() ) then visible = visible + 1 end
    end

    if ( visible < 1 ) then
        for _, pnl in pairs(node:GetChildNodes()) do
            pnl:SetVisible(true)
        end
    end
end

hook.Add("PopulateContent", "marauth.spawnmenu.AddCustomContent", function(pnlContent, tree, node)
    local rootNode = AddCustomizableNode(pnlContent, "#spawnmenu.category.your_spawnlists", "", tree)
    rootNode:SetDraggableName("CustomContent")
    rootNode:SetExpanded(true)
    rootNode.CustomSpawnlist = nil
    rootNode.SMContentPanel = pnlContent

    rootNode.DoRightClick = function(self)
        local menu = DermaMenu()
        menu:AddOption("#spawnmenu.menu.new_category", function() AddCustomizableNode(pnlContent, "#spawnmenu.menu.new_category", "", rootNode) rootNode:SetExpanded(true) hook.Run("SpawnlistContentChanged") end):SetIcon("icon16/folder_add.png")
        menu:Open()
    end

    rootNode.OnModified = function()
        hook.Run("SpawnlistContentChanged")
    end

    AddPropsOfParent(pnlContent, rootNode, 0)

    CheckIfAnyVisible(rootNode)

    rootNode:MoveToBack()

    g_SpawnMenu.CustomizableSpawnlistNode = rootNode

    for _, pnl in pairs(rootNode:GetChildNodes()) do
        if ( pnl:IsVisible() ) then
            pnl:InternalDoClick()
            pnl:SetExpanded(true)
            break
        end
    end

    local CustomProps = spawnmenu.GetCustomPropTable()
    if ( !table.IsEmpty(CustomProps) ) then
        local addonNode = AddCustomizableNode(pnlContent, "#spawnmenu.category.addon_spawnlists", "", tree)
        addonNode:SetExpanded(true)
        addonNode.DoRightClick = function() end
        addonNode.OnModified = function() end
        addonNode.AddonSpawnlist = true
        addonNode.CustomSpawnlist = nil

        AddPropsOfParent(pnlContent, addonNode, 0, CustomProps)
    end
end)

hook.Add("OnSaveSpawnlist", "marauth.spawnmenu.DoSaveSpawnlist", function()
    local Spawnlist = ConstructSpawnlist(g_SpawnMenu.CustomizableSpawnlistNode)
    spawnmenu.DoSaveToTextFiles(Spawnlist)
    CheckIfAnyVisible(g_SpawnMenu.CustomizableSpawnlistNode)
end)

hook.Add("OnRevertSpawnlist", "marauth.spawnmenu.DoRevertSpawnlists", function()
    g_SpawnMenu.CustomizableSpawnlistNode:Clear()

    spawnmenu.PopulateFromEngineTextFiles()
    AddPropsOfParent(g_SpawnMenu.CustomizableSpawnlistNode.SMContentPanel, g_SpawnMenu.CustomizableSpawnlistNode, 0)

    timer.Simple(0, function()
        CheckIfAnyVisible(g_SpawnMenu.CustomizableSpawnlistNode)

        for _, pnl in pairs(g_SpawnMenu.CustomizableSpawnlistNode:GetChildNodes()) do
            if ( pnl:IsVisible() ) then
                pnl:InternalDoClick()
                pnl:SetExpanded(true)
                break
            end
        end

        g_SpawnMenu.CustomizableSpawnlistNode:SetExpanded(true)
    end)
end)

-- ---------------------------------------------------------------------------
-- Game props (mounted-game model browser)
-- ---------------------------------------------------------------------------
local function recurseAddFiles(folder, pathid, results)
    local addedLabel = false

    local files, folders = file.Find(folder .. "/*", pathid)
    if ( files ) then table.sort(files, function(a, b) return a:lower() < b:lower() end) end

    for _, f in pairs(files or {}) do
        if ( f:EndsWith(".mdl") ) then
            if ( !addedLabel ) then
                table.insert(results, { type = "header", text = folder })
                addedLabel = true
            end

            table.insert(results, { type = "model", model = folder .. "/" .. f })
        end
    end

    for _, fold in pairs(folders or {}) do
        recurseAddFiles(folder .. "/" .. fold, pathid, results)
    end
end

--- Builds a one-off custom spawnlist from every model found recursively under a folder.
---@realm client
---@param folder string The root folder to scan for models.
---@param path string The search path id passed to `file.Find`.
---@param name? string The spawnlist display name; defaults to the folder.
---@param icon? string The spawnlist icon path.
---@param appid? string Steam app folder the spawnlist requires.
local function GenerateSpawnlistFromPath(folder, path, name, icon, appid)
    local contents = {}
    recurseAddFiles(folder, path, contents)

    AddPropsOfParent(g_SpawnMenu.CustomizableSpawnlistNode.SMContentPanel, g_SpawnMenu.CustomizableSpawnlistNode, 0, { [folder] = {
        icon = icon or "icon16/page.png",
        id = math.random(0, 999999),
        name = name or folder,
        parentid = 0,
        needsapp = appid,
        contents = contents,
    } })

    hook.Run("SpawnlistContentChanged")
end

local function GamePropsRightClick(self)
    local menu = DermaMenu()
    menu:AddOption("#spawnmenu.createautospawnlist", function()
        local parent = self
        local icon = parent:GetIcon()
        while ( !icon:StartsWith("games") ) do
            parent = parent:GetParentNode()
            if ( !IsValid(parent) ) then break end

            icon = parent:GetIcon()
        end

        local name = parent:GetText()
        if ( self:GetFolder() != "models" ) then
            name = name .. " - " .. self:GetFolder():sub(8)
        end

        GenerateSpawnlistFromPath(self:GetFolder(), self:GetPathID(), name, icon, parent.GamePathID)
    end):SetIcon("icon16/page_add.png")

    menu:Open()
end

local function InstallNodeRightclick(self, newNode)
    newNode.DoRightClick = GamePropsRightClick
    newNode.OnNodeAdded = InstallNodeRightclick
end

local function AddBrowseContent(ViewPanel, node, name, icon, path, pathid, pnlContent)
    local models = node:AddFolder(name, path .. "models", pathid, false)
    models:SetIcon(icon)
    models.BrowseContentType = "models"
    models.BrowseExtension = "*.mdl"
    models.ContentType = "model"
    models.ViewPanel = ViewPanel
    models.GamePathID = pathid

    models.OnNodeSelected = function(slf, selectedNode)
        if ( ViewPanel and ViewPanel.CurrentNode and ViewPanel.CurrentNode == selectedNode ) then
            if ( pnlContent.SelectedPanel != ViewPanel ) then pnlContent:SwitchPanel(ViewPanel) end
            return
        end

        ViewPanel:Clear()
        ViewPanel.CurrentNode = selectedNode

        local nodePath = selectedNode:GetFolder()
        local SearchString = nodePath .. "/*.mdl"

        local mdls = file.Find(SearchString, selectedNode:GetPathID())
        if ( mdls ) then
            table.sort(mdls, function(a, b) return a:lower() < b:lower() end)

            for _, v in ipairs(mdls) do
                local cp = spawnmenu.GetContentType("model")
                if ( cp ) then
                    cp(ViewPanel, { model = nodePath .. "/" .. v })
                end
            end
        end

        pnlContent:SwitchPanel(ViewPanel)
        ViewPanel.CurrentNode = selectedNode
    end

    InstallNodeRightclick(node, models)
end

--- Rebuilds the mounted-games browser tree under the given node, adding a folder per mounted game plus "All" and Garry's Mod.
---@realm client
---@param MyNode Panel The games root tree node.
local function RefreshGames(MyNode)
    local games = engine.GetGames()
    table.insert(games, { title = marauth.language:Get("spawnmenu.content.all"), folder = "GAME", icon = "all", mounted = true })
    table.insert(games, { title = "Garry's Mod", folder = "garrysmod", mounted = true })

    for _, gameInfo in SortedPairsByMemberValue(games, "title") do
        if ( !gameInfo.mounted ) then continue end

        AddBrowseContent(MyNode.ViewPanel, MyNode, gameInfo.title, "games/16/" .. (gameInfo.icon or gameInfo.folder) .. ".png", "", gameInfo.folder, MyNode.pnlContent)
    end
end

local myGamesNode

hook.Add("PopulateContent", "marauth.spawnmenu.GameProps", function(pnlContent, tree, node)
    myGamesNode = node:AddNode("#spawnmenu.category.games", "icon16/folder_database.png")
    myGamesNode.pnlContent = pnlContent

    local ViewPanel = vgui.Create("ContentContainer", pnlContent)
    ViewPanel:SetVisible(false)
    ViewPanel.IconList:SetReadOnly(true)
    myGamesNode.ViewPanel = ViewPanel

    RefreshGames(myGamesNode)
end)

hook.Add("GameContentChanged", "marauth.spawnmenu.RefreshGames", function()
    if ( !IsValid(myGamesNode) ) then return end

    myGamesNode:Clear()
    myGamesNode.ViewPanel:Clear()
    RefreshGames(myGamesNode)
end)

-- ---------------------------------------------------------------------------
-- Addon props
-- ---------------------------------------------------------------------------
local function AddRecursive(pnl, folder, path)
    local files, folders = file.Find(folder .. "*", path)
    if ( !files ) then return false end

    local added = false

    table.sort(files, function(a, b) return a:lower() < b:lower() end)

    for _, v in ipairs(files) do
        if ( !string.EndsWith(v, ".mdl") ) then continue end

        local cp = spawnmenu.GetContentType("model")
        if ( cp ) then
            cp(pnl, { model = folder .. v })
            added = true
        end
    end

    for _, v in ipairs(folders) do
        local rec = AddRecursive(pnl, folder .. v .. "/", path)
        added = added or rec
    end

    return added
end

--- Rebuilds the addon model browser tree, adding a node per mounted addon that contains models.
---@realm client
---@param MyNode Panel The addons root tree node.
local function RefreshAddons(MyNode)
    local ViewPanel = MyNode.ViewPanel

    for _, addon in SortedPairsByMemberValue(engine.GetAddons(), "title") do
        if ( !addon.downloaded or !addon.mounted ) then continue end
        if ( addon.models <= 0 ) then continue end

        local models = MyNode:AddNode(marauth.language:Get("spawnmenu.content.addon_count", addon.title, addon.models), "icon16/bricks.png")
        models.DoClick = function()
            ViewPanel:Clear()

            local anyAdded = AddRecursive(ViewPanel, "models/", addon.title)
            if ( !anyAdded ) then
                local text = "<font=ContentHeader>" .. language.GetPhrase("spawnmenu.failedtofindmodels") .. "\n\n" .. marauth.language:Get("spawnmenu.content.addon_id", tostring(addon.title), tostring(addon.wsid)) .. "</font>"

                local msg = vgui.Create("Panel", ViewPanel)
                msg.Paint = function(s, w, h)
                    local parsedShadow = markup.Parse("<colour=0,0,0,130>" .. text .. "</colour>", s:GetParent():GetWide())
                    parsedShadow:Draw(2, 2)
                    local parsed = markup.Parse(text, s:GetParent():GetWide())
                    parsed:Draw(0, 0)
                    s:SetSize(parsed:GetWidth(), parsed:GetHeight())
                end

                ViewPanel:Add(msg)
            end

            MyNode.pnlContent:SwitchPanel(ViewPanel)
        end

        models.wsid = addon.wsid
        models.searchPath = addon.title
    end
end

local myAddonsNode

hook.Add("PopulateContent", "marauth.spawnmenu.AddonProps", function(pnlContent, tree, node)
    local myViewPanel = vgui.Create("ContentContainer", pnlContent)
    myViewPanel:SetVisible(false)
    myViewPanel.IconList:SetReadOnly(true)

    myAddonsNode = node:AddNode("#spawnmenu.category.addons", "icon16/folder_database.png")
    myAddonsNode.ViewPanel = myViewPanel
    myAddonsNode.pnlContent = pnlContent

    RefreshAddons(myAddonsNode)
end)

hook.Add("GameContentChanged", "marauth.spawnmenu.RefreshAddons", function()
    if ( !IsValid(myAddonsNode) ) then return end

    myAddonsNode:Clear()
    myAddonsNode.ViewPanel:Clear()
    RefreshAddons(myAddonsNode)
end)

-- ---------------------------------------------------------------------------
-- Saves + Dupes (Workshop-backed)
-- ---------------------------------------------------------------------------
do
    local HTML = nil

    spawnmenu.AddCreationTab("#spawnmenu.category.saves", function()
        HTML = vgui.Create("DHTML")
        JS_Language(HTML)
        JS_Workshop(HTML)

        ws_save = WorkshopFileBase("save", { "save" })
        ws_save.HTML = HTML

        function ws_save:FetchLocal(offset, perpage)
            local f = file.Find("saves/*.gms", "MOD", "datedesc")
            local saves = {}

            for k, v in ipairs(f) do
                if ( k <= offset ) then continue end
                if ( k > offset + perpage ) then break end

                table.insert(saves, {
                    file        = "saves/" .. v,
                    name        = v:StripExtension(),
                    preview     = "saves/" .. v:StripExtension() .. ".jpg",
                    description = language.GetPhrase("saves.local_description"),
                })
            end

            HTML:Call("save.ReceiveLocal( " .. util.TableToJSON({ totalresults = #f, results = saves }, false) .. " )")
        end

        function ws_save:DownloadAndLoad(id)
            steamworks.DownloadUGC(id, function(name) ws_save:Load(name) end)
        end

        function ws_save:Load(filename)
            if ( string.StartsWith(filename, "content/4000") ) then
                RunConsoleCommand("gm_load", filename)
                return
            end

            local saveFile = file.Open(filename, "rb", "GAME")
            if ( !saveFile ) then
                RunConsoleCommand("gm_load", filename)
                return
            end

            saveFile:Seek(4)
            local mapFile = saveFile:ReadLine():TrimRight("\n")

            if ( mapFile == game.GetMap() ) then
                RunConsoleCommand("gm_load", filename)
            else
                Derma_Query(string.format(language.GetPhrase("saves.mapchange_message"), mapFile),
                    language.GetPhrase("saves.confirm_load_title"),
                    language.GetPhrase("saves.dialog_load"), function() RunConsoleCommand("gm_load", filename) end,
                    language.GetPhrase("dialog.cancel"))
            end
        end

        function ws_save:Publish(filename, imagename) RunConsoleCommand("save_publish", filename, imagename) end

        HTML:OpenURL("asset://garrysmod/html/saves.html")
        HTML:Call("SetMap( '" .. game.GetMap() .. "' )")

        return HTML
    end, "icon16/disk_multiple.png", 200)

    hook.Add("PostGameSaved", "marauth.spawnmenu.OnCreationsSaved", function()
        if ( !HTML ) then return end

        HTML:Call("OnGameSaved()")
    end)
end

do
    local HTML = nil
    local DupeInClipboard = false

    spawnmenu.AddCreationTab("#spawnmenu.category.dupes", function()
        HTML = vgui.Create("DHTML")
        JS_Language(HTML)
        JS_Workshop(HTML)

        ws_dupe = WorkshopFileBase("dupe", { "dupe" })
        ws_dupe.HTML = HTML

        function ws_dupe:FetchLocal(offset, perpage)
            local f = file.Find("dupes/*.dupe", "MOD", "datedesc")
            local saves = {}

            for k, v in ipairs(f) do
                if ( k <= offset ) then continue end
                if ( k > offset + perpage ) then break end

                table.insert(saves, {
                    file        = "dupes/" .. v,
                    name        = v:StripExtension(),
                    preview     = "dupes/" .. v:StripExtension() .. ".jpg",
                    description = marauth.language:Get("spawnmenu.dupe.local_description"),
                })
            end

            HTML:Call("dupe.ReceiveLocal( " .. util.TableToJSON({ totalresults = #f, results = saves }, false) .. " )")
        end

        function ws_dupe:Arm(filename)
            RunConsoleCommand("dupe_arm", filename)
        end

        function ws_dupe:DownloadAndArm(id)
            local res, msg = hook.Run("CanArmDupe", marauth.client)
            if ( res == false ) then marauth.client:ChatAddText(msg or "@spawnmenu.dupe.workshop_refused") return end

            steamworks.DownloadUGC(id, function(name) ws_dupe:Arm(name) end)
        end

        function ws_dupe:Publish(filename, imagename)
            RunConsoleCommand("dupe_publish", filename, imagename)
        end

        HTML:OpenURL("asset://garrysmod/html/dupes.html")
        HTML:Call("SetDupeSaveState( " .. tostring(DupeInClipboard) .. " )")

        return HTML
    end, "icon16/control_repeat_blue.png", 200)

    hook.Add("DupeSaveAvailable", "marauth.spawnmenu.DupeAvailable", function()
        DupeInClipboard = true
        if ( !IsValid(HTML) ) then return end

        HTML:Call("SetDupeSaveState( true )")
    end)

    hook.Add("DupeSaveUnavailable", "marauth.spawnmenu.DupeUnavailable", function()
        DupeInClipboard = false
        if ( !IsValid(HTML) ) then return end

        HTML:Call("SetDupeSaveState( false )")
    end)

    hook.Add("DupeSaved", "marauth.spawnmenu.DupeSaved", function()
        if ( !IsValid(HTML) ) then return end

        HTML:Call("ShowLocalDupes()")
    end)

    concommand.Add("dupe_show", function()
        if ( !IsValid(g_SpawnMenu) ) then return end

        g_SpawnMenu:OpenCreationMenuTab("#spawnmenu.category.dupes")

        timer.Simple(1.0, function() if ( !IsValid(HTML) ) then return end HTML:Call("ShowLocalDupes()") end)
    end, nil, "", { FCVAR_DONTRECORD })
end
