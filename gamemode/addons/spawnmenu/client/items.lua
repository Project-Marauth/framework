--- Adds an "Items" tab to the Sandbox spawnmenu so admins can drop any registered marauth item into the world. Presented with the same `ContentIcon` tiles the entity, weapon and vehicle tabs use, so an item reads as a named plate rather than an unlabelled thumbnail; the only departure is that the icon art is a live model preview, since items carry a model where those tabs carry a rendered material. Clicking asks the server to spawn a world drop in front of the requester via `spawnmenu.spawn.item`; right-click adds a give-to-self shortcut routed through `spawnmenu.give.item` alongside the shell's own copy-the-id entry. The server validates admin status on both.
---@realm client

marauth.language:AddEngine("spawnmenu.category.items", "spawnmenu.category.items")
marauth.language:AddEngine("spawnmenu.category.other", "spawnmenu.category.other")

local DEFAULT_FALLBACK_MODEL = "models/props_junk/cardboard_box004a.mdl"

hook.Add("PopulateItems", "marauth.spawnmenu.populateItems", function(pnlContent, tree, browseNode)
    local categorised = {}

    local itemList = marauth.item.stored
    if ( istable(itemList) ) then
        for _, definition in pairs(itemList) do
            if ( rawget(definition, "isBase") == true ) then continue end
            if ( !isstring(definition.model) or definition.model == "" ) then continue end

            local category = definition.category and marauth.item:GetCategoryLabel(definition.category)
                or language.GetPhrase("#spawnmenu.category.other")
            if ( !isstring(category) ) then category = tostring(category) end

            categorised[category] = categorised[category] or {}
            categorised[category][#categorised[category] + 1] = definition
        end
    end

    local customIcons = list.Get("ContentCategoryIcons")
    for categoryName, items in SortedPairs(categorised) do
        local node = tree:AddNode(marauth.language:Translate(categoryName), customIcons[categoryName] or "icon16/box.png")

        node.DoPopulate = function(self)
            if ( IsValid(self.PropPanel) ) then return end

            self.PropPanel = vgui.Create("ContentContainer", pnlContent)
            self.PropPanel:SetVisible(false)
            self.PropPanel:SetTriggerSpawnlistChange(false)

            for _, definition in SortedPairsByMemberValue(items, "name") do
                spawnmenu.CreateContentIcon("marauth_base_item", self.PropPanel, {
                    nicename = marauth.language:Translate(definition.name) or definition.id,
                    spawnname = definition.id,
                    model = definition.model,
                    skin = tonumber(definition.skin) or 0,
                    admin = true,
                })
            end
        end

        node.DoClick = function(self)
            self:DoPopulate()
            pnlContent:SwitchPanel(self.PropPanel)
        end
    end

    local firstNode = tree:Root():GetChildNode(0)
    if ( IsValid(firstNode) ) then
        firstNode:InternalDoClick()
    end
end)

spawnmenu.AddCreationTab("#spawnmenu.category.items", function()
    local ctrl = vgui.Create("SpawnmenuContentPanel")
    ctrl:EnableSearch("items", "PopulateItems")
    ctrl:CallPopulateHook("PopulateItems")

    return ctrl
end, "icon16/box.png", 30)

--- Resolves the tooltip for an item tile: its display name, plus the description on a second line when it has one. Mirrors what the inventory grid puts on a slot, and matches the entity tab enriching its own tooltip past the bare nice name.
---@realm client
---@param definition table The registered item definition.
---@param fallback string Name to fall back on when the definition names itself nothing.
---@return string tooltip
local function buildTooltip(definition, fallback)
    local name = marauth.language:Translate(isfunction(definition.GetName) and definition:GetName() or tostring(definition.name or fallback))
    local description = marauth.language:Translate(isfunction(definition.GetDescription) and definition:GetDescription() or tostring(definition.description or ""))

    if ( description == "" ) then return name end

    return name .. "\n" .. description
end

--- Builds the preview's model, tint and camera. Deferred to the tile's first paint, because painting only reaches tiles in view: a category of hundreds of items then creates only the few dozen models on screen instead of one per item the moment it opens.
---@realm client
---@param preview Panel The tile's `marauth.model` preview.
---@param obj table Icon descriptor carrying `model` and `skin`.
---@param definition table The registered item definition behind the tile.
local function loadPreview(preview, obj, definition)
    preview:SetModel(obj.model or definition.model or DEFAULT_FALLBACK_MODEL, tonumber(obj.skin) or tonumber(definition.skin) or 0)
    preview:SetProxyColors(definition.proxyColors)

    local camData = istable(definition.iconCamData) and definition.iconCamData or nil
    preview:SetEntAng(camData and camData.entAng or nil)
    preview:FitCamera(camData)
end

--- Builds an item tile through the shared live-preview tile, with the item's tooltip.
---@realm client
---@param container Panel The `ContentContainer` the tile is added to.
---@param obj table Icon descriptor carrying `spawnname`, `nicename`, `model`, `skin` and `admin`.
---@param definition table The registered item definition behind `obj.spawnname`.
---@return Panel icon The built tile.
local function buildItemIcon(container, obj, definition)
    local icon = marauth.spawnmenu:CreateModelContentIcon(container, "marauth_base_item", obj, function(preview)
        loadPreview(preview, obj, definition)
    end)

    icon:SetTooltip(buildTooltip(definition, obj.spawnname))

    return icon
end

spawnmenu.AddContentType("marauth_base_item", function(container, obj)
    if ( !isstring(obj.spawnname) or obj.spawnname == "" ) then return end

    local definition = marauth.item.stored[obj.spawnname]
    if ( !istable(definition) ) then return end

    local icon = buildItemIcon(container, obj, definition)

    icon.DoClick = function(self)
        net.Start("marauth.spawnmenu.spawn.item")
            net.WriteString(obj.spawnname)
        net.SendToServer()

        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenuExtra = function(self, menu)
        menu:AddOption(marauth.language:Get("spawnmenu.items.spawn_crosshair"), function()
            net.Start("marauth.spawnmenu.spawn.item")
                net.WriteString(obj.spawnname)
            net.SendToServer()
        end):SetIcon("icon16/brick_add.png")

        menu:AddOption(marauth.language:Get("spawnmenu.items.give_self"), function()
            net.Start("marauth.spawnmenu.give.item")
                net.WriteString(obj.spawnname)
            net.SendToServer()
        end):SetIcon("icon16/brick_go.png")
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    icon.Copy = function(self)
        local copy = buildItemIcon(self:GetParent(), obj, definition)
        copy:CopyBase(self)
        copy:SetTooltip(self:GetTooltip())
        copy.DoClick = self.DoClick
        copy.OpenMenu = self.OpenMenu
        copy.OpenMenuExtra = self.OpenMenuExtra
        copy.Copy = self.Copy

        return copy
    end

    icon.DoRightClick = function(self)
        self:OpenMenu()
    end

    if ( IsValid(container) ) then
        container:Add(icon)
    end

    return icon
end)
