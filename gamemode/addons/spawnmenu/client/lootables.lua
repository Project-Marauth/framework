--- Client half of the Entities tab's lootables category: one tile per registered lootable type and world model, titled with the type's name and showing the model as its icon. Types live on the server only, so the category asks for its catalogue the first time it opens and fills in when the answer arrives. Clicking a tile spawns it through `gm_spawnsent`.
---@realm client

-- Spawn class -> world model of every tile the last catalogue named, so a tile rebuilt from a saved spawnlist, which keeps no model, still finds one.
marauth.spawnmenu.lootableModels = marauth.spawnmenu.lootableModels or {}

--- Builds a lootable tile: the shared live-preview tile showing the container's model, with its name and model path as the tooltip.
---@realm client
---@param container Panel|nil The `ContentContainer` the tile is added to.
---@param obj table Icon descriptor carrying `spawnname`, `nicename` and `admin`.
---@param model string World model the tile shows.
---@return Panel icon The built tile.
local function buildLootableIcon(container, obj, model)
    local icon = marauth.spawnmenu:CreateModelContentIcon(container, "marauth_lootable", obj, function(preview)
        preview:SetModel(model, 0)
        preview:FitCamera()
    end)

    icon:SetTooltip((obj.nicename or obj.spawnname) .. "\n" .. model)

    return icon
end

spawnmenu.AddContentType("marauth_lootable", function(container, obj)
    if ( !isstring(obj.spawnname) or obj.spawnname == "" ) then return end

    local model = isstring(obj.model) and obj.model or marauth.spawnmenu.lootableModels[obj.spawnname]
    if ( !isstring(model) or model == "" ) then return end

    local icon = buildLootableIcon(container, obj, model)

    icon.DoClick = function(self)
        RunConsoleCommand("gm_spawnsent", obj.spawnname)
        surface.PlaySound("ui/buttonclickrelease.wav")
    end

    icon.OpenMenu = icon.OpenGenericSpawnmenuRightClickMenu

    icon.Copy = function(self)
        local copy = buildLootableIcon(self:GetParent(), obj, model)
        copy:CopyBase(self)
        copy.DoClick = self.DoClick
        copy.OpenMenu = self.OpenMenu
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

--- Populates the lootables category node: creates its empty container and asks the server for the catalogue, which `FillLootables` adds once it arrives.
---@realm client
---@param node Panel The category's tree node.
---@param pnlContent Panel The creation tab's content panel.
function marauth.spawnmenu:PopulateLootables(node, pnlContent)
    if ( IsValid(node.PropPanel) ) then return end

    node.PropPanel = vgui.Create("ContentContainer", pnlContent)
    node.PropPanel:SetVisible(false)
    node.PropPanel:SetTriggerSpawnlistChange(false)

    self.lootablePanel = node.PropPanel

    net.Start("marauth.spawnmenu.lootables.request")
    net.SendToServer()
end

--- Adds a tile per catalogue entry to the lootables container that asked for it, sorted by name and then by spawn class. Entries that are not well formed are skipped.
---@realm client
---@param entries table Array of `{ class = string, name = string, model = string }` from the server.
function marauth.spawnmenu:FillLootables(entries)
    if ( !istable(entries) ) then return end

    local tiles = {}
    for _, entry in ipairs(entries) do
        if ( !istable(entry) or !isstring(entry.class) or !isstring(entry.model) or entry.model == "" ) then continue end

        self.lootableModels[entry.class] = entry.model

        tiles[#tiles + 1] = {
            class = entry.class,
            name = tostring(marauth.language:Translate(isstring(entry.name) and entry.name or entry.class)),
            model = entry.model,
        }
    end

    local panel = self.lootablePanel
    if ( !IsValid(panel) or panel.bLootablesFilled ) then return end

    panel.bLootablesFilled = true

    table.sort(tiles, function(a, b)
        if ( a.name == b.name ) then return a.class < b.class end

        return a.name < b.name
    end)

    for _, tile in ipairs(tiles) do
        spawnmenu.CreateContentIcon("marauth_lootable", panel, {
            nicename = tile.name,
            spawnname = tile.class,
            model = tile.model,
            admin = true,
        })
    end
end

net.Receive("marauth.spawnmenu.lootables", function()
    local bCompressed = net.ReadBool()
    local entries = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        entries = util.Decompress(entries)
    end

    entries = sfs.decode(entries)

    marauth.spawnmenu:FillLootables(entries)
end)
