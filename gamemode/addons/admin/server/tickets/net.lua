--- Net handlers behind the Help tab's Support page and the Admin tab's Support section. Every payload is checked here before it is sent anywhere: shapes, lengths and the player's privileges on this server. The platform then checks the same things again against the website role behind the account, so neither side has to trust the other with a decision.
---@realm server

local tickets = marauth.admin.tickets

--- Longest action token a client may route an answer under.
local TOKEN_MAX = 32

--- Reads an action token, or nil for anything that is not one.
---@realm server
---@param token any
---@return string|nil token
local function readToken(token)
    if ( !isstring(token) or token == "" or #token > TOKEN_MAX ) then return nil end

    return token
end

--- Answers one action with a refusal.
---@realm server
---@param client Player
---@param token string
---@param message string
---@param count? number Count the client pluralises a family message with.
local function refuse(client, token, message, count)
    tickets:Answer(client, token, false, message, nil, count)
end

--- Whether a player is a person with an account, not a bot or a stale reference.
---@realm server
---@param client Player
---@return boolean bValid
local function isPerson(client)
    return marauth.util:IsValidPlayer(client) and IsValid(client) and !client:IsBot()
end

net.Receive("marauth.tickets.mine", function(len, client)
    if ( !isPerson(client) ) then return end

    tickets:RunWhenReady(client, "list", function(target)
        tickets:SendMine(target, false)
    end)
end)

net.Receive("marauth.tickets.desk", function(len, client)
    if ( !isPerson(client) or !tickets:CanWorkDesk(client) ) then return end

    tickets:RunWhenReady(client, "queue", function(target)
        tickets:SendDesk(target, false)
    end)
end)

net.Receive("marauth.tickets.board", function(len, client)
    local bHidden = net.ReadBool()

    if ( !isPerson(client) or !tickets:CanWorkDesk(client) ) then return end
    if ( !client:HasPrivilege(MARAUTH_PRIV_TICKETS_BOARD) ) then return end

    tickets:SetBoardHidden(bHidden, client)
    client:Notify(tickets.bBoardHidden and "@admin.server.tickets.board.hidden" or "@admin.server.tickets.board.shown")
end)

net.Receive("marauth.tickets.open", function(len, client)
    local ticketID = net.ReadString()
    local view = net.ReadString()

    if ( !isPerson(client) ) then return end
    if ( !tickets:IsTicketID(ticketID) or !tickets:IsView(view) ) then return end
    if ( view == MARAUTH_TICKET_VIEW_STAFF and !tickets:CanWorkDesk(client) ) then return end

    tickets:Watch(client, ticketID, view)

    tickets:RunWhenReady(client, "get", function(target)
        tickets:SendThread(target, ticketID, view)
    end)
end)

net.Receive("marauth.tickets.close", function(len, client)
    if ( !isPerson(client) ) then return end

    tickets:Unwatch(client)
end)

net.Receive("marauth.tickets.create", function(len, client)
    local token = net.ReadString()
    local draft = net.ReadTable()

    token = readToken(token)
    if ( !isPerson(client) or !token ) then return end
    if ( !istable(draft) ) then return refuse(client, token, "@admin.server.tickets.unreadable.ticket") end

    if ( !tickets:CanOpenTickets(client) ) then
        return refuse(client, token, "@admin.server.tickets.open.off")
    end

    local subject, body, clientRef = draft.subject, draft.body, draft.clientRef
    if ( !isstring(subject) or !isstring(draft.category) or !isstring(body) or !tickets:IsClientRef(clientRef) ) then
        return refuse(client, token, "@admin.server.tickets.unreadable.ticket")
    end

    local category = tickets:ResolveCategory(draft.category)
    local problem = tickets:DraftProblem(subject, category, body)
    if ( problem ) then return refuse(client, token, problem) end

    local wait = tickets:GetCreateWait(client)
    if ( wait > 0 ) then
        return refuse(client, token, "admin.server.tickets.create.wait", wait)
    end

    if ( tickets:IsCoolingDown(client, "create") ) then return end

    tickets:Request(client, "create", {
        subject = string.Trim(subject),
        category = category,
        body = string.Trim(body),
        clientRef = clientRef,
    }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        if ( bOk ) then
            local perPlayer = tickets.cooldowns[client:SteamID64()]
            if ( perPlayer ) then
                perPlayer.lastCreated = RealTime()
            end

            hook.Run("OnPlayerOpenedTicket", client, data.ticket)
        end

        tickets:Answer(client, token, bOk, message, bOk and { ticket = data.ticket, view = MARAUTH_TICKET_VIEW_MEMBER } or nil)
    end)
end)

net.Receive("marauth.tickets.reply", function(len, client)
    local token = net.ReadString()
    local ticketID = net.ReadString()
    local body = net.ReadString()
    local bNote = net.ReadBool()
    local view = net.ReadString()
    local clientRef = net.ReadString()

    token = readToken(token)
    if ( !isPerson(client) or !token ) then return end

    if ( !tickets:IsTicketID(ticketID) or !isstring(body) or !tickets:IsView(view) or !tickets:IsClientRef(clientRef) ) then
        return refuse(client, token, "@admin.server.tickets.reply.unreadable")
    end

    local bStaffView = view == MARAUTH_TICKET_VIEW_STAFF
    if ( bStaffView and !tickets:CanWorkDesk(client) ) then return end

    if ( !bStaffView and !tickets:CanOpenTickets(client) ) then
        return refuse(client, token, "@admin.server.tickets.reply.off")
    end

    local problem = tickets:ReplyProblem(body)
    if ( problem ) then return refuse(client, token, problem) end

    if ( tickets:IsCoolingDown(client, "reply") ) then
        return refuse(client, token, "@admin.server.tickets.slowdown.send")
    end

    tickets:Request(client, "reply", {
        ticketId = ticketID,
        body = string.Trim(body),
        staffOnly = bStaffView and bNote == true,
        view = view,
        clientRef = clientRef,
    }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        tickets:Answer(client, token, bOk, message, bOk and { ticket = data.ticket, message = data.message, view = view } or nil)
    end)
end)

--- Fires `CanPlayerCloseTicket(client, ticketID)` before a close is sent to the platform, return false (and a reason) to refuse.
net.Receive("marauth.tickets.status", function(len, client)
    local token = net.ReadString()
    local ticketID = net.ReadString()
    local status = net.ReadString()

    token = readToken(token)
    if ( !isPerson(client) or !token ) then return end
    if ( !tickets:CanWorkDesk(client) ) then return end
    if ( !tickets:IsTicketID(ticketID) or !tickets:IsStatus(status) ) then return refuse(client, token, "@admin.server.tickets.change.unreadable") end
    if ( tickets:IsCoolingDown(client, "status") ) then return refuse(client, token, "@admin.server.tickets.slowdown.retry") end

    if ( status == MARAUTH_TICKET_STATUS_CLOSED ) then
        local bPermitted, permitReason = hook.Run("CanPlayerCloseTicket", client, ticketID)
        if ( bPermitted == false ) then
            return refuse(client, token, isstring(permitReason) and permitReason or "@admin.server.tickets.close.refused")
        end
    end

    tickets:Request(client, "status", { ticketId = ticketID, status = status }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        tickets:Answer(client, token, bOk, message, bOk and { ticket = data.ticket, view = MARAUTH_TICKET_VIEW_STAFF } or nil)
    end)
end)

--- Fires `CanPlayerAssignTicket(client, ticketID, target)` before an assignment or claim is sent to the platform, `target` being "" for unassigned or the SteamID64 taking it; return false (and a reason) to refuse.
net.Receive("marauth.tickets.assign", function(len, client)
    local token = net.ReadString()
    local ticketID = net.ReadString()
    local target = net.ReadString()

    token = readToken(token)
    if ( !isPerson(client) or !token ) then return end
    if ( !tickets:CanWorkDesk(client) ) then return end
    if ( !tickets:IsTicketID(ticketID) ) then return refuse(client, token, "@admin.server.tickets.change.unreadable") end

    if ( target != "" and !marauth.util:IsSteamID64(target) ) then
        return refuse(client, token, "@admin.server.tickets.assign.badtarget")
    end

    if ( tickets:IsCoolingDown(client, "assign") ) then return refuse(client, token, "@admin.server.tickets.slowdown.retry") end

    local bPermitted, permitReason = hook.Run("CanPlayerAssignTicket", client, ticketID, target)
    if ( bPermitted == false ) then
        return refuse(client, token, isstring(permitReason) and permitReason or "@admin.server.tickets.assign.refused")
    end

    tickets:Request(client, "assign", { ticketId = ticketID, to = target }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        tickets:Answer(client, token, bOk, message, bOk and { ticket = data.ticket, view = MARAUTH_TICKET_VIEW_STAFF } or nil)
    end)
end)

--- Fires `CanPlayerMoveTicket(client, ticketID, category)` before a ticket is moved to another team, return false (and a reason) to refuse.
net.Receive("marauth.tickets.move", function(len, client)
    local token = net.ReadString()
    local ticketID = net.ReadString()
    local category = net.ReadString()

    token = readToken(token)
    if ( !isPerson(client) or !token ) then return end
    if ( !tickets:CanWorkDesk(client) ) then return end
    if ( !tickets:IsTicketID(ticketID) or !tickets:IsCategory(category) ) then return refuse(client, token, "@admin.server.tickets.change.unreadable") end
    if ( tickets:IsCoolingDown(client, "move") ) then return refuse(client, token, "@admin.server.tickets.slowdown.retry") end

    local bPermitted, permitReason = hook.Run("CanPlayerMoveTicket", client, ticketID, category)
    if ( bPermitted == false ) then
        return refuse(client, token, isstring(permitReason) and permitReason or "@admin.server.tickets.move.refused")
    end

    tickets:Request(client, "move", { ticketId = ticketID, category = category }, function(bOk, data, code, message)
        if ( !IsValid(client) ) then return end

        tickets:Answer(client, token, bOk, message, bOk and { ticket = data.ticket, view = MARAUTH_TICKET_VIEW_STAFF } or nil)
    end)
end)
