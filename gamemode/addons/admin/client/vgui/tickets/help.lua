--- The Support page of F1 Help: a player's own tickets beside the one they picked, a form for a new one, and a line saying whether the desk can reach the platform. Everything on it updates as it happens, whether the change was made on the website, by staff on another server, or here.
---@realm client

local tickets = marauth.admin.tickets
local kit = marauth.kit

hook.Add("CreateHelpTabs", "marauth.help.tickets", function(tabs)
    local unread = tickets:GetUnreadCount()

    tabs[#tabs + 1] = {
        id = "tickets",
        title = marauth.language:Get("admin.panel.help.tickets.tab"),
        panel = "marauth.help.tickets",
        order = 5,
        count = unread > 0 and unread or nil,
    }
end)

---@class marauth.help.tickets : EditablePanel
--- The page itself. Holds no ticket state of its own: it redraws from `marauth.admin.tickets.mine` whenever that changes.
local PANEL = {}

function PANEL:Init()
    self.rows = {}
    self.hooks = {}

    self.status = self:Add("marauth.admin.status")
    self.status:Dock(TOP)
    self.status:DockMargin(0, ScreenScale(1), 0, 0)
    kit.Stamp(self, self.status)

    self.actions = kit.Actions(self)
    self.actions:DockMargin(0, ScreenScale(4), 0, 0)

    kit.Action(self.actions, marauth.language:Get("admin.panel.tickets.action.new"), function()
        self:OpenForm()
    end, { bPrimary = true, tip = marauth.language:Get("admin.panel.tickets.action.new"), tipBody = marauth.language:Get("admin.panel.tickets.action.new.body") })

    self.websiteAction = kit.Action(self.actions, marauth.language:Get("admin.panel.tickets.action.website"), function()
        tickets:OpenOnWebsite()
    end, { tip = marauth.language:Get("admin.panel.tickets.action.website"), tipBody = marauth.language:Get("admin.panel.tickets.help.website.body") })

    self.divider = self:Add("Panel")
    self.divider:Dock(TOP)
    self.divider:SetTall(ScreenScale(9))
    self.divider:SetMouseInputEnabled(false)
    self.divider.Think = kit.ApplyReveal

    self.divider.Paint = function(_, width, height)
        kit.Rule(0, math.floor(height / 2), width, MARAUTH_COLOR_WHITE_10)
    end

    kit.Stamp(self, self.divider)

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetListWidth(0.42, 120, 175)
    self.split:SetEmptyText(marauth.language:Get("admin.panel.tickets.help.empty.title"), marauth.language:Get("admin.panel.tickets.help.empty.body"))

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self.list = self.split:GetList()
    self.detail = self.split:GetDetail()

    self:Listen("OnTicketsChanged")
    self:Listen("OnTicketThreadChanged")
    self:Listen("OnTicketDeskStateChanged")

    if ( tickets.bAvailable ) then
        tickets:RequestMine()
    end

    self:Populate(true)
end

--- Listens for a hook that means the page's data changed; the listener removes itself with the page.
---@realm client
---@param event string
function PANEL:Listen(event)
    local id = "marauth.help.tickets." .. tostring(self)
    self.hooks[event] = id

    hook.Add(event, id, function(...)
        if ( !IsValid(self) ) then
            hook.Remove(event, id)
            return
        end

        self:OnListenedEvent(event, ...)
    end)
end

function PANEL:OnRemove()
    for event, id in pairs(self.hooks) do
        hook.Remove(event, id)
    end
end

--- Redraws what a change touched: the list for a change to this player's tickets, the open conversation for its own updates, and the state line for the link, reading the tickets once the link comes back.
---@realm client
---@param event string
---@param subject? string The view for a ticket change, the ticket id for a conversation change.
function PANEL:OnListenedEvent(event, subject)
    if ( event == "OnTicketsChanged" ) then
        if ( subject != MARAUTH_TICKET_VIEW_MEMBER ) then return end

        self:Populate(false)
        return
    end

    if ( event == "OnTicketThreadChanged" ) then
        if ( IsValid(self.thread) and self.thread.ticketID == subject ) then
            self.thread:Sync()
        end

        return
    end

    if ( tickets.bAvailable and !tickets.mine.bLoaded and !tickets.mine.bLoading ) then
        tickets:RequestMine()
    end

    self:RefreshStatus()

    if ( IsValid(self.thread) ) then
        self.thread:RefreshLock()
    end
end

--- Rewrites the state line and its readout.
---@realm client
function PANEL:RefreshStatus()
    local mine = tickets.mine
    local open, closed = 0, 0

    for _, summary in ipairs(mine.tickets) do
        if ( summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then
            closed = closed + 1
        else
            open = open + 1
        end
    end

    local unread = tickets:GetUnreadCount()
    local meta = unread > 0 and marauth.language:Get("admin.panel.tickets.help.counts.news", open, closed, unread) or marauth.language:Get("admin.panel.tickets.help.counts", open, closed)

    if ( !tickets.bAvailable and !mine.bLoaded ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.unavailable.title"), MARAUTH_COLOR_WARNING, marauth.language:Get(tickets:HasWebsite() and "admin.panel.tickets.help.unavailable.website" or "admin.panel.tickets.help.unavailable.body"))
        self.status:SetPulse(false)
    elseif ( !tickets.bAvailable ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.reconnecting.title"), MARAUTH_COLOR_WARNING, marauth.language:Get("admin.panel.tickets.help.reconnecting.body"), meta)
        self.status:SetPulse(true)
    elseif ( mine.problem and !mine.bLoaded ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.unavailable.title"), MARAUTH_COLOR_WARNING, marauth.language:Translate(mine.problem))
        self.status:SetPulse(false)
    elseif ( !mine.bLoaded ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.loading.title"), MARAUTH_COLOR_WHITE, marauth.language:Get("admin.panel.tickets.help.loading.body"))
        self.status:SetPulse(true)
    else
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.help.title"), MARAUTH_COLOR_WHITE, marauth.language:Get("admin.panel.tickets.help.body"), meta)
        self.status:SetPulse(false)
    end

    self.websiteAction:SetVisible(tickets:HasWebsite())
    self.actions:InvalidateLayout()
end

--- Rebuilds the list of tickets, active ones first, then the strip's count, the state line and the open conversation.
---@realm client
---@param bAnimate? boolean Replay the reveal cascade, for a change the player asked for.
function PANEL:Populate(bAnimate)
    if ( !IsValid(self.list) ) then return end

    local scroll = self.list:GetScrollY()
    self.list:Reset(true)

    local active, closed = {}, {}
    for _, summary in ipairs(tickets.mine.tickets) do
        if ( summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then
            closed[#closed + 1] = summary
        else
            active[#active + 1] = summary
        end
    end

    self.rows = {}

    if ( #active + #closed == 0 ) then
        local title, body = self:GetEmptyText()
        local empty = self.list:Empty(title, body)
        if ( !bAnimate ) then self.Settle(empty) end
    else
        self:AddGroup(marauth.language:Get("admin.panel.tickets.group.active"), active, bAnimate)
        self:AddGroup(marauth.language:Get("admin.panel.tickets.group.closed"), closed, bAnimate)
    end

    self:RefreshStatus()
    self:UpdatePageCount()

    if ( isstring(self.selectedID) and !tickets.mine.byID[self.selectedID] and tickets.mine.bLoaded ) then
        self.selectedID = nil
        self.split:ClearDetail()
    elseif ( IsValid(self.thread) ) then
        self.thread:Sync()
    end

    self.list:GetCanvas():InvalidateLayout(true)
    self.list:InvalidateLayout(true)
    self.list:JumpTo(scroll)
end

--- What the list says when it has nothing to show.
---@realm client
---@return string title
---@return string body
function PANEL:GetEmptyText()
    if ( !tickets.bAvailable and !tickets.mine.bLoaded ) then
        return marauth.language:Get("admin.panel.tickets.unavailable.title"), marauth.language:Get("admin.panel.tickets.help.unavailable.empty")
    end

    if ( !tickets.mine.bLoaded ) then
        return marauth.language:Get("admin.panel.tickets.loading.title"), marauth.language:Get("admin.panel.tickets.help.loading.empty")
    end

    return marauth.language:Get("admin.panel.tickets.help.none.title"), marauth.language:Get("admin.panel.tickets.help.none.body")
end

--- Marks a panel as already revealed, so an in-place refresh does not fade it in again.
---@realm client
---@param panel Panel
function PANEL.Settle(panel)
    if ( !IsValid(panel) ) then return end

    panel.fRevealStart = nil
    panel.bKitRevealed = true
    panel:SetAlpha(255)
end

--- Docks one group of tickets under its heading.
---@realm client
---@param title string
---@param group table
---@param bAnimate? boolean
function PANEL:AddGroup(title, group, bAnimate)
    if ( #group == 0 ) then return end

    local section = self.list:Section(title, { index = false, trailing = tostring(#group) })
    if ( !bAnimate ) then self.Settle(section) end

    for i = 1, #group do
        local row = self:BuildRow(group[i])
        if ( !bAnimate ) then self.Settle(row) end
    end
end

--- Docks one ticket's row: its subject, where it stands and how long ago it last moved, and a tag when there is news.
---@realm client
---@param summary table
---@return Panel row
function PANEL:BuildRow(summary)
    local row = self.list:Add("marauth.admin.record")
    row:Dock(TOP)
    kit.Stamp(self.list, row)

    local bUnread = tickets:IsUnreadHere(summary, MARAUTH_TICKET_VIEW_MEMBER)
    row:SetInfo(summary.subject, nil, bUnread and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_80)

    if ( bUnread ) then
        row:SetTag(marauth.language:Get("admin.panel.tickets.tag.new"), MARAUTH_COLOR_INFO)
    end

    row:SetTicker(function(this)
        this:SetSecondary(marauth.language:Get("admin.panel.pair", tickets:GetStatusLabel(summary.status, MARAUTH_TICKET_VIEW_MEMBER), kit.RelativeTime(tickets:ToSeconds(summary.lastMessageAt))))
    end)

    row:SetSelected(summary.id == self.selectedID)
    row:SetClickable(true)
    row.ticketID = summary.id

    row.DoClick = function()
        self:SelectTicket(summary.id)
    end

    kit.Tip(row, summary.subject, marauth.language:Get("admin.panel.pair", summary.ref, tickets:GetCategoryName(summary.category)))

    self.rows[#self.rows + 1] = row

    return row
end

--- Moves the selection marker to the picked ticket's row.
---@realm client
function PANEL:MarkSelection()
    for i = 1, #self.rows do
        local row = self.rows[i]
        if ( IsValid(row) ) then
            row:SetSelected(row.ticketID == self.selectedID)
        end
    end
end

--- Opens a ticket's conversation beside the list.
---@realm client
---@param ticketID string
function PANEL:SelectTicket(ticketID)
    if ( !tickets.mine.byID[ticketID] ) then return end

    self.selectedID = ticketID
    self:MarkSelection()

    self.split:ShowDetail(function(page)
        page:SetEdgePadding(0, 0)

        local thread = page:Add("marauth.admin.tickets.thread")
        thread:Dock(TOP)
        thread:Setup(MARAUTH_TICKET_VIEW_MEMBER, ticketID, page)
        self.thread = thread
    end)
end

--- Clears the selection when the folded detail's back link returns to the list.
---@realm client
function PANEL:OnDetailClosed()
    self.selectedID = nil
    self:MarkSelection()
    tickets:CloseThread()
end

--- Opens the form for a new ticket beside the list.
---@realm client
function PANEL:OpenForm()
    self.selectedID = nil
    self:MarkSelection()
    tickets:CloseThread()

    self.split:ShowDetail(function(page)
        page:SetEdgePadding(ScreenScale(2), ScreenScale(10))
        self:BuildForm(page)
    end)
end

--- Builds the new-ticket form into the detail page. What is typed is kept as a draft, so closing the menu halfway through loses nothing.
---@realm client
---@param page Panel
function PANEL:BuildForm(page)
    local draft = tickets:GetDraft("new")
    draft.category = tickets:ResolveCategory(draft.category) or tickets.categories[1].id

    page:Section(marauth.language:Get("admin.panel.tickets.form.title"), { index = false })
    page:Body(marauth.language:Get("admin.panel.tickets.form.note"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local subject = kit.Field(page, marauth.language:Get("admin.panel.tickets.form.subject"), marauth.language:Get("admin.panel.tickets.form.subject.placeholder"), marauth.language:Get("admin.panel.tickets.form.subject.tip", MARAUTH_TICKET_SUBJECT_MAX))
    subject:SetValue(draft.subject or "")

    subject.OnChange = function(this)
        draft.subject = this:GetValue()
    end

    kit.Caption(page, marauth.language:Get("admin.panel.tickets.form.team"))

    local teamNote

    local categories = kit.ChoiceRow(page, marauth.admin:TranslateChoices(tickets.categories), {
        getSelected = function()
            return draft.category
        end,
        setSelected = function(id)
            draft.category = id
            teamNote:SetText(marauth.language:Translate(tickets.categoryDescriptions[id]))
        end,
    })

    categories:DockMargin(0, ScreenScale(1), 0, ScreenScale(1))

    teamNote = page:Body(marauth.language:Translate(tickets.categoryDescriptions[draft.category]), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
    teamNote:DockMargin(0, 0, 0, ScreenScale(5))

    local body = kit.TextArea(page, marauth.language:Get("admin.panel.tickets.form.body"), marauth.language:Get("admin.panel.tickets.form.body.placeholder"), marauth.language:Get("admin.panel.tickets.form.body.tip", MARAUTH_TICKET_BODY_MAX))
    body:SetLines(5, 12)
    body:SetValue(draft.text or "")

    body.OnChange = function(this)
        draft.text = this:GetValue()
    end

    local notice = page:Body("", MARAUTH_COLOR_ERROR, "marauth.kit.small")
    notice:SetVisible(false)

    local actions = page:Actions()
    local submit

    submit = kit.Action(actions, marauth.language:Get("admin.panel.tickets.form.submit"), function()
        self:SubmitForm(draft, subject, body, notice, submit)
    end, { bPrimary = true })

    kit.Action(actions, marauth.language:Get("admin.panel.tickets.form.cancel"), function()
        self.split:CloseDetail()
    end)

    if ( !tickets.bAvailable ) then
        submit:SetLocked(true)
        notice:SetTextColor(MARAUTH_COLOR_WARNING)
        notice:SetText(marauth.language:Get("admin.panel.tickets.form.unreachable"))
        notice:SetVisible(true)
    end

    subject:RequestFocus()
end

--- Sends the form, keeping everything typed until the platform has it, then opens the new ticket's conversation.
---@realm client
---@param draft table
---@param subject Panel
---@param body Panel
---@param notice Panel
---@param submit Panel
function PANEL:SubmitForm(draft, subject, body, notice, submit)
    if ( submit:GetLocked() ) then return end

    local subjectText = string.Trim(subject:GetValue() or "")
    local bodyText = string.Trim(body:GetValue() or "")

    local problem = tickets:DraftProblem(subjectText, draft.category, bodyText)
    if ( problem ) then
        notice:SetTextColor(MARAUTH_COLOR_ERROR)
        notice:SetText(marauth.language:Translate(problem))
        notice:SetVisible(true)
        return
    end

    submit:SetLocked(true)
    submit:SetAction(marauth.language:Get("admin.panel.tickets.form.sending"))
    notice:SetVisible(false)

    tickets:Create({
        subject = subjectText,
        category = draft.category,
        body = bodyText,
        clientRef = draft.clientRef,
    }, function(bOk, message, data)
        if ( !IsValid(self) ) then return end

        if ( !bOk ) then
            if ( IsValid(submit) ) then
                submit:SetLocked(false)
                submit:SetAction(marauth.language:Get("admin.panel.tickets.form.submit"))
            end

            if ( IsValid(notice) ) then
                notice:SetTextColor(MARAUTH_COLOR_ERROR)
                notice:SetText(message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.panel.tickets.form.failed"))
                notice:SetVisible(true)
            end

            return
        end

        tickets:ClearDraft("new")
        kit.PlaySound(MARAUTH_SOUNDS_PROGRESSION_LEVEL, 0.5)

        local created = istable(data.ticket) and data.ticket or nil
        if ( created and tickets.mine.byID[created.id] ) then
            self:Populate(true)
            self:SelectTicket(created.id)
        else
            self.split:ClearDetail()
            tickets:RequestMine()
        end
    end)
end

--- Pushes the unread count into the Help tab's strip beside this page's label.
---@realm client
function PANEL:UpdatePageCount()
    if ( !IsValid(self.shell) or !isstring(self.shellPageID) ) then return end

    local unread = tickets:GetUnreadCount()
    self.shell:SetPageCount(self.shellPageID, unread > 0 and unread or nil)
end

--- Called by the shell once the page is on screen; the strip count can only be set from here on.
---@realm client
---@param shell Panel
function PANEL:OnPageShown(shell)
    self.shell = shell
    self:UpdatePageCount()
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.help.tickets", PANEL, "EditablePanel")
