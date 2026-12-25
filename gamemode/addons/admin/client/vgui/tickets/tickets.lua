--- The Support section of the admin panel: the whole ticket queue, from the website and every server, beside the conversation of whichever ticket is picked, with everything a staff member needs to work it. The section is registered in `shared/sections/tickets.lua`, shared, because the server needs the definition to gate its handlers; this file only supplies the panel the registry names.
---@realm client

local tickets = marauth.admin.tickets
local kit = marauth.kit

--- Filter chips across the top of the queue. `id` doubles as the predicate key in `PASSES`.
local FILTERS = {
    { id = "active",    name = "@admin.panel.tickets.filter.active.name",          description = "@admin.panel.tickets.filter.active.description" },
    { id = "waiting",   name = "@admin.panel.tickets.filter.waiting.name",         description = "@admin.panel.tickets.filter.waiting.description" },
    { id = "pending",   name = "@admin.panel.tickets.filter.pending.name", description = "@admin.panel.tickets.filter.pending.description" },
    { id = "mine",      name = "@admin.panel.tickets.filter.mine.name",            description = "@admin.panel.tickets.filter.mine.description" },
    { id = "unclaimed", name = "@admin.panel.tickets.filter.unclaimed.name",       description = "@admin.panel.tickets.filter.unclaimed.description" },
    { id = "closed",    name = "@admin.panel.tickets.filter.closed.name",          description = "@admin.panel.tickets.filter.closed.description" },
}

local PASSES = {
    active = function(entry) return entry.status != MARAUTH_TICKET_STATUS_CLOSED end,
    waiting = function(entry) return entry.status == MARAUTH_TICKET_STATUS_OPEN end,
    pending = function(entry) return entry.status == MARAUTH_TICKET_STATUS_PENDING end,
    mine = function(entry, me) return entry.status != MARAUTH_TICKET_STATUS_CLOSED and entry.assignedToId == me end,
    unclaimed = function(entry) return entry.status != MARAUTH_TICKET_STATUS_CLOSED and entry.assignedToId == nil end,
    closed = function(entry) return entry.status == MARAUTH_TICKET_STATUS_CLOSED end,
}

--- What to show when a filter turns up nothing, so an empty queue always says why it is empty.
local EMPTIES = {
    active = "admin.panel.tickets.empty.active",
    waiting = "admin.panel.tickets.empty.waiting",
    pending = "admin.panel.tickets.empty.pending",
    mine = "admin.panel.tickets.empty.mine",
    unclaimed = "admin.panel.tickets.empty.unclaimed",
    closed = "admin.panel.tickets.empty.closed",
}

local ViewBase = baseclass.Get("marauth.admin.listview")

---@class marauth.admin.section.tickets : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.filter = "active"

    self.split:SetEmptyText(marauth.language:Get("admin.panel.tickets.split.empty.title"), marauth.language:Get("admin.panel.tickets.split.empty.body"))
    self.split:SetListWidth(0.46, 130, 200)

    self.websiteAction = self:AddAction(marauth.language:Get("admin.panel.tickets.action.website"), function()
        tickets:OpenOnWebsite()
    end, { tip = marauth.language:Get("admin.panel.tickets.action.website"), tipBody = marauth.language:Get("admin.panel.tickets.action.website.body") })

    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()
    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_TICKETS_BOARD) ) then
        self.boardAction = self:AddAction(marauth.language:Get("admin.panel.tickets.action.board.hide"), function()
            tickets:RequestBoardHidden(!tickets.bBoardHidden)
        end)
    end

    kit.Tip(self.status, marauth.language:Get("admin.panel.tickets.queue.title"), marauth.language:Get("admin.panel.tickets.queue.body"))

    self:SetupSearch(marauth.language:Get("admin.panel.tickets.search.placeholder"), marauth.language:Get("admin.panel.tickets.search.body"))
    self:SetupFilters(FILTERS)
    self:FinishHeader()
    self:ListenFor("OnTicketsChanged")
    self:ListenFor("OnTicketThreadChanged")
    self:ListenFor("OnTicketDeskStateChanged")
    self:ListenFor("OnTicketBoardStateChanged")

    if ( tickets.bAvailable ) then
        tickets:RequestDesk()
    end

    self:Populate(true)
end

function PANEL:GetEntries()
    if ( tickets.desk.denied ) then return {} end

    return tickets.desk.tickets or {}
end

function PANEL:GetEntryKey(entry)
    return entry.id
end

function PANEL:PassesFilter(entry)
    return ( PASSES[self.filter] or PASSES.active )(entry, tickets:GetLocalID())
end

function PANEL:MatchesSearch(entry)
    if ( self.search == "" ) then return true end

    local haystack = string.lower(table.concat({
        tostring(entry.subject),
        tostring(entry.openedByName),
        tostring(entry.assignedToName or ""),
        tickets:GetCategoryName(entry.category),
        tostring(entry.ref),
        tostring(entry.openedById),
    }, " "))

    return string.find(haystack, self.search, 1, true) != nil
end

--- The second line of a queue row: who opened it, where it stands, how long ago it moved and who holds it.
---@realm client
---@param entry table
---@return string line
local function describeRow(entry)
    local parts = {
        tostring(entry.openedByName),
        tickets:GetStatusLabel(entry.status, MARAUTH_TICKET_VIEW_STAFF),
        kit.RelativeTime(tickets:ToSeconds(entry.lastMessageAt)),
    }

    if ( isstring(entry.assignedToId) ) then
        parts[#parts + 1] = entry.assignedToId == tickets:GetLocalID() and marauth.language:Get("admin.panel.tickets.row.yours") or marauth.language:Get("admin.panel.tickets.row.heldby", tostring(entry.assignedToName))
    end

    return table.concat(parts, "  ·  ")
end

--- Docks one ticket's row: the requester's avatar, the subject, the state of play, and a tag for news or for a requester who is on this server right now.
---@realm client
---@param entry table
---@return Panel row
function PANEL:BuildRow(entry)
    local bUnread = tickets:IsUnreadHere(entry, MARAUTH_TICKET_VIEW_STAFF)
    local tag, tagAccent

    if ( bUnread ) then
        tag, tagAccent = marauth.language:Get("admin.panel.tickets.tag.new"), MARAUTH_COLOR_INFO
    elseif ( entry.status != MARAUTH_TICKET_STATUS_CLOSED and marauth.util:IsSteamID64(entry.openedById) and IsValid(player.GetBySteamID64(entry.openedById)) ) then
        tag, tagAccent = marauth.language:Get("admin.panel.tickets.tag.here"), MARAUTH_COLOR_WHITE_60
    end

    local row = self:AddRow(entry.subject, describeRow(entry), {
        steamID64 = entry.openedById,
        accent = entry.status == MARAUTH_TICKET_STATUS_CLOSED and MARAUTH_COLOR_WHITE_50 or MARAUTH_COLOR_WHITE,
        tag = tag,
        tagAccent = tagAccent,
        tip = entry.subject,
        tipBody = marauth.language:Get(entry.origin == "game" and "admin.panel.tickets.row.tip.game" or "admin.panel.tickets.row.tip.website", entry.ref, tickets:GetCategoryName(entry.category)),
    })

    row:SetTicker(function(this)
        this:SetSecondary(describeRow(entry))
    end)

    return row
end

function PANEL:BuildDetail(page, entry)
    page:SetEdgePadding(0, 0)

    local thread = page:Add("marauth.admin.tickets.thread")
    thread:Dock(TOP)
    thread:Setup(MARAUTH_TICKET_VIEW_STAFF, entry.id, page)
    self.thread = thread
end

--- Keeps the open conversation as it is when the queue refreshes, updating it in place, so a reply being written survives every change to the queue. Only a ticket that left the queue closes it.
---@realm client
function PANEL:RefreshSelection()
    if ( self.selectedKey == nil ) then return end

    if ( !self:FindEntry(self.selectedKey) ) then
        self.selectedKey = nil
        self.split:ClearDetail()
        tickets:CloseThread()
        return
    end

    if ( IsValid(self.thread) and self.thread.ticketID == self.selectedKey ) then
        self.thread:Sync()
        return
    end

    ViewBase.RefreshSelection(self)
end

--- Refreshes the queue when it changes, the open conversation when its copy arrives, and the state line when the link comes or goes, reading the queue again once it is back.
---@realm client
---@param event string
---@param subject? string The view for a queue change, the ticket id for a conversation change.
function PANEL:OnListenedEvent(event, subject)
    if ( event == "OnTicketsChanged" ) then
        if ( subject != MARAUTH_TICKET_VIEW_STAFF ) then return end

        self:Populate(false)
        return
    end

    if ( event == "OnTicketThreadChanged" ) then
        if ( IsValid(self.thread) and self.thread.ticketID == subject ) then
            self.thread:Sync()
        end

        return
    end

    if ( tickets.bAvailable and !tickets.desk.bLoaded and !tickets.desk.bLoading ) then
        tickets:RequestDesk()
    end

    self:RefreshStatus()

    if ( IsValid(self.thread) ) then
        self.thread:RefreshLock()
    end
end

function PANEL:OnDetailClosed()
    ViewBase.OnDetailClosed(self)
    tickets:CloseThread()
end

function PANEL:GetEmptyText()
    local desk = tickets.desk

    if ( desk.denied ) then
        return marauth.language:Get("admin.panel.tickets.noaccess.title"), desk.denied.message != "" and marauth.language:Translate(desk.denied.message) or marauth.language:Get("admin.panel.tickets.noaccess.body")
    end

    if ( !tickets.bAvailable and !desk.bLoaded ) then
        return marauth.language:Get("admin.panel.tickets.unavailable.title"), marauth.language:Get("admin.panel.tickets.unavailable.empty")
    end

    if ( !desk.bLoaded ) then
        return marauth.language:Get("admin.panel.tickets.loading.title"), marauth.language:Get("admin.panel.tickets.loading.body")
    end

    if ( self.search != "" ) then
        return marauth.language:Get("admin.panel.tickets.nomatch.title"), marauth.language:Get("admin.panel.tickets.nomatch.body")
    end

    return marauth.language:Get("admin.panel.empty.nothing"), marauth.language:Get(EMPTIES[self.filter] or EMPTIES.active)
end

--- Words the board action for what pressing it would do now.
---@realm client
function PANEL:RefreshBoardAction()
    if ( !IsValid(self.boardAction) ) then return end

    local key = tickets.bBoardHidden and "admin.panel.tickets.action.board.show" or "admin.panel.tickets.action.board.hide"
    local body = tickets.bBoardHidden and "admin.panel.tickets.action.board.show.body" or "admin.panel.tickets.action.board.hide.body"

    self.boardAction:SetAction(marauth.language:Get(key))
    kit.Tip(self.boardAction, marauth.language:Get(key), marauth.language:Get(body))
    self.actions:InvalidateLayout()
end

--- Rewrites the queue's state line and readout, and the actions beside it.
---@realm client
function PANEL:RefreshStatus()
    local desk = tickets.desk

    self:RefreshBoardAction()

    if ( IsValid(self.websiteAction) ) then
        local bWebsite = tickets:HasWebsite()
        self.websiteAction:SetVisible(bWebsite)
        self.actions:SetVisible(bWebsite or IsValid(self.boardAction))
    end

    if ( desk.denied ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.noaccess.title"), MARAUTH_COLOR_WARNING, desk.denied.message != "" and marauth.language:Translate(desk.denied.message) or marauth.language:Get("admin.panel.tickets.noaccess.status"))
        self.status:SetPulse(false)
        return
    end

    if ( !tickets.bAvailable and !desk.bLoaded ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.unavailable.title"), MARAUTH_COLOR_WARNING, marauth.language:Get("admin.panel.tickets.unavailable.status"))
        self.status:SetPulse(false)
        return
    end

    if ( !desk.bLoaded ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.loading.title"), MARAUTH_COLOR_WHITE, marauth.language:Translate(desk.problem) or marauth.language:Get("admin.panel.tickets.loading.body"))
        self.status:SetPulse(true)
        return
    end

    local waiting, pending, unclaimed, mine = 0, 0, 0, 0
    local me = tickets:GetLocalID()

    for _, entry in ipairs(desk.tickets) do
        if ( entry.status == MARAUTH_TICKET_STATUS_OPEN ) then waiting = waiting + 1 end
        if ( entry.status == MARAUTH_TICKET_STATUS_PENDING ) then pending = pending + 1 end

        if ( entry.status != MARAUTH_TICKET_STATUS_CLOSED ) then
            if ( entry.assignedToId == nil ) then unclaimed = unclaimed + 1 end
            if ( entry.assignedToId == me ) then mine = mine + 1 end
        end
    end

    local meta = marauth.language:Get("admin.panel.tickets.status.counts", waiting, pending, unclaimed, mine)

    if ( !tickets.bAvailable ) then
        self.status:SetInfo(marauth.language:Get("admin.panel.tickets.reconnecting.title"), MARAUTH_COLOR_WARNING, marauth.language:Get("admin.panel.tickets.reconnecting.body"), meta)
        self.status:SetPulse(true)
        return
    end

    local body = marauth.language:Get(desk.access == "view" and "admin.panel.tickets.access.view" or "admin.panel.tickets.access.edit")
    self.status:SetInfo(marauth.language:Get("admin.panel.tickets.queue.status"), waiting > 0 and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_WHITE, body, meta)
    self.status:SetPulse(false)
end

function PANEL:GetCount()
    if ( !tickets.desk.bLoaded or tickets.desk.denied ) then return nil end

    local count = tickets:GetAttentionCount()

    return count > 0 and count or nil
end

vgui.Register("marauth.admin.section.tickets", PANEL, "marauth.admin.listview")
