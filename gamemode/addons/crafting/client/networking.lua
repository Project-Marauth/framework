marauth.option:Add("crafting.favorites", "string", "", { networked = false })

--- Keeps local favorites limited to known recipes and a bounded persisted string.
---@param value string
---@return table favorites
---@return string canonical
function marauth.crafting:NormalizeFavorites(value)
    local candidates = {}
    for _, id in ipairs(string.Explode(",", string.sub(tostring(value or ""), 1, 4096))) do
        if ( self:GetRecipe(id) ) then candidates[id] = true end
    end

    local ordered = table.GetKeys(candidates)
    table.sort(ordered)
    local favorites, ids, length = {}, {}, 0
    for _, id in ipairs(ordered) do
        local addedLength = #id + (#ids > 0 and 1 or 0)
        if ( #ids >= 128 or length + addedLength > 4096 ) then break end

        favorites[id] = true
        ids[#ids + 1] = id
        length = length + addedLength
    end

    return favorites, table.concat(ids, ",")
end

--- Opens or refreshes the station's native crafting workspace from its owner-only snapshot.
---@realm client
---@param snapshot table
function marauth.crafting:ReceiveSnapshot(snapshot)
    if ( !istable(snapshot) or !IsValid(snapshot.station) ) then return end

    local character = LocalPlayer():GetCharacter()
    if ( !istable(character) or snapshot.characterID != character:GetID() ) then return end

    self.knownBlueprints[character:GetID()] = snapshot.blueprints or {}
    self.researchJournals[character:GetID()] = snapshot.research or {}
    self.escrowTools = snapshot.escrowTools or {}
    self.issuedRows = snapshot.issuedRows or {}
    self.lastSnapshot = snapshot

    if ( snapshot.bRefresh ) then
        if ( IsValid(self.panel) ) then
            self.panel:SetSnapshot(snapshot)
        end

        return
    end

    self:OpenWorkspace(snapshot)
end

--- Switches the existing F1 menu to crafting while preserving its character panel and tab navigation.
---@realm client
---@param snapshot? table
function marauth.crafting:OpenWorkspace(snapshot)
    if ( snapshot ) then self.lastSnapshot = snapshot end
    marauth.ui.tabLast = "marauth.tab.crafting"
    local menu = marauth.ui.tab
    if ( !IsValid(menu) ) then menu = vgui.Create("marauth.tab") end
    local button

    for _, candidate in ipairs(menu.tabButtons or {}) do
        if ( candidate.panel == "marauth.tab.crafting" ) then button = candidate end
    end

    if ( !button ) then
        menu:Remove()
        menu = vgui.Create("marauth.tab")
        for _, candidate in ipairs(menu.tabButtons or {}) do
            if ( candidate.panel == "marauth.tab.crafting" ) then button = candidate end
        end
    end

    if ( !button ) then return end

    if ( !IsValid(menu.activeTab) or !menu.activeTabButton or menu.activeTabButton.panel != "marauth.tab.crafting" ) then
        menu:CreateTab(button)
    end

    self.panel = menu.activeTab
    self.panel:SetSnapshot(snapshot or self.lastSnapshot or { stationID = "", queue = {} })
end

--- Displays a server-validated outcome alongside the current quote.
---@realm client
---@param result table
function marauth.crafting:ReceiveResult(result)
    if ( !istable(result) ) then return end

    local character = LocalPlayer():GetCharacter()
    if ( !character or result.characterID != character:GetID() ) then return end

    if ( IsValid(self.panel) ) then
        self.panel:SetResult(result)
    end
end

--- Asks for the character's storage contents, coalescing bursts of inventory updates into one request.
---@realm client
function marauth.crafting:RequestStored()
    timer.Create("marauth.crafting.stored", 0.25, 1, function()
        net.Start("marauth.crafting.requestStored")
        net.SendToServer()
    end)
end

--- Caches the owner's storage contents and redraws anything quoting them.
---@realm client
---@param payload table `characterID` and the `sources` array from `marauth.storage:GetOwnedItemCounts`.
function marauth.crafting:ReceiveStored(payload)
    local character = LocalPlayer():GetCharacter()
    if ( !istable(character) or !istable(payload) or payload.characterID != character:GetID() or !istable(payload.sources) ) then return end

    local counts = {}
    for _, source in ipairs(payload.sources) do
        for class, count in pairs(source.items) do
            counts[class] = (counts[class] or 0) + count
        end
    end

    self.storedSources = payload.sources
    self.storedCounts = counts

    if ( IsValid(self.panel) ) then
        self.panel:MarkDirty()
    end
end

net.Receive("marauth.crafting.snapshot", function()
    local bCompressed = net.ReadBool()
    local snapshot = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        snapshot = util.Decompress(snapshot)
    end

    snapshot = sfs.decode(snapshot)

    marauth.crafting:ReceiveSnapshot(snapshot)
end)

net.Receive("marauth.crafting.stored", function()
    local payload = net.ReadTable()

    marauth.crafting:ReceiveStored(payload)
end)

--- Updates only the current character's bound queue, retaining quotes and all unrelated panels.
---@param payload table
function marauth.crafting:ReceiveProgress(payload)
    local character = LocalPlayer():GetCharacter()
    local snapshot = self.lastSnapshot

    if ( !istable(character) or !istable(payload) or payload.characterID != character:GetID() or !istable(payload.queue) ) then
        return
    end

    if ( !snapshot or (IsValid(payload.station) or IsValid(snapshot.station)) and snapshot.station != payload.station ) then
        return
    end

    snapshot.queue = payload.queue

    if ( IsValid(self.panel) and self.panel.snapshot and self.panel.snapshot.station == snapshot.station ) then
        self.panel:SetProgress(payload.queue)
    end
end

net.Receive("marauth.crafting.progress", function()
    local payload = net.ReadTable()

    marauth.crafting:ReceiveProgress(payload)
end)

net.Receive("marauth.crafting.result", function()
    local result = net.ReadTable()

    marauth.crafting:ReceiveResult(result)
end)

net.Receive("marauth.crafting.blueprints", function()
    local payload = net.ReadTable()

    local character = LocalPlayer():GetCharacter()
    if ( !istable(character) or !istable(payload) or payload.characterID != character:GetID() or !istable(payload.blueprints) ) then return end

    marauth.crafting.knownBlueprints[character:GetID()] = payload.blueprints

    if ( IsValid(marauth.crafting.panel) ) then
        marauth.crafting.panel:MarkDirty()
    end
end)

--- Replaces the owner's research journal mirror and redraws the research panel.
---@realm client
---@param payload table `characterID` and `journal`.
function marauth.crafting:ReceiveResearch(payload)
    local character = LocalPlayer():GetCharacter()
    if ( !istable(character) or !istable(payload) or payload.characterID != character:GetID() or !istable(payload.journal) ) then return end

    self.researchJournals[character:GetID()] = payload.journal

    if ( IsValid(self.researchPanel) ) then
        self.researchPanel:RefreshJournal()
    end

    if ( IsValid(self.panel) ) then
        self.panel:MarkDirty()
    end
end

--- Shows the outcome of an experiment or a reverse engineering attempt on the Research page and in the open page's result line.
---@realm client
---@param result table
function marauth.crafting:ReceiveResearchResult(result)
    local character = LocalPlayer():GetCharacter()
    if ( !istable(character) or !istable(result) or result.characterID != character:GetID() ) then return end

    if ( IsValid(self.panel) ) then
        self.panel:SetResearchResult(result)
    elseif ( IsValid(self.researchPanel) ) then
        self.researchPanel:SetResult(result)
    end
end

net.Receive("marauth.crafting.research", function()
    local bCompressed = net.ReadBool()
    local payload = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payload = util.Decompress(payload)
    end

    payload = sfs.decode(payload)

    marauth.crafting:ReceiveResearch(payload)
end)

net.Receive("marauth.crafting.researchResult", function()
    local result = net.ReadTable()

    marauth.crafting:ReceiveResearchResult(result)
end)

hook.Add("OnInventoryUpdated", "marauth.crafting.inventory", function()
    local panel = marauth.crafting.panel
    if ( !IsValid(panel) ) then return end

    panel:MarkDirty()
    marauth.crafting:RequestStored()
end)

--- Redraws the workspace after the local character's skill or practice moved, which is also when a claim's repeat counts arrive.
---@realm client
---@param character table
local function RefreshForSkill(character)
    if ( character != LocalPlayer():GetCharacter() ) then return end

    local panel = marauth.crafting.panel
    if ( !IsValid(panel) ) then return end

    panel:MarkDirty()
end

hook.Add("OnSkillXPChanged", "marauth.crafting.skill", RefreshForSkill)
hook.Add("OnSkillPracticeChanged", "marauth.crafting.skill", RefreshForSkill)

hook.Add("OnCharacterUnloaded", "marauth.crafting.character", function(client)
    if ( client != LocalPlayer() ) then return end

    if ( IsValid(marauth.crafting.panel) ) then marauth.crafting.panel:Remove() end
    marauth.crafting.escrowTools = {}
    marauth.crafting.issuedRows = {}
    marauth.crafting.storedSources = {}
    marauth.crafting.storedCounts = {}
    marauth.crafting.lastSnapshot = nil
end)
