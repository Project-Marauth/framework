---@class marauth.tutorial.ui
--- Client-side model for the Tutorials tab: describes each guide the character can see, sorts guides onto the tab's sub-pages, classifies checklist steps, and keeps mounted tabs refreshed when the registry or progress syncs.
---@field livePanels table<Panel, boolean> Mounted tutorials tabs, refreshed in place on every sync.
marauth.tutorial.ui = marauth.tutorial.ui or {}
marauth.tutorial.ui.livePanels = marauth.tutorial.ui.livePanels or {}

marauth.tutorial.ui.STEP_STATE_COMPLETE = "complete"
marauth.tutorial.ui.STEP_STATE_ACTIVE = "active"
marauth.tutorial.ui.STEP_STATE_PENDING = "pending"
marauth.tutorial.ui.STEP_STATE_OPTIONAL = "optional"

marauth.tutorial.ui.STATUS_FOCUSED = "focused"
marauth.tutorial.ui.STATUS_ACTIVE = "active"
marauth.tutorial.ui.STATUS_ABANDONED = "abandoned"
marauth.tutorial.ui.STATUS_COMPLETE = "complete"
marauth.tutorial.ui.STATUS_IDLE = "idle"

--- Sub-page ids of the Tutorials tab.
marauth.tutorial.ui.PAGE_ACTIVE = "active"
marauth.tutorial.ui.PAGE_COMPLETED = "completed"
marauth.tutorial.ui.PAGE_ALL = "all"

--- Category a guide files under when its definition names none.
marauth.tutorial.ui.DEFAULT_CATEGORY = "@tutorials.category.general"

--- Asks every mounted tutorials tab to refresh in place, forgetting tabs that have since been removed.
---@realm client
function marauth.tutorial.ui:RefreshLivePanels()
    for panel in pairs(self.livePanels) do
        if ( !IsValid(panel) ) then
            self.livePanels[panel] = nil
            continue
        end

        panel:Refresh()
    end
end

hook.Add("MarauthTutorialStateSynced", "marauth.tab.tutorials.refresh.state", function()
    marauth.tutorial.ui:RefreshLivePanels()
end)

hook.Add("MarauthTutorialRegistrySynced", "marauth.tab.tutorials.refresh.registry", function()
    marauth.tutorial.ui:RefreshLivePanels()
end)

--- Classifies a step as complete, active, pending, or optional for checklist rendering. The active step is the first unfinished required step.
---@realm client
---@param def table Tutorial definition.
---@param entry table|nil Per-tutorial state entry for the character.
---@param step table Step definition to classify.
---@return string state One of the STEP_STATE_* constants.
function marauth.tutorial.ui:ClassifyStep(def, entry, step)
    local stepEntry = istable(entry) and istable(entry.steps) and entry.steps[step.ID]
    if ( istable(stepEntry) and stepEntry.bComplete ) then
        return self.STEP_STATE_COMPLETE
    end

    if ( !step.Required ) then
        return self.STEP_STATE_OPTIONAL
    end

    for i = 1, #def.Steps do
        local candidate = def.Steps[i]
        if ( !candidate.Required ) then continue end

        local candidateEntry = istable(entry) and istable(entry.steps) and entry.steps[candidate.ID]
        if ( !istable(candidateEntry) or !candidateEntry.bComplete ) then
            return candidate.ID == step.ID and self.STEP_STATE_ACTIVE or self.STEP_STATE_PENDING
        end
    end

    return self.STEP_STATE_PENDING
end

--- Describes one guide for display: its definition and entry, a status, the counted steps done and in total, and the step that comes next. Counted steps are the required ones, or every step for a guide whose completion mode is "all".
---@realm client
---@param tid string Tutorial ID.
---@return table|nil guide { id, def, entry, category, status, bStarted, done, total, activeStep?, activeOrdinal?, startedAt, completedAt }, or nil when the guide is unknown or out of reach.
function marauth.tutorial.ui:Describe(tid)
    local client = marauth.client
    if ( !IsValid(client) or !istable(marauth.tutorial.client) ) then return nil end

    local def = marauth.tutorial.client:GetDefinition(tid)
    if ( !istable(def) or !istable(def.Steps) ) then return nil end
    if ( !marauth.tutorial:CanAccess(client, tid) ) then return nil end

    local character = client:GetCharacter()
    local entry = marauth.tutorial.client:GetEntry(tid)
    local bStarted = istable(entry) and entry.bStarted == true
    local bComplete = bStarted and marauth.tutorial:IsComplete(character, tid)
    local activeID = bStarted and !bComplete and marauth.tutorial:GetActiveStep(character, tid) or nil
    local bCountAll = def.CompletionMode == "all"

    local guide = {
        id = tid,
        def = def,
        entry = entry,
        category = isstring(def.Category) and def.Category != "" and def.Category or self.DEFAULT_CATEGORY,
        bStarted = bStarted,
        done = 0,
        total = 0,
        startedAt = istable(entry) and tonumber(entry.startedAt) or 0,
        completedAt = istable(entry) and tonumber(entry.completedAt) or 0,
    }

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( !bCountAll and !step.Required ) then continue end

        guide.total = guide.total + 1

        if ( marauth.tutorial:IsStepComplete(character, tid, step.ID) ) then
            guide.done = guide.done + 1
        end

        if ( step.ID == activeID ) then
            guide.activeStep = step
            guide.activeOrdinal = guide.total
        end
    end

    if ( !bStarted ) then
        guide.status = self.STATUS_IDLE
    elseif ( bComplete ) then
        guide.status = self.STATUS_COMPLETE
    elseif ( entry.bAbandoned ) then
        guide.status = self.STATUS_ABANDONED
    elseif ( marauth.tutorial:GetFocused(character) == tid ) then
        guide.status = self.STATUS_FOCUSED
    else
        guide.status = self.STATUS_ACTIVE
    end

    return guide
end

--- Describes every guide the character can see, keyed by tutorial ID.
---@realm client
---@return table<string, table> guides
function marauth.tutorial.ui:DescribeAll()
    local guides = {}
    local definitions = istable(marauth.tutorial.client) and marauth.tutorial.client.definitions or {}

    for tid in pairs(definitions) do
        local guide = self:Describe(tid)
        if ( guide ) then
            guides[tid] = guide
        end
    end

    return guides
end

--- Whether the tab keeps a separate Completed page, which `marauth.tutorial.config.bOverviewIncludesCompleted` controls. Without it, finished guides are found under All guides only.
---@realm client
---@return boolean
function marauth.tutorial.ui:HasCompletedPage()
    return marauth.tutorial.config.bOverviewIncludesCompleted != false
end

--- The sub-page a guide lives on: open and abandoned guides in progress, finished ones under Completed, and guides not yet started under All guides.
---@realm client
---@param guide table A guide from `Describe`.
---@return string pageID
function marauth.tutorial.ui:GetHomePage(guide)
    if ( guide.status == self.STATUS_IDLE ) then
        return self.PAGE_ALL
    end

    if ( guide.status == self.STATUS_COMPLETE ) then
        return self:HasCompletedPage() and self.PAGE_COMPLETED or self.PAGE_ALL
    end

    return self.PAGE_ACTIVE
end

--- Whether a guide is listed on a sub-page. All guides lists everything; the other pages list the guides that live there.
---@realm client
---@param guide table
---@param pageID string
---@return boolean
function marauth.tutorial.ui:IsOnPage(guide, pageID)
    if ( pageID == self.PAGE_ALL ) then return true end

    return self:GetHomePage(guide) == pageID
end

--- One line saying where a guide stands, for its list row.
---@realm client
---@param guide table
---@return string summary
function marauth.tutorial.ui:GetSummary(guide)
    if ( guide.status == self.STATUS_IDLE ) then
        return marauth.language:Get("tutorials.status.idle")
    end

    if ( guide.status == self.STATUS_COMPLETE ) then
        return guide.completedAt > 0 and marauth.language:Get("tutorials.summary.completed.at", marauth.kit.RelativeTime(guide.completedAt)) or marauth.language:Get("tutorials.summary.completed")
    end

    if ( guide.status == self.STATUS_ABANDONED ) then
        return marauth.language:Get("tutorials.status.abandoned")
    end

    if ( istable(guide.activeStep) ) then
        return marauth.language:Get("tutorials.summary.next", guide.activeStep.Name or guide.activeStep.ID)
    end

    return marauth.language:Get("tutorials.status.active")
end
