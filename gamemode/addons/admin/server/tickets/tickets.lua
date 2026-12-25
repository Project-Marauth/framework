--- Server half of the ticket desk: the link to the platform, the request pipeline every player action goes through, the live updates that keep open conversations moving, and the alerts players get when they join.
---
--- Nothing about a ticket is stored here. The platform is the only record, so this file holds what is in flight (requests waiting on an answer) and who is looking at what (open conversations, staff whose website role was checked), never the tickets themselves.
---@realm server

local tickets = marauth.admin.tickets

tickets.pending = tickets.pending or {}
tickets.watchers = tickets.watchers or {}
tickets.desks = tickets.desks or {}
tickets.cooldowns = tickets.cooldowns or {}
tickets.greeted = tickets.greeted or {}
tickets.welcomed = tickets.welcomed or {}
tickets.bAvailable = tickets.bAvailable == true

--- Seconds a request may wait on the platform before the player is told it went unanswered.
local REQUEST_TIMEOUT = 12

--- Requests one player may have waiting at once.
local MAX_IN_FLIGHT = 6

--- Seconds after joining before a player is told what changed while they were away, so the alert lands once they can see it rather than under the loading screen.
local JOIN_DELAY = 8

--- Seconds between two openings from one player, counted from the last one that went through.
local CREATE_INTERVAL = 20

--- Shortest gap, in seconds, between two of the same request from one player.
local COOLDOWNS = {
    create = 1,
    reply = 1.5,
    status = 0.4,
    assign = 0.4,
    move = 0.4,
    list = 1,
    queue = 1,
    get = 0.2,
}

local MESSAGE_OFFLINE = "@admin.server.tickets.offline"
local MESSAGE_TIMEOUT = "@admin.server.tickets.timeout"
local MESSAGE_BUSY = "@admin.server.tickets.busy"
local MESSAGE_ACCOUNT = "@admin.server.tickets.account"
local MESSAGE_UNAVAILABLE = "@admin.server.tickets.unavailable"

--- Sets the link to the platform. A backend is `{ name, IsAvailable(), Send(request) }`, where `Send` returns whether the request left; answers come back through `ReceiveResult` and changes through `ReceiveUpdate`. Passing nil removes it.
---@realm server
---@param backend table|nil
---@return boolean bSet
function tickets:SetBackend(backend)
    if ( backend != nil and ( !istable(backend) or !isfunction(backend.IsAvailable) or !isfunction(backend.Send) ) ) then
        marauth.util:PrintError("marauth.admin.tickets:SetBackend - a backend needs IsAvailable and Send")
        return false
    end

    self.backend = backend
    self:CheckAvailability()

    return true
end

--- Whether the desk can reach the platform right now.
---@realm server
---@return boolean bAvailable
function tickets:IsAvailable()
    local backend = self.backend
    if ( !istable(backend) ) then return false end

    local bCalled, bAvailable = pcall(backend.IsAvailable)

    return bCalled and bAvailable == true
end

--- Tells every player when the link to the platform comes or goes. Clients re-read whatever they had open when it comes back, so nothing stays stale after an outage.
---@realm server
function tickets:CheckAvailability()
    local bAvailable = self:IsAvailable()
    if ( bAvailable == self.bAvailable ) then return end

    self.bAvailable = bAvailable

    net.Start("marauth.tickets.state")
        net.WriteBool(bAvailable)
    net.Broadcast()

    marauth.util:Print("[Tickets] Support desk " .. ( bAvailable and "connected to" or "lost" ) .. " the platform.")

    hook.Run("OnTicketDeskAvailabilityChanged", bAvailable)
end

local STATE_PATH = marauth.util:BuildDataPath("admin_tickets", { scope = "project" })

--- Reads whether the ticket board is hidden from staff, shown until a superadmin has hidden it.
---@realm server
function tickets:LoadBoardState()
    local state = marauth.util:ReadJSON(STATE_PATH)

    self.bBoardHidden = istable(state) and state.bBoardHidden == true
end

--- Tells one player, or everyone, whether the ticket board is hidden from staff.
---@realm server
---@param client? Player Everyone when omitted.
function tickets:SendBoardState(client)
    net.Start("marauth.tickets.board")
        net.WriteBool(self.bBoardHidden == true)

    if ( client != nil ) then
        net.Send(client)
        return
    end

    net.Broadcast()
end

--- Hides the ticket board from every member of staff without `MARAUTH_PRIV_TICKETS_BOARD`, or shows it again. The choice survives a restart, and `OnServerSettingChanged("tickets.board.hidden", value, previous, staff)` fires when it moved. Only the board on the HUD is affected; the queue under F1 stays open to staff.
---@realm server
---@param bHidden boolean
---@param staff? Player Staff member responsible, or nil for the console.
function tickets:SetBoardHidden(bHidden, staff)
    local bPrevious = self.bBoardHidden == true

    bHidden = bHidden == true
    if ( bHidden == bPrevious ) then return end

    self.bBoardHidden = bHidden
    marauth.util:WriteJSON(STATE_PATH, { bBoardHidden = bHidden })
    self:SendBoardState()

    hook.Run("OnServerSettingChanged", "tickets.board.hidden", bHidden, bPrevious, staff)
end

--- Whether a player may work the queue in game. The website role behind their account still decides what they may change, which `GetDeskAccess` answers once the platform has said.
---@realm server
---@param client Player
---@return boolean bAllowed
function tickets:CanWorkDesk(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    if ( istable(marauth.admin) and isfunction(marauth.admin.CanAccessSection) and marauth.admin:GetSection("tickets") ) then
        return marauth.admin:CanAccessSection(client, "tickets")
    end

    return isfunction(client.HasPrivilege) and client:HasPrivilege(MARAUTH_PRIV_TICKETS_DESK) or false
end

--- Whether a player may open tickets and reply to their own.
---@realm server
---@param client Player
---@return boolean bAllowed
function tickets:CanOpenTickets(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end
    if ( !isfunction(client.HasPrivilege) ) then return true end

    return client:HasPrivilege(MARAUTH_PRIV_TICKETS_OPEN)
end

--- What a staff member's website role lets them do with Support, as the platform last answered: `view`, `manage`, `none`, or nil when it has not been asked yet.
---@realm server
---@param client Player
---@return string|nil access
function tickets:GetDeskAccess(client)
    if ( !IsValid(client) ) then return nil end

    local desk = self.desks[client:SteamID64()]

    return desk and desk.access or nil
end

--- Whether a player should be sent live changes to the staff queue: they may work the desk here and their website role can read Support.
---@realm server
---@param client Player
---@return boolean bAllowed
function tickets:CanSeeQueue(client)
    local access = self:GetDeskAccess(client)

    return ( access == "view" or access == "manage" ) and self:CanWorkDesk(client)
end

--- Arms a player's cooldown for one kind of request, answering whether they are still cooling down from the last one and for how long.
---@realm server
---@param client Player
---@param op string
---@return boolean bCooling
---@return number remaining Seconds left when cooling down.
function tickets:IsCoolingDown(client, op)
    local steamID64 = client:SteamID64()
    local perPlayer = self.cooldowns[steamID64]
    if ( !perPlayer ) then
        perPlayer = {}
        self.cooldowns[steamID64] = perPlayer
    end

    local now = RealTime()
    local readyAt = perPlayer[op] or 0
    if ( readyAt > now ) then return true, readyAt - now end

    perPlayer[op] = now + ( COOLDOWNS[op] or 0.5 )

    return false, 0
end

--- Runs a read request now, or once the player's cooldown for it runs out. A second read asked for while one is waiting replaces it, so clicking quickly through tickets loads only the last one instead of dropping it and leaving the view waiting.
---@realm server
---@param client Player
---@param op string
---@param run fun(client: Player)
function tickets:RunWhenReady(client, op, run)
    local bCooling, remaining = self:IsCoolingDown(client, op)
    if ( !bCooling ) then
        client:RemoveTimer("tickets.read." .. op)
        return run(client)
    end

    client:CreateTimer("tickets.read." .. op, remaining + 0.05, 1, function(target)
        tickets:RunWhenReady(target, op, run)
    end)
end

--- Seconds until a player may open another ticket, or 0 when they may now.
---@realm server
---@param client Player
---@return number wait
function tickets:GetCreateWait(client)
    local perPlayer = self.cooldowns[client:SteamID64()]
    local last = perPlayer and perPlayer.lastCreated or 0

    return math.max(0, math.ceil(last + CREATE_INTERVAL - RealTime()))
end

--- How many requests a player has waiting on the platform.
---@realm server
---@param steamID64 string
---@return number count
function tickets:CountInFlight(steamID64)
    local count = 0

    for _, entry in pairs(self.pending) do
        if ( entry.steamID64 == steamID64 ) then
            count = count + 1
        end
    end

    return count
end

--- A fresh id for one request, unique across this server's lifetime.
---@realm server
---@return string requestID
function tickets:NewRequestID()
    self.requestCounter = ( self.requestCounter or 0 ) + 1

    return string.sub(util.SHA256(SysTime() .. ":" .. self.requestCounter .. ":" .. math.random(1, 2147483647)), 1, 24)
end

--- Runs one request's callback, reporting a failure inside it instead of losing the error.
---@realm server
---@param entry table
---@param bOk boolean
---@param data table
---@param code? string
---@param message? string
function tickets:Finish(entry, bOk, data, code, message)
    local bCalled, err = pcall(entry.callback, bOk, data, code, message)
    if ( bCalled ) then return end

    marauth.util:PrintError("[Tickets] The answer to a '" .. tostring(entry.op) .. "' request could not be handled: " .. tostring(err))
end

--- Asks the platform something on a player's behalf. The player is named by the account they are connected with; whether they are staff here travels with the request, and the platform still checks their website role before anything is shown or changed.
---@realm server
---@param client Player
---@param op string One of `list`, `queue`, `get`, `create`, `reply`, `status`, `assign`, `move`.
---@param payload table
---@param callback fun(bOk: boolean, data: table, code: string|nil, message: string|nil)
function tickets:Request(client, op, payload, callback)
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()
    if ( !marauth.util:IsSteamID64(steamID64) ) then
        return callback(false, {}, "account", MESSAGE_ACCOUNT)
    end

    if ( !self:IsAvailable() ) then
        return callback(false, {}, "offline", MESSAGE_OFFLINE)
    end

    if ( self:CountInFlight(steamID64) >= MAX_IN_FLIGHT ) then
        return callback(false, {}, "busy", MESSAGE_BUSY)
    end

    local requestID = self:NewRequestID()
    local entry = {
        steamID64 = steamID64,
        op = op,
        callback = callback,
    }

    self.pending[requestID] = entry

    local bCalled, bSent = pcall(self.backend.Send, {
        requestId = requestID,
        op = op,
        actor = {
            steamId = steamID64,
            name = string.sub(client:SteamName(), 1, 64),
            bStaff = self:CanWorkDesk(client),
        },
        payload = payload,
    })

    if ( !bCalled or bSent != true ) then
        self.pending[requestID] = nil
        return callback(false, {}, "offline", MESSAGE_OFFLINE)
    end

    timer.Simple(REQUEST_TIMEOUT, function()
        if ( tickets.pending[requestID] != entry ) then return end

        tickets.pending[requestID] = nil
        tickets:Finish(entry, false, {}, "timeout", MESSAGE_TIMEOUT)
    end)
end

--- Takes the platform's answer to one request. Called by the backend.
---@realm server
---@param requestID string
---@param result table `{ ok, data?, error?, message? }`.
function tickets:ReceiveResult(requestID, result)
    local entry = self.pending[requestID]
    if ( !entry ) then return end

    self.pending[requestID] = nil

    if ( istable(result) and result.ok == true ) then
        return self:Finish(entry, true, istable(result.data) and result.data or {})
    end

    local code = istable(result) and isstring(result.error) and result.error or "unavailable"
    local message = istable(result) and isstring(result.message) and result.message or MESSAGE_UNAVAILABLE

    self:Finish(entry, false, {}, code, message)
end

--- Answers one action a player took, routed to the callback their client registered under `token`.
---@realm server
---@param client Player
---@param token string
---@param bOk boolean
---@param message? string A phrase reference, or a family key when `count` is given.
---@param data? table
---@param count? number Count the client pluralises the family with.
function tickets:Answer(client, token, bOk, message, data, count)
    if ( !IsValid(client) ) then return end

    local packed = istable(data) and self:Pack(data) or ""

    net.Start("marauth.tickets.result")
        net.WriteString(token)
        net.WriteBool(bOk == true)
        net.WriteString(isstring(message) and message or "")
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
        net.WriteBool(count != nil)
        if ( count != nil ) then
            net.WriteDouble(count)
        end
    net.Send(client)
end

--- Sends a player the tickets they opened. With `bAnnounce`, the client also says what changed while they were away.
---@realm server
---@param client Player
---@param bAnnounce? boolean
function tickets:SendMine(client, bAnnounce)
    self:Request(client, "list", {}, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        if ( !bOk ) then
            net.Start("marauth.tickets.failed")
                net.WriteString(MARAUTH_TICKET_VIEW_MEMBER)
                net.WriteString(message or MESSAGE_UNAVAILABLE)
            net.Send(client)

            return
        end

        local packed = self:Pack(istable(data.tickets) and data.tickets or {})

        net.Start("marauth.tickets.mine")
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
            net.WriteString(isstring(data.webUrl) and data.webUrl or "")
            net.WriteBool(bAnnounce == true)
        net.Send(client)
    end)
end

--- Sends a staff member the queue and records what their website role lets them do, which decides whether they are sent live queue changes from now on.
---@realm server
---@param client Player
---@param bAnnounce? boolean
function tickets:SendDesk(client, bAnnounce)
    if ( !self:CanWorkDesk(client) ) then return end

    self:Request(client, "queue", { closedLimit = 25 }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        if ( !bOk ) then
            if ( code == "no_access" or code == "forbidden" ) then
                self.desks[client:SteamID64()] = { access = "none" }

                net.Start("marauth.tickets.desk.denied")
                    net.WriteString(code)
                    net.WriteString(message or "")
                net.Send(client)

                return
            end

            net.Start("marauth.tickets.failed")
                net.WriteString(MARAUTH_TICKET_VIEW_STAFF)
                net.WriteString(message or MESSAGE_UNAVAILABLE)
            net.Send(client)

            return
        end

        local info = {
            access = isstring(data.access) and data.access or "view",
            canAssignOthers = data.canAssignOthers == true,
            handlers = istable(data.handlers) and data.handlers or {},
            moveTargets = istable(data.moveTargets) and data.moveTargets or {},
            webUrl = isstring(data.webUrl) and data.webUrl or "",
        }

        self.desks[client:SteamID64()] = { access = info.access }

        local packed = self:Pack(istable(data.tickets) and data.tickets or {})

        net.Start("marauth.tickets.desk")
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
            net.WriteTable(info)
            net.WriteBool(bAnnounce == true)
        net.Send(client)
    end)
end

--- Records which conversation a player has on screen, so a change to it reaches them as it happens.
---@realm server
---@param client Player
---@param ticketID string
---@param view string
function tickets:Watch(client, ticketID, view)
    self.watchers[client:SteamID64()] = {
        ticketID = ticketID,
        view = view,
    }
end

--- Forgets the conversation a player had on screen.
---@realm server
---@param client Player
function tickets:Unwatch(client)
    self.watchers[client:SteamID64()] = nil
end

--- Sends a player one conversation, marking it read when they are looking at it. A second change that arrives while one copy is on its way is folded into a single follow-up, so a burst of replies costs one more read, not one each.
---@realm server
---@param client Player
---@param ticketID string
---@param view string
function tickets:SendThread(client, ticketID, view)
    local steamID64 = client:SteamID64()
    local watch = self.watchers[steamID64]
    if ( !watch or watch.ticketID != ticketID or watch.view != view ) then return end

    if ( watch.bBusy ) then
        watch.bDirty = true
        return
    end

    watch.bBusy = true

    self:Request(client, "get", { ticketId = ticketID, view = view, markRead = true }, function(bOk, data, code, message)
        watch.bBusy = false
        if ( !IsValid(client) or self.watchers[steamID64] != watch ) then return end

        if ( !bOk ) then
            if ( code == "not_found" or code == "forbidden" or code == "no_access" ) then
                self.watchers[steamID64] = nil

                net.Start("marauth.tickets.thread.gone")
                    net.WriteString(ticketID)
                    net.WriteString(message or "")
                net.Send(client)

                return
            end

            net.Start("marauth.tickets.failed")
                net.WriteString("thread")
                net.WriteString(message or MESSAGE_UNAVAILABLE)
            net.Send(client)

            return
        end

        local packed = self:Pack({
            ticketID = ticketID,
            view = view,
            ticket = data.ticket,
            messages = istable(data.messages) and data.messages or {},
            omitted = tonumber(data.omitted) or 0,
            webUrl = isstring(data.webUrl) and data.webUrl or "",
        })

        net.Start("marauth.tickets.thread")
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)

        if ( watch.bDirty ) then
            watch.bDirty = false
            self:SendThread(client, ticketID, view)
        end
    end)
end

--- Turns the platform's list of SteamID64s allowed the staff projection into a lookup set, failing closed to nobody when the list is missing or malformed.
---@realm server
---@param list any
---@return table<string, boolean> audience
local function buildStaffAudience(list)
    local audience = {}
    if ( !istable(list) ) then return audience end

    for i = 1, #list do
        if ( isstring(list[i]) and marauth.util:IsSteamID64(list[i]) ) then
            audience[list[i]] = true
        end
    end

    return audience
end

--- Takes a ticket change made anywhere on the platform and passes it on to the people on this server it concerns: the member who opened it sees their own projection, staff whose website role can read Support and who are in the staff audience see theirs, and anyone with the conversation open gets a fresh copy. A staff-only note never leaves the staff side. Called by the backend.
---@realm server
---@param update table `{ event, ticketId, actorId, actorName, staffOnly, staffAudience, member, staff }`.
function tickets:ReceiveUpdate(update)
    local member = update.member
    local staff = update.staff
    if ( !istable(member) or !istable(staff) or !self:IsTicketID(update.ticketId) ) then return end

    local event = {
        event = isstring(update.event) and update.event or "",
        actorId = isstring(update.actorId) and update.actorId or "",
        actorName = isstring(update.actorName) and update.actorName or "",
        bStaffOnly = update.staffOnly == true,
    }

    if ( !event.bStaffOnly and marauth.util:IsSteamID64(member.openedById) ) then
        local opener = player.GetBySteamID64(member.openedById)

        if ( IsValid(opener) ) then
            net.Start("marauth.tickets.update")
                net.WriteString(MARAUTH_TICKET_VIEW_MEMBER)
                net.WriteTable(member)
                net.WriteTable(event)
            net.Send(opener)
        end
    end

    local audience = buildStaffAudience(update.staffAudience)

    local desk = {}
    for _, client in player.Iterator() do
        if ( audience[client:SteamID64()] and self:CanSeeQueue(client) ) then
            desk[#desk + 1] = client
        end
    end

    if ( desk[1] != nil ) then
        net.Start("marauth.tickets.update")
            net.WriteString(MARAUTH_TICKET_VIEW_STAFF)
            net.WriteTable(staff)
            net.WriteTable(event)
        net.Send(desk)
    end

    for steamID64, watch in pairs(self.watchers) do
        if ( watch.ticketID != update.ticketId ) then continue end
        if ( event.bStaffOnly and watch.view != MARAUTH_TICKET_VIEW_STAFF ) then continue end
        if ( watch.view == MARAUTH_TICKET_VIEW_STAFF and !audience[steamID64] ) then continue end

        local client = player.GetBySteamID64(steamID64)
        if ( !IsValid(client) ) then
            self.watchers[steamID64] = nil
            continue
        end

        self:SendThread(client, watch.ticketID, watch.view)
    end

    hook.Run("OnTicketUpdated", update)
end

--- Brings a joining player up to date: whether the desk is reachable at once, then, once they are in, their tickets and, for staff, the queue, each told about what changed while they were away. Runs once per connection, not on every character switch.
---@realm server
---@param client Player
function tickets:OnPlayerReady(client)
    if ( !IsValid(client) or client:IsBot() ) then return end

    net.Start("marauth.tickets.state")
        net.WriteBool(self.bAvailable == true)
    net.Send(client)

    self:SendBoardState(client)

    local steamID64 = client:SteamID64()
    if ( self.greeted[steamID64] ) then return end

    self.greeted[steamID64] = true

    client:CreateTimer("tickets.greet", JOIN_DELAY, 1, function(target)
        tickets.welcomed[target:SteamID64()] = true

        if ( !tickets:IsAvailable() ) then return end

        tickets:SendMine(target, true)

        if ( tickets:CanWorkDesk(target) ) then
            tickets:SendDesk(target, true)
        end
    end)
end

--- Forgets everything held for a player who left.
---@realm server
---@param client Player
function tickets:OnPlayerDisconnected(client)
    local steamID64 = client:SteamID64()

    self.watchers[steamID64] = nil
    self.desks[steamID64] = nil
    self.cooldowns[steamID64] = nil
    self.greeted[steamID64] = nil
    self.welcomed[steamID64] = nil
end

--- Forgets a staff member's checked website access when their group changes, so the queue is read again instead of trusting what their old group was allowed. A player already past the join greeting who can still work the desk gets the queue straight away, so the ticket board and live updates follow a promotion without opening F1.
---@realm server
---@param client Player
function tickets:OnPlayerUsergroupChanged(client)
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()
    self.desks[steamID64] = nil

    if ( !self.welcomed[steamID64] or !self:CanWorkDesk(client) ) then return end

    self:SendDesk(client)
end

--- Sends the queue to a member of staff coming back on duty. While they were off duty they resolved as `user`, so they were sent no live queue changes and their copy is stale.
---@realm server
---@param client Player
---@param bOnDuty boolean
function tickets:OnPlayerDutyChanged(client, bOnDuty)
    if ( !bOnDuty or !IsValid(client) ) then return end
    if ( !self.welcomed[client:SteamID64()] or !self:CanWorkDesk(client) ) then return end

    self:SendDesk(client)
end

tickets:LoadBoardState()

hook.Add("PlayerReady", "marauth.admin.tickets.ready", function(client)
    tickets:OnPlayerReady(client)
end)

hook.Add("PlayerDisconnected", "marauth.admin.tickets.disconnected", function(client)
    tickets:OnPlayerDisconnected(client)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.admin.tickets.usergroup", function(client)
    tickets:OnPlayerUsergroupChanged(client)
end)

hook.Add("OnPlayerDutyChanged", "marauth.admin.tickets.duty", function(client, bOnDuty)
    tickets:OnPlayerDutyChanged(client, bOnDuty)
end)

timer.Create("marauth.admin.tickets.availability", 2, 0, function()
    tickets:CheckAvailability()
end)
