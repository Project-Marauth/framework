---@class marauth.tutorial.client
--- Client-side cache of the server's tutorial registry and the local character's tutorial state.
---@field definitions table<string, table> Locally cached tutorial definitions (display data only).
---@field state table Locally synced state blob with `focused` and `entries` fields.
marauth.tutorial.client = marauth.tutorial.client or {
    definitions = {},
    state = { focused = nil, entries = {} },
}

--- Replaces the cached registry with the server's authoritative copy. Functions are absent on the client side because the server stripped them: only display data + step structure crosses the wire.
---@realm client
net.Receive("marauth.tutorial.registry", function()
    local definitions = net.ReadTable()
    if ( !istable(definitions) ) then return end

    marauth.tutorial.client.definitions = definitions
    marauth.tutorial.definitions = definitions

    hook.Run("MarauthTutorialRegistrySynced")
end)

--- Replaces the cached per-character state with the server's copy. The UI listens for `MarauthTutorialStateSynced` to refresh.
---@realm client
net.Receive("marauth.tutorial.state", function()
    local state = net.ReadTable()
    if ( !istable(state) ) then return end

    if ( !istable(state.entries) ) then state.entries = {} end

    marauth.tutorial.client.state = state
    hook.Run("MarauthTutorialStateSynced")
end)

--- Server-pushed "open the tutorials tab" message. When `tid` is present the panel jumps directly into the checklist view for that tutorial; otherwise the overview view shows.
---@realm client
net.Receive("marauth.tutorial.open", function()
    local tid
    if ( net.ReadBool() ) then
        tid = net.ReadString()
    end

    marauth.ui = marauth.ui or {}
    local tab = marauth.ui.tab
    if ( !IsValid(tab) ) then
        tab = vgui.Create("marauth.tab")
        marauth.ui.tab = tab
    end

    if ( !IsValid(tab) or !istable(tab.tabButtons) ) then return end

    for _, button in pairs(tab.tabButtons) do
        if ( istable(button) and button.panel == "marauth.tab.tutorials" ) then
            tab:CreateTab(button)

            if ( IsValid(tab.activeTab) and isfunction(tab.activeTab.SelectTutorial) ) then
                tab.activeTab:SelectTutorial(tid)
            end

            return
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Convenience accessors used by the UI
-- ---------------------------------------------------------------------------

--- Returns the locally cached definition for `tid`, or nil.
---@realm client
---@param tid string Tutorial ID.
---@return table|nil definition
function marauth.tutorial.client:GetDefinition(tid)
    if ( !isstring(tid) ) then return nil end

    return self.definitions and self.definitions[tid]
end

--- Returns the locally cached entry for `tid`, or nil if the player has no state for that tutorial.
---@realm client
---@param tid string Tutorial ID.
---@return table|nil entry
function marauth.tutorial.client:GetEntry(tid)
    if ( !isstring(tid) ) then return nil end
    if ( !istable(self.state) or !istable(self.state.entries) ) then return nil end

    return self.state.entries[tid]
end

--- Resolves the focused tutorial's `(definition, entry, activeStep)` triple in one call. Returns nil when nothing is focused or the focused id no longer matches a known definition.
---@realm client
---@return table|nil definition
---@return table|nil entry
---@return table|nil activeStep
function marauth.tutorial.client:GetFocusedDetail()
    if ( !istable(self.state) ) then return nil end

    local tid = self.state.focused
    if ( !isstring(tid) ) then return nil end

    local def = self:GetDefinition(tid)
    if ( !istable(def) ) then return nil end
    if ( !marauth.tutorial:CanAccess(LocalPlayer(), tid) ) then return nil end

    local entry = self:GetEntry(tid)
    if ( !istable(entry) or !entry.bStarted or entry.bCompleted or entry.bAbandoned ) then
        return nil
    end

    local activeStep

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( step.Required ) then
            local stepEntry = istable(entry.steps) and entry.steps[step.ID]
            if ( !istable(stepEntry) or !stepEntry.bComplete ) then
                activeStep = step
                break
            end
        end
    end

    return def, entry, activeStep
end
