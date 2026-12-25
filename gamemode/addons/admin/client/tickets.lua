--- Client half of the ticket desk: the local copy of the player's own tickets, the staff queue and the conversation on screen, the requests that change them, and the alerts that tell the player something happened.
---
--- The server pushes every change as it happens, so the copies here are kept current rather than polled. Panels listen for `OnTicketsChanged(view, ticketID, event)`, `OnTicketThreadChanged(ticketID)`, `OnTicketDeskStateChanged(bAvailable)` and `OnTicketBoardStateChanged(bHidden)` and redraw from these tables.
---@realm client

local tickets = marauth.admin.tickets
local kit = marauth.kit

tickets.bAvailable = tickets.bAvailable == true
tickets.bBoardHidden = tickets.bBoardHidden == true
tickets.mine = tickets.mine or { tickets = {}, byID = {}, bLoaded = false }
tickets.desk = tickets.desk or { tickets = {}, byID = {}, bLoaded = false, handlers = {} }
tickets.desk.moveTargets = tickets.desk.moveTargets or {}
tickets.reads = tickets.reads or {}
tickets.callbacks = tickets.callbacks or {}
tickets.drafts = tickets.drafts or {}
tickets.webUrl = tickets.webUrl or ""

--- Seconds before an action that never got an answer gives up on its own.
local ACTION_TIMEOUT = 20

--- Seconds an alert stays on screen.
local ALERT_TIME = 9

--- The cue for news on the player's own tickets, and the quieter one for queue activity.
local SOUND_REPLY = "marauth/ui/pano_appear_01.ogg"
local SOUND_QUEUE = "marauth/ui/pano_sub_menu_01.ogg"

marauth.option:Add("tickets.sound", "boolean", true, {
    networked = false,
    category = "@admin.client.tickets.category",
    name = "@admin.client.tickets.option.sound",
})

marauth.option:Add("tickets.alerts.queue", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_TICKETS_DESK,
    category = "@admin.client.tickets.category",
    name = "@admin.client.tickets.option.alerts.queue",
})

marauth.option:Add("tickets.alerts.held", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_TICKETS_DESK,
    category = "@admin.client.tickets.category",
    name = "@admin.client.tickets.option.alerts.held",
})

--- The local player's SteamID64.
---@realm client
---@return string steamID64
function tickets:GetLocalID()
    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    return IsValid(client) and client:SteamID64() or ""
end

--- Keeps the newest read time known for a ticket, so a pushed copy, which never knows when this player read it, cannot make an old reply look new again.
---@realm client
---@param ticketID string
---@param readAt number Unix milliseconds.
function tickets:NoteRead(ticketID, readAt)
    readAt = tonumber(readAt) or 0
    if ( readAt <= ( self.reads[ticketID] or 0 ) ) then return end

    self.reads[ticketID] = readAt
end

--- When the local player last read a ticket, in unix milliseconds.
---@realm client
---@param summary table
---@return number readAt
function tickets:GetReadAt(summary)
    return math.max(tonumber(summary.readAt) or 0, self.reads[summary.id] or 0)
end

--- Whether a ticket in one of the local stores has something the local player has not seen.
---@realm client
---@param summary table
---@param view string
---@return boolean bUnread
function tickets:IsUnreadHere(summary, view)
    return self:IsUnread(summary, view, self:GetLocalID(), self:GetReadAt(summary))
end

--- Orders a member's tickets: everything still in play first, newest activity at the top, then the closed ones by when they closed.
---@realm client
---@param a table
---@param b table
---@return boolean bBefore
local function sortMine(a, b)
    local aClosed = a.status == MARAUTH_TICKET_STATUS_CLOSED
    local bClosed = b.status == MARAUTH_TICKET_STATUS_CLOSED
    if ( aClosed != bClosed ) then return bClosed end

    local aTime = aClosed and ( a.closedAt or a.updatedAt or 0 ) or ( a.lastMessageAt or 0 )
    local bTime = bClosed and ( b.closedAt or b.updatedAt or 0 ) or ( b.lastMessageAt or 0 )
    if ( aTime != bTime ) then return aTime > bTime end

    return a.id > b.id
end

local STATUS_ORDER = {
    [MARAUTH_TICKET_STATUS_OPEN] = 1,
    [MARAUTH_TICKET_STATUS_PENDING] = 2,
    [MARAUTH_TICKET_STATUS_CLOSED] = 3,
}

--- Orders the staff queue the way it is worked: tickets waiting on staff first, longest waiting at the top, then those waiting on members, then the recently closed, newest first.
---@realm client
---@param a table
---@param b table
---@return boolean bBefore
local function sortDesk(a, b)
    local aOrder = STATUS_ORDER[a.status] or 4
    local bOrder = STATUS_ORDER[b.status] or 4
    if ( aOrder != bOrder ) then return aOrder < bOrder end

    if ( a.status == MARAUTH_TICKET_STATUS_CLOSED ) then
        local aClosed = a.closedAt or a.updatedAt or 0
        local bClosed = b.closedAt or b.updatedAt or 0
        if ( aClosed != bClosed ) then return aClosed > bClosed end
    elseif ( ( a.lastMessageAt or 0 ) != ( b.lastMessageAt or 0 ) ) then
        return ( a.lastMessageAt or 0 ) < ( b.lastMessageAt or 0 )
    end

    return a.id < b.id
end

--- The store a view keeps its tickets in.
---@realm client
---@param view string
---@return table store
function tickets:GetStore(view)
    return view == MARAUTH_TICKET_VIEW_STAFF and self.desk or self.mine
end

--- Rebuilds a store's ordered list from its id map.
---@realm client
---@param view string
function tickets:Resort(view)
    local store = self:GetStore(view)
    local list = {}

    for _, summary in pairs(store.byID) do
        list[#list + 1] = summary
    end

    table.sort(list, view == MARAUTH_TICKET_VIEW_STAFF and sortDesk or sortMine)
    store.tickets = list
end

--- Replaces a store's tickets with a fresh list from the platform.
---@realm client
---@param view string
---@param list table
function tickets:Replace(view, list)
    local store = self:GetStore(view)
    store.byID = {}

    for i = 1, #list do
        local summary = list[i]
        if ( istable(summary) and self:IsTicketID(summary.id) ) then
            self:NoteRead(summary.id, summary.readAt)
            store.byID[summary.id] = summary
        end
    end

    store.bLoaded = true
    store.problem = nil
    self:Resort(view)
end

--- Folds one ticket into a store, keeping the newest read time the client knows of.
---@realm client
---@param view string
---@param summary table
---@return table|nil previous The copy it replaced.
function tickets:Merge(view, summary)
    if ( !istable(summary) or !self:IsTicketID(summary.id) ) then return nil end

    local store = self:GetStore(view)
    local previous = store.byID[summary.id]

    self:NoteRead(summary.id, summary.readAt)
    summary.readAt = self:GetReadAt(summary)
    store.byID[summary.id] = summary
    self:Resort(view)

    return previous
end

--- How many of the local player's tickets have something new from staff.
---@realm client
---@return number count
function tickets:GetUnreadCount()
    local count = 0

    for _, summary in ipairs(self.mine.tickets) do
        if ( self:IsUnreadHere(summary, MARAUTH_TICKET_VIEW_MEMBER) ) then
            count = count + 1
        end
    end

    return count
end

--- How many tickets need this staff member: waiting on staff and either unclaimed or held by them.
---@realm client
---@return number count
function tickets:GetAttentionCount()
    local me = self:GetLocalID()
    local count = 0

    for _, summary in ipairs(self.desk.tickets) do
        if ( summary.status != MARAUTH_TICKET_STATUS_OPEN ) then continue end
        if ( summary.assignedToId != nil and summary.assignedToId != me ) then continue end

        count = count + 1
    end

    return count
end

--- What the F1 menu shows on a tab's button: unread news on the Help tab, tickets needing attention on the Admin tab.
---@realm client
---@param panel string The tab's panel class.
---@return number|nil count
function tickets:GetTabBadge(panel)
    if ( panel == "marauth.tab.help" ) then
        local unread = self:GetUnreadCount()
        return unread > 0 and unread or nil
    end

    if ( panel == "marauth.tab.admin" and self.desk.bLoaded and !self.desk.denied ) then
        local attention = self:GetAttentionCount()
        return attention > 0 and attention or nil
    end
end

--- Whether a ticket's conversation is open in a panel the player can see, so an alert about it would only repeat what is already in front of them.
---@realm client
---@param ticketID string
---@return boolean bWatching
function tickets:IsWatching(ticketID)
    local thread = self.thread
    if ( !thread or thread.ticketID != ticketID ) then return false end

    return IsValid(thread.panel) and thread.panel:IsVisible()
end

--- Shows one alert, with its cue unless the player turned ticket sounds off.
---@realm client
---@param text string
---@param sound? string
function tickets:Notify(text, sound)
    if ( !istable(marauth.notifications) or !isfunction(marauth.notifications.Add) ) then return end

    marauth.notifications:Add(text, ALERT_TIME, MARAUTH_TYPE_INFO)

    if ( isstring(sound) and marauth.option:Get("tickets.sound", true) != false ) then
        kit.PlaySound(sound, 0.6)
    end
end

--- Quotes a subject for an alert, cut short when it is long.
---@realm client
---@param subject string
---@return string quoted
local function quote(subject)
    subject = tostring(subject or "")
    if ( utf8.len(subject) and utf8.len(subject) > 48 ) then
        subject = kit.Substring(subject, 46) .. "..."
    end

    return "\"" .. subject .. "\""
end

--- The name of whoever made a pushed change, or the stand-in word when the event does not carry one.
---@realm client
---@param event table
---@return string name
function tickets:GetActorName(event)
    if ( isstring(event.actorName) and event.actorName != "" ) then return event.actorName end

    return marauth.language:Get("admin.client.tickets.someone")
end

--- Decides whether a pushed change deserves an alert, and words it. Never alerts about something the player did themselves or is already reading.
---@realm client
---@param view string
---@param summary table
---@param event table
function tickets:AlertChange(view, summary, event)
    local me = self:GetLocalID()
    if ( event.actorId == me or self:IsWatching(summary.id) ) then return end

    if ( view == MARAUTH_TICKET_VIEW_MEMBER ) then
        if ( event.event == "message" ) then
            return self:Notify(marauth.language:Get("admin.client.tickets.alert.member.reply", quote(summary.subject)), SOUND_REPLY)
        end

        if ( event.event == "status" and summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then
            return self:Notify(marauth.language:Get("admin.client.tickets.alert.member.closed", quote(summary.subject)), SOUND_REPLY)
        end

        if ( event.event == "assign" and isstring(summary.assignedToName) ) then
            return self:Notify(marauth.language:Get("admin.client.tickets.alert.member.assigned", summary.assignedToName, quote(summary.subject)), SOUND_REPLY)
        end

        return
    end

    if ( self.desk.denied ) then return end

    local bQueue = marauth.option:Get("tickets.alerts.queue", true) != false
    local bHeld = marauth.option:Get("tickets.alerts.held", true) != false

    if ( event.event == "created" and bQueue ) then
        return self:Notify(marauth.language:Get("admin.client.tickets.alert.desk.created", tostring(summary.openedByName), quote(summary.subject)), SOUND_QUEUE)
    end

    if ( event.event == "team" and bQueue ) then
        return self:Notify(marauth.language:Get("admin.client.tickets.alert.desk.team", self:GetActorName(event)), SOUND_QUEUE)
    end

    if ( event.event == "message" and !summary.lastFromStaff ) then
        if ( summary.assignedToId == me and bHeld ) then
            return self:Notify(marauth.language:Get("admin.client.tickets.alert.desk.reply", tostring(summary.openedByName), quote(summary.subject)), SOUND_REPLY)
        end

        if ( summary.assignedToId == nil and bQueue ) then
            return self:Notify(marauth.language:Get("admin.client.tickets.alert.desk.unclaimed", tostring(summary.openedByName), quote(summary.subject)), SOUND_QUEUE)
        end

        return
    end

    if ( event.event == "assign" and summary.assignedToId == me and bHeld ) then
        return self:Notify(marauth.language:Get("admin.client.tickets.alert.desk.handed", self:GetActorName(event), quote(summary.subject)), SOUND_REPLY)
    end
end

--- Tells a player who just joined what changed on their own tickets while they were away.
---@realm client
function tickets:AnnounceMine()
    local unread = self:GetUnreadCount()
    if ( unread == 0 ) then return end

    self:Notify(marauth.language:GetPlural("admin.client.tickets.announce.mine", unread), SOUND_REPLY)
end

--- Tells a staff member who just joined what the queue needs.
---@realm client
function tickets:AnnounceDesk()
    if ( marauth.option:Get("tickets.alerts.queue", true) == false ) then return end

    local waiting = 0
    for _, summary in ipairs(self.desk.tickets) do
        if ( summary.status == MARAUTH_TICKET_STATUS_OPEN ) then
            waiting = waiting + 1
        end
    end

    if ( waiting == 0 ) then return end

    self:Notify(marauth.language:GetPlural("admin.client.tickets.announce.desk", waiting), SOUND_QUEUE)
end

--- Asks for the local player's own tickets.
---@realm client
function tickets:RequestMine()
    self.mine.bLoading = true

    net.Start("marauth.tickets.mine")
    net.SendToServer()
end

--- Asks for the staff queue.
---@realm client
function tickets:RequestDesk()
    self.desk.bLoading = true

    net.Start("marauth.tickets.desk")
    net.SendToServer()
end

--- Asks the server to hide the ticket board from the rest of staff, or to show it to them again.
---@realm client
---@param bHidden boolean
function tickets:RequestBoardHidden(bHidden)
    net.Start("marauth.tickets.board")
        net.WriteBool(bHidden == true)
    net.SendToServer()
end

--- Opens one conversation and keeps it current while it stays open. `panel` is what shows it, so alerts about it are held back while it is visible.
---@realm client
---@param ticketID string
---@param view string
---@param panel? Panel
function tickets:OpenThread(ticketID, view, panel)
    local thread = self.thread
    if ( thread and thread.ticketID == ticketID and thread.view == view ) then
        thread.panel = panel or thread.panel
        return
    end

    self.thread = {
        ticketID = ticketID,
        view = view,
        panel = panel,
        bLoading = true,
    }

    net.Start("marauth.tickets.open")
        net.WriteString(ticketID)
        net.WriteString(view)
    net.SendToServer()
end

--- Closes the conversation on screen, if it is the one given and, when a panel is given, if that panel still owns it.
---@realm client
---@param ticketID? string Closes whatever is open when omitted.
---@param panel? Panel The view letting go; ignored when another view has taken the conversation over.
function tickets:CloseThread(ticketID, panel)
    local thread = self.thread
    if ( !thread or ( ticketID != nil and thread.ticketID != ticketID ) ) then return end
    if ( panel != nil and IsValid(thread.panel) and thread.panel != panel ) then return end

    self.thread = nil

    net.Start("marauth.tickets.close")
    net.SendToServer()
end

--- Re-reads whatever the player had loaded, after the link to the platform comes back.
---@realm client
function tickets:Resync()
    if ( self.mine.bLoaded or self.mine.problem ) then
        self:RequestMine()
    end

    if ( self.desk.bLoaded or self.desk.problem ) then
        self:RequestDesk()
    end

    local thread = self.thread
    if ( thread ) then
        net.Start("marauth.tickets.open")
            net.WriteString(thread.ticketID)
            net.WriteString(thread.view)
        net.SendToServer()
    end
end

--- A fresh token to route one action's answer back to its callback.
---@realm client
---@return string token
function tickets:NewToken()
    self.tokenCounter = ( self.tokenCounter or 0 ) + 1

    return tostring(self.tokenCounter) .. "-" .. tostring(math.random(100000, 999999))
end

--- A fresh reference for a draft. It stays with the draft until it is sent, so retrying after a lost answer is recognised on the platform instead of opening the ticket twice.
---@realm client
---@return string clientRef
function tickets:NewClientRef()
    return string.format("%x-%x-%x", os.time(), math.random(0, 0x7fffffff), math.floor(SysTime() * 1000) % 0x7fffffff)
end

--- The draft kept for a conversation, or for a new ticket under `new`, so text survives the menu closing, a refresh, and a failed send.
---@realm client
---@param key string
---@return table draft `{ text, bNote, clientRef, subject?, category? }`.
function tickets:GetDraft(key)
    local draft = self.drafts[key]
    if ( !draft ) then
        draft = { text = "", bNote = false, clientRef = self:NewClientRef() }
        self.drafts[key] = draft
    end

    return draft
end

--- Forgets a draft once it has been sent.
---@realm client
---@param key string
function tickets:ClearDraft(key)
    self.drafts[key] = nil
end

--- Registers a callback for the answer to one action and returns the token that action must carry. The callback runs as `callback(bOk, message, data)`, or with a timeout when no answer comes.
---@realm client
---@param callback? fun(bOk: boolean, message: string, data: table)
---@return number token
function tickets:Expect(callback)
    local token = self:NewToken()
    local entry = { callback = callback }
    self.callbacks[token] = entry

    timer.Simple(ACTION_TIMEOUT, function()
        if ( tickets.callbacks[token] != entry ) then return end

        tickets.callbacks[token] = nil

        if ( isfunction(callback) ) then
            callback(false, marauth.language:Get("admin.client.tickets.noanswer"), {})
        end
    end)

    return token
end

--- Opens a ticket.
---@realm client
---@param draft table `{ subject, category, body, clientRef }`.
---@param callback? fun(bOk: boolean, message: string, data: table)
function tickets:Create(draft, callback)
    local token = self:Expect(callback)

    net.Start("marauth.tickets.create")
        net.WriteString(token)
        net.WriteTable(draft)
    net.SendToServer()
end

--- Posts a reply, or an internal note from staff.
---@realm client
---@param ticketID string
---@param body string
---@param bNote boolean
---@param view string
---@param clientRef string
---@param callback? fun(bOk: boolean, message: string, data: table)
function tickets:Reply(ticketID, body, bNote, view, clientRef, callback)
    local token = self:Expect(callback)

    net.Start("marauth.tickets.reply")
        net.WriteString(token)
        net.WriteString(ticketID)
        net.WriteString(body)
        net.WriteBool(bNote == true)
        net.WriteString(view)
        net.WriteString(clientRef)
    net.SendToServer()
end

--- Moves a ticket to another status.
---@realm client
---@param ticketID string
---@param status string
---@param callback? fun(bOk: boolean, message: string, data: table)
function tickets:SetStatus(ticketID, status, callback)
    local token = self:Expect(callback)

    net.Start("marauth.tickets.status")
        net.WriteString(token)
        net.WriteString(ticketID)
        net.WriteString(status)
    net.SendToServer()
end

--- Gives a ticket to someone, or releases it with an empty `target`.
---@realm client
---@param ticketID string
---@param target string SteamID64, or "" to release.
---@param callback? fun(bOk: boolean, message: string, data: table)
function tickets:Assign(ticketID, target, callback)
    local token = self:Expect(callback)

    net.Start("marauth.tickets.assign")
        net.WriteString(token)
        net.WriteString(ticketID)
        net.WriteString(target or "")
    net.SendToServer()
end

--- Moves a ticket to another team.
---@realm client
---@param ticketID string
---@param category string One of the team ids in `tickets.categories`.
---@param callback? fun(bOk: boolean, message: string, data: table)
function tickets:Move(ticketID, category, callback)
    local token = self:Expect(callback)

    net.Start("marauth.tickets.move")
        net.WriteString(token)
        net.WriteString(ticketID)
        net.WriteString(category)
    net.SendToServer()
end

--- Opens a page of the website in the Steam overlay: a ticket's thread, or the support pages when no ticket is given.
---@realm client
---@param ticketID? string
function tickets:OpenOnWebsite(ticketID)
    local base = self.webUrl != "" and self.webUrl or tostring(MARAUTH_CONFIG_TICKETS_WEBSITE or "")
    if ( base == "" ) then return end

    gui.OpenURL(string.TrimRight(base, "/") .. "/tickets" .. ( isstring(ticketID) and ( "/" .. ticketID ) or "" ))
end

--- Whether there is a website to send players to.
---@realm client
---@return boolean bKnown
function tickets:HasWebsite()
    return self.webUrl != "" or ( isstring(MARAUTH_CONFIG_TICKETS_WEBSITE) and MARAUTH_CONFIG_TICKETS_WEBSITE != "" )
end

--- Folds the answer to an action into the stores at once, so the player sees their own change before the live update for it arrives.
---@realm client
---@param data table
function tickets:ApplyResult(data)
    local ticket = data.ticket
    local view = data.view
    if ( !istable(ticket) or !self:IsView(view) ) then return end
    if ( view == MARAUTH_TICKET_VIEW_STAFF and !self.desk.bLoaded ) then return end

    self:Merge(view, ticket)

    local thread = self.thread
    if ( thread and thread.ticketID == ticket.id and thread.view == view and istable(thread.messages) and istable(data.message) ) then
        local bKnown = false
        for i = 1, #thread.messages do
            if ( thread.messages[i].id == data.message.id ) then
                bKnown = true
                break
            end
        end

        if ( !bKnown ) then
            thread.messages[#thread.messages + 1] = data.message
        end

        thread.ticket = ticket
        hook.Run("OnTicketThreadChanged", ticket.id)
    end

    hook.Run("OnTicketsChanged", view, ticket.id)
end

net.Receive("marauth.tickets.state", function()
    local bAvailable = net.ReadBool()

    local bWas = tickets.bAvailable
    tickets.bAvailable = bAvailable == true

    hook.Run("OnTicketDeskStateChanged", tickets.bAvailable)

    if ( tickets.bAvailable and !bWas ) then
        tickets:Resync()
    end
end)

net.Receive("marauth.tickets.board", function()
    tickets.bBoardHidden = net.ReadBool()

    hook.Run("OnTicketBoardStateChanged", tickets.bBoardHidden)
end)

net.Receive("marauth.tickets.mine", function()
    local packed = net.ReadData(net.ReadUInt(16))
    local webUrl = net.ReadString()
    local bAnnounce = net.ReadBool()

    local list = tickets:Unpack(packed) or {}

    if ( isstring(webUrl) and webUrl != "" ) then
        tickets.webUrl = webUrl
    end

    tickets.mine.bLoading = false
    tickets:Replace(MARAUTH_TICKET_VIEW_MEMBER, list)
    hook.Run("OnTicketsChanged", MARAUTH_TICKET_VIEW_MEMBER)

    if ( bAnnounce ) then
        tickets:AnnounceMine()
    end
end)

net.Receive("marauth.tickets.desk", function()
    local packed = net.ReadData(net.ReadUInt(16))
    local info = net.ReadTable()
    local bAnnounce = net.ReadBool()

    local list = tickets:Unpack(packed) or {}
    info = istable(info) and info or {}

    local desk = tickets.desk
    desk.bLoading = false
    desk.denied = nil
    desk.access = isstring(info.access) and info.access or "view"
    desk.canAssignOthers = info.canAssignOthers == true
    desk.handlers = istable(info.handlers) and info.handlers or {}
    desk.moveTargets = istable(info.moveTargets) and info.moveTargets or {}

    if ( isstring(info.webUrl) and info.webUrl != "" ) then
        tickets.webUrl = info.webUrl
    end

    tickets:Replace(MARAUTH_TICKET_VIEW_STAFF, list)
    hook.Run("OnTicketsChanged", MARAUTH_TICKET_VIEW_STAFF)

    if ( bAnnounce ) then
        tickets:AnnounceDesk()
    end
end)

net.Receive("marauth.tickets.desk.denied", function()
    local code = net.ReadString()
    local message = net.ReadString()

    local desk = tickets.desk
    desk.bLoading = false
    desk.bLoaded = true
    desk.byID = {}
    desk.tickets = {}
    desk.denied = {
        code = isstring(code) and code or "no_access",
        message = marauth.language:Translate(isstring(message) and message or ""),
    }

    hook.Run("OnTicketsChanged", MARAUTH_TICKET_VIEW_STAFF)
end)

net.Receive("marauth.tickets.failed", function()
    local scope = net.ReadString()
    local message = net.ReadString()

    message = marauth.language:Translate(isstring(message) and message or "")

    if ( scope == MARAUTH_TICKET_VIEW_MEMBER or scope == MARAUTH_TICKET_VIEW_STAFF ) then
        local store = tickets:GetStore(scope)
        store.bLoading = false
        store.problem = message
        hook.Run("OnTicketsChanged", scope)
        return
    end

    local thread = tickets.thread
    if ( scope == "thread" and thread ) then
        thread.bLoading = false
        thread.problem = message
        hook.Run("OnTicketThreadChanged", thread.ticketID)
    end
end)

net.Receive("marauth.tickets.thread", function()
    local packed = net.ReadData(net.ReadUInt(16))

    local data = tickets:Unpack(packed)
    if ( !data or !tickets:IsTicketID(data.ticketID) ) then return end

    local thread = tickets.thread
    if ( !thread or thread.ticketID != data.ticketID or thread.view != data.view ) then return end

    thread.bLoading = false
    thread.problem = nil
    thread.ticket = data.ticket
    thread.messages = istable(data.messages) and data.messages or {}
    thread.omitted = tonumber(data.omitted) or 0

    if ( isstring(data.webUrl) and data.webUrl != "" ) then
        tickets.webUrl = data.webUrl
    end

    if ( istable(data.ticket) ) then
        tickets:NoteRead(data.ticketID, data.ticket.readAt)

        if ( data.view == MARAUTH_TICKET_VIEW_MEMBER or tickets.desk.bLoaded ) then
            tickets:Merge(data.view, data.ticket)
            hook.Run("OnTicketsChanged", data.view, data.ticketID)
        end
    end

    hook.Run("OnTicketThreadChanged", data.ticketID)
end)

net.Receive("marauth.tickets.thread.gone", function()
    local ticketID = net.ReadString()
    local message = net.ReadString()

    local thread = tickets.thread
    if ( !thread or thread.ticketID != ticketID ) then return end

    thread.bLoading = false
    thread.bGone = true
    thread.problem = isstring(message) and message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.client.tickets.gone")

    hook.Run("OnTicketThreadChanged", ticketID)
end)

net.Receive("marauth.tickets.update", function()
    local view = net.ReadString()
    local summary = net.ReadTable()
    local event = net.ReadTable()

    if ( !tickets:IsView(view) or !istable(summary) ) then return end
    if ( view == MARAUTH_TICKET_VIEW_STAFF and !tickets.desk.bLoaded ) then return end

    event = istable(event) and event or {}

    tickets:Merge(view, summary)
    hook.Run("OnTicketsChanged", view, summary.id, event)

    tickets:AlertChange(view, summary, event)
end)

net.Receive("marauth.tickets.result", function()
    local token = net.ReadString()
    local bOk = net.ReadBool()
    local message = net.ReadString()
    local packed = net.ReadData(net.ReadUInt(16))

    local count
    if ( net.ReadBool() ) then
        count = net.ReadDouble()
    end

    local entry = tickets.callbacks[token]
    if ( !entry ) then return end

    tickets.callbacks[token] = nil

    local data = tickets:Unpack(packed) or {}
    if ( bOk ) then
        tickets:ApplyResult(data)
    end

    if ( isfunction(entry.callback) ) then
        entry.callback(bOk == true, isnumber(count) and marauth.language:GetPlural(message, count) or marauth.language:Translate(isstring(message) and message or ""), data)
    end
end)

hook.Add("GetTabButtonBadge", "marauth.admin.tickets.badge", function(panel)
    return tickets:GetTabBadge(panel)
end)
