--- The Tutorials tab of the F1 menu, built on the menu kit: sub-pages for guides in progress, completed and all, each a list beside the open guide's checklist. It refreshes in place whenever the registry or the character's progress syncs.
---@realm client

local kit = marauth.kit

--- Seconds after a player's own action during which the open guide follows itself onto the page it moved to.
local FOLLOW_WINDOW = 5

--- Rail caption per guide status.
local STATUS_CAPTIONS = {
    focused = "tutorials.status.focused",
    active = "tutorials.status.active",
    abandoned = "tutorials.status.abandoned",
    complete = "tutorials.status.complete",
    idle = "tutorials.status.idle",
}

--- Adds the Tutorials entry to the F1 menu's tab buttons.
---@realm client
---@param buttons table
function marauth.tutorial.ui:AddTabButton(buttons)
    buttons[#buttons + 1] = {
        title = "@tutorials.tab.title",
        description = "@tutorials.tab.description",
        icon = MARAUTH_MATERIAL_ICON_COMPASS,
        glyph = "compass",
        panel = "marauth.tab.tutorials",
        callback = function(panel)
            panel:SetView("overview")
        end,
    }
end

hook.Add("CreateTabButtons", "marauth.tab.buttons.tutorials", function(buttons)
    marauth.tutorial.ui:AddTabButton(buttons)
end)

---@class marauth.tab.tutorials : EditablePanel
--- Tab panel: a `marauth.kit.shell` whose pages are `marauth.tutorial.guides`, plus the checklist builder those pages call into.
---@field selectedTutorialId string|nil The guide opened last, kept for `SetView("checklist")`.
local PANEL = {}

function PANEL:Init()
    self.selectedTutorialId = nil
    self.pages = {}
    self.guides = marauth.tutorial.ui:DescribeAll()

    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)
    self.shell:SetMemoryKey("tutorials")
    self.shell:SetPages(self:GetPageDefinitions())
    self.shell:Open()

    marauth.tutorial.ui.livePanels[self] = true
end

function PANEL:OnRemove()
    marauth.tutorial.ui.livePanels[self] = nil
end

--- The shell's page definitions, with the current guide counts. Also records the page ids for later count updates.
---@realm client
---@return table
function PANEL:GetPageDefinitions()
    local ui = marauth.tutorial.ui
    local definitions = {
        { id = ui.PAGE_ACTIVE, title = marauth.language:Get("tutorials.page.active"), order = 1 },
        { id = ui.PAGE_ALL, title = marauth.language:Get("tutorials.page.all"), order = 3 },
    }

    if ( ui:HasCompletedPage() ) then
        definitions[#definitions + 1] = { id = ui.PAGE_COMPLETED, title = marauth.language:Get("tutorials.page.completed"), order = 2 }
    end

    self.pageIDs = {}

    for i = 1, #definitions do
        local definition = definitions[i]
        self.pageIDs[i] = definition.id
        definition.bKeepAlive = true
        definition.count = self:CountGuides(definition.id)

        definition.build = function(container)
            self:BuildPage(container, definition.id)
        end
    end

    return definitions
end

--- Builds a sub-page into the container the shell made for it.
---@realm client
---@param container Panel
---@param pageID string
function PANEL:BuildPage(container, pageID)
    local page = container:Add("marauth.tutorial.guides")
    page:Dock(FILL)
    page:Setup(self, pageID)

    self.pages[pageID] = page
end

--- The described guide for an id, from the last refresh.
---@realm client
---@param tid string
---@return table|nil
function PANEL:GetGuide(tid)
    return isstring(tid) and self.guides[tid] or nil
end

--- The guides listed on a sub-page, in no particular order.
---@realm client
---@param pageID string
---@return table guides
function PANEL:GetGuidesFor(pageID)
    local ui = marauth.tutorial.ui
    local out = {}

    for _, guide in pairs(self.guides) do
        if ( ui:IsOnPage(guide, pageID) ) then
            out[#out + 1] = guide
        end
    end

    return out
end

--- The count a sub-page shows in the strip; nil hides it for an empty page.
---@realm client
---@param pageID string
---@return number|nil
function PANEL:CountGuides(pageID)
    local count = #self:GetGuidesFor(pageID)

    return count > 0 and count or nil
end

--- Re-reads every guide and refreshes the counts and every built page in place. Called by `marauth.tutorial.ui:RefreshLivePanels` on each sync.
---@realm client
function PANEL:Refresh()
    if ( !IsValid(self.shell) ) then return end

    self.guides = marauth.tutorial.ui:DescribeAll()

    for i = 1, #self.pageIDs do
        self.shell:SetPageCount(self.pageIDs[i], self:CountGuides(self.pageIDs[i]))
    end

    for id, page in pairs(self.pages) do
        if ( !IsValid(page) ) then
            self.pages[id] = nil
            continue
        end

        page:Populate(true)
    end

    self:FollowGuide()
end

--- After the player restarts a guide or finishes its last step, follows that guide onto the page it moved to.
---@realm client
function PANEL:FollowGuide()
    local tid = self.followID
    if ( !tid ) then return end

    self.followID = nil
    if ( RealTime() > ( self.followUntil or 0 ) ) then return end

    local guide = self:GetGuide(tid)
    if ( !guide ) then return end
    if ( marauth.tutorial.ui:GetHomePage(guide) == self.shell:GetActiveID() ) then return end

    self:SelectTutorial(tid)
end

--- Marks a guide to be followed if the next sync moves it to another page.
---@realm client
---@param tid string
function PANEL:SetFollow(tid)
    self.followID = tid
    self.followUntil = RealTime() + FOLLOW_WINDOW
end

--- Called by a page when it opens a guide.
---@realm client
---@param tid string
function PANEL:OnGuideOpened(tid)
    self.selectedTutorialId = tid
end

--- Switches the view. "overview" opens the last sub-page the player used; "checklist" reopens the last opened guide.
---@realm client
---@param mode string "overview" or "checklist".
function PANEL:SetView(mode)
    if ( mode == "checklist" and isstring(self.selectedTutorialId) ) then
        self:SelectTutorial(self.selectedTutorialId)
        return
    end

    self.shell:Open()
end

--- Opens a guide's checklist on the page it lives on. Used by the server-pushed `tutorial.open` message; an unknown or empty id falls back to the overview.
---@realm client
---@param tid string|nil
function PANEL:SelectTutorial(tid)
    local guide = self:GetGuide(tid)
    if ( !guide ) then
        self.selectedTutorialId = nil
        self:SetView("overview")
        return
    end

    self.selectedTutorialId = tid

    local pageID = marauth.tutorial.ui:GetHomePage(guide)
    self.shell:SelectPage(pageID)

    local page = self.pages[pageID]
    if ( !IsValid(page) ) then return end

    page:OpenGuide(tid)
end

--- Builds a guide's checklist into the split's detail page.
---@realm client
---@param detail Panel A `marauth.kit.page`.
---@param tid string
---@param page Panel The `marauth.tutorial.guides` page it opens on.
function PANEL:BuildChecklist(detail, tid, page)
    local guide = self:GetGuide(tid)
    if ( !guide ) then
        detail:Empty(marauth.language:Get("tutorials.unavailable.title"), marauth.language:Get("tutorials.unavailable.body"))
        return
    end

    local def = guide.def
    local name = tostring(marauth.language:Translate(def.Name or guide.id))
    local summary = isstring(def.Description) and marauth.language:Translate(def.Description) or nil
    local description = summary != name and summary or nil

    detail:Hero(name, marauth.language:Translate(guide.category), description)

    self:AddChecklistRail(detail, guide, page)
    self:AddChecklistNext(detail, guide)
    self:AddChecklistActions(detail, guide)
    self:AddChecklistSteps(detail, guide)
    self:AddChecklistRewards(detail, guide)
    self:AddChecklistRecord(detail, guide)
end

--- Adds the progress rail: the guide's status, its counted steps, and a fill that eases on from where it was before a refresh.
---@realm client
---@param detail Panel
---@param guide table
---@param page Panel
function PANEL:AddChecklistRail(detail, guide, page)
    local ui = marauth.tutorial.ui
    local fraction = guide.total > 0 and guide.done / guide.total or 0
    local accent

    if ( guide.status == ui.STATUS_COMPLETE ) then
        accent = MARAUTH_COLOR_SUCCESS
    elseif ( !self:IsUnderway(guide) ) then
        accent = MARAUTH_COLOR_GRAY
    end

    local rail = kit.Progress(detail, 0, marauth.language:Get(STATUS_CAPTIONS[guide.status]), marauth.language:Get("tutorials.progress.count", guide.done, guide.total), accent)
    rail:SetFraction(page:GetRailFraction(guide.id), true)
    rail:SetFraction(fraction)
    rail:DockMargin(0, 0, 0, ScreenScale(5))

    page:SetRailFraction(guide.id, fraction)
end

--- Adds the call-out for the step to do now, or a line explaining why there is none.
---@realm client
---@param detail Panel
---@param guide table
function PANEL:AddChecklistNext(detail, guide)
    local ui = marauth.tutorial.ui

    if ( guide.status == ui.STATUS_IDLE ) then
        detail:Body(marauth.language:Get("tutorials.next.notstarted"), MARAUTH_COLOR_WHITE_40):DockMargin(0, 0, 0, ScreenScale(5))
        return
    end

    if ( guide.status == ui.STATUS_ABANDONED ) then
        detail:Body(marauth.language:Get("tutorials.next.abandoned"), MARAUTH_COLOR_WHITE_40)
        return
    end

    local step = guide.activeStep
    if ( !istable(step) or guide.status == ui.STATUS_COMPLETE ) then return end

    local callout = detail:Add("marauth.tutorial.nextstep")
    callout:Dock(TOP)
    callout:DockMargin(0, ScreenScale(1), 0, ScreenScale(3))
    callout:SetStep(step, guide.activeOrdinal, guide.total)

    if ( step.CompletionMode == "manual" ) then
        callout:SetAction(marauth.language:Get("tutorials.action.markdone"), function()
            self:MarkStepDone(guide.id, step.ID)
        end, marauth.language:Get("tutorials.action.markdone"), marauth.language:Get("tutorials.action.markdone.tip"))
    end

    kit.Stamp(detail, callout)
end

--- Adds the guide's actions: focus or unfocus it on the HUD, and restart it behind a confirmation.
---@realm client
---@param detail Panel
---@param guide table
function PANEL:AddChecklistActions(detail, guide)
    local ui = marauth.tutorial.ui
    if ( !guide.bStarted ) then return end

    local actions = detail:Actions()
    local tid = guide.id

    if ( guide.status == ui.STATUS_FOCUSED ) then
        kit.Action(actions, marauth.language:Get("tutorials.action.unfocus"), function()
            self:SetFocus(nil)
        end, { tip = marauth.language:Get("tutorials.action.unfocus"), tipBody = marauth.language:Get("tutorials.action.unfocus.tip") })
    elseif ( guide.status == ui.STATUS_ACTIVE ) then
        kit.Action(actions, marauth.language:Get("tutorials.action.focus"), function()
            self:SetFocus(tid)
        end, { tip = marauth.language:Get("tutorials.action.focus"), tipBody = marauth.language:Get("tutorials.action.focus.tip") })
    end

    kit.Action(actions, marauth.language:Get("tutorials.action.restart"), function()
        self:ConfirmRestart(guide)
    end, { accent = MARAUTH_COLOR_ERROR, tip = marauth.language:Get("tutorials.action.restart"), tipBody = marauth.language:Get("tutorials.action.restart.tip") })
end

--- Whether a guide is being worked through: started, not finished and not set aside.
---@realm client
---@param guide table
---@return boolean
function PANEL:IsUnderway(guide)
    local ui = marauth.tutorial.ui

    return guide.status == ui.STATUS_FOCUSED or guide.status == ui.STATUS_ACTIVE
end

--- Adds the step checklist. Only a guide that is underway has a current step; in any other guide that step reads as pending.
---@realm client
---@param detail Panel
---@param guide table
function PANEL:AddChecklistSteps(detail, guide)
    local ui = marauth.tutorial.ui
    local steps = guide.def.Steps
    local bUnderway = self:IsUnderway(guide)

    detail:Section(marauth.language:Get("tutorials.section.steps"), { trailing = guide.done .. " / " .. guide.total })

    local bAfterComplete = false

    for i = 1, #steps do
        local step = steps[i]
        local state = ui:ClassifyStep(guide.def, guide.entry, step)
        if ( state == ui.STEP_STATE_ACTIVE and !bUnderway ) then
            state = ui.STEP_STATE_PENDING
        end

        local stepEntry = istable(guide.entry) and istable(guide.entry.steps) and guide.entry.steps[step.ID]

        local row = detail:Add("marauth.tutorial.step")
        row:Dock(TOP)
        row:SetStep(step, state, i == 1, i == #steps, bAfterComplete, istable(stepEntry) and tonumber(stepEntry.completedAt) or nil)
        kit.Stamp(detail, row)

        bAfterComplete = state == ui.STEP_STATE_COMPLETE
    end
end

--- Adds the rewards line, when the definition carries one.
---@realm client
---@param detail Panel
---@param guide table
function PANEL:AddChecklistRewards(detail, guide)
    local rewards = guide.def.RewardsDisplay
    if ( !isstring(rewards) or rewards == "" ) then return end

    detail:Section(marauth.language:Get("tutorials.section.rewards"))
    detail:Body(marauth.language:Translate(rewards), MARAUTH_COLOR_WHITE_70)
end

--- Adds when the guide was started and finished.
---@realm client
---@param detail Panel
---@param guide table
function PANEL:AddChecklistRecord(detail, guide)
    if ( !guide.bStarted ) then return end

    detail:Section(marauth.language:Get("tutorials.section.record"))

    if ( guide.startedAt > 0 ) then
        detail:Detail(marauth.language:Get("tutorials.detail.started"), kit.RelativeTime(guide.startedAt))
    end

    if ( guide.status == marauth.tutorial.ui.STATUS_COMPLETE and guide.completedAt > 0 ) then
        detail:Detail(marauth.language:Get("tutorials.detail.completed"), kit.RelativeTime(guide.completedAt), MARAUTH_COLOR_SUCCESS)
    end

    detail:Detail(marauth.language:Get("tutorials.detail.repeatable"), guide.def.Repeatable and marauth.language:Get("tutorials.value.yes") or marauth.language:Get("tutorials.value.no"), MARAUTH_COLOR_WHITE_60)
end

--- Asks the server to focus a guide, or to clear the focus when given nil.
---@realm client
---@param tid string|nil
function PANEL:SetFocus(tid)
    net.Start("marauth.tutorial.focus")
        net.WriteBool(tid != nil)
        if ( tid != nil ) then
            net.WriteString(tid)
        end
    net.SendToServer()
end

--- Asks the server to finish a manual step, following the guide if that completes it.
---@realm client
---@param tid string
---@param sid string
function PANEL:MarkStepDone(tid, sid)
    self:SetFollow(tid)

    net.Start("marauth.tutorial.complete")
        net.WriteString(tid)
        net.WriteString(sid)
    net.SendToServer()
end

--- Asks for confirmation before restarting a guide.
---@realm client
---@param guide table
function PANEL:ConfirmRestart(guide)
    local tid = guide.id
    local name = tostring(marauth.language:Translate(guide.def.Name or tid))

    kit.Confirm(marauth.language:Get("tutorials.action.restart"), marauth.language:Get("tutorials.restart.body", name), marauth.language:Get("tutorials.restart.confirm"), MARAUTH_COLOR_ERROR, function()
        self:RestartGuide(tid)
    end)
end

--- Asks the server to restart a guide, following it back onto the in-progress page while the tab is still open.
---@realm client
---@param tid string
function PANEL:RestartGuide(tid)
    if ( IsValid(self) ) then
        self:SetFollow(tid)
    end

    net.Start("marauth.tutorial.restart")
        net.WriteString(tid)
    net.SendToServer()
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.tab.tutorials", PANEL, "EditablePanel")
