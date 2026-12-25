---@class marauth.admin.tickets
--- Support tickets in game. Players open and follow their tickets from F1 Help, and staff work the queue from the Support section of F1 Admin.
---
--- The tickets live on the platform, not in this server's database, so the website and every server read and write the same conversations and see each other's changes as they happen. This folder is the in-game surface and every check in front of it; it reaches the platform through whatever backend registers itself with `SetBackend` (Relay, on a server that runs it) and shows the desk as unavailable when there is none.
---
--- The server half lives in `server/tickets/tickets.lua` (requests, live updates, alerts on join) and `server/tickets/net.lua`; the client store in `client/tickets.lua`; the Help page and the Admin section under `ui/`. This file is the vocabulary both realms speak, and it mirrors `@resilience/shared/tickets` on the platform.
---@field mine table Client side: the local player's own tickets, `{ tickets, byID, bLoaded, problem }`.
---@field desk table Client side: the staff queue, `{ tickets, byID, bLoaded, access, canAssignOthers, handlers, moveTargets, denied, problem }`.
---@field thread table|nil Client side: the conversation open on screen, `{ ticketID, view, ticket, messages, omitted }`.
---@field reads table<string, number> Client side: when the local player last read each ticket, in unix milliseconds.
marauth.admin = marauth.admin or {}
marauth.admin.tickets = marauth.admin.tickets or {}

local tickets = marauth.admin.tickets

-- Stored ticket states, matching the platform. `open` waits on staff, `pending` waits on the member, `closed` is resolved.
MARAUTH_TICKET_STATUS_OPEN    = "open"
MARAUTH_TICKET_STATUS_PENDING = "pending"
MARAUTH_TICKET_STATUS_CLOSED  = "closed"

-- Whose eyes a ticket is shown to. A member never sees internal notes; staff see everything.
MARAUTH_TICKET_VIEW_MEMBER = "member"
MARAUTH_TICKET_VIEW_STAFF  = "staff"

-- Limits, in characters, matching the platform so a message is never accepted here and refused there.
MARAUTH_TICKET_SUBJECT_MAX = 140
MARAUTH_TICKET_OPENING_MIN = 5
MARAUTH_TICKET_BODY_MAX    = 5000

-- Ceiling on the bytes of one subject or message a client may send, before the character limits are even counted. Generous for multi-byte text, and far below anything that could strain a network message.
MARAUTH_TICKET_SUBJECT_BYTES = 600
MARAUTH_TICKET_BODY_BYTES    = 20000

-- Where players are sent to read a ticket on the website when the platform has not said yet, such as `https://project-marauth.com`. Once the desk is connected, the address the platform reports wins. Empty hides the website links until then.
MARAUTH_CONFIG_TICKETS_WEBSITE = MARAUTH_CONFIG_TICKETS_WEBSITE or ""

-- Opening and replying to your own tickets. Declared at `user`, so every player has it; a server can deny it to a group to stop that group writing to staff without hiding the tickets they already have.
MARAUTH_PRIV_TICKETS_OPEN = "admin.tickets.open"

-- The Support section of the Admin tab, which is also what lets someone work the queue in game. Their website role still decides what they may change there.
MARAUTH_PRIV_TICKETS_DESK = MARAUTH_PRIV_PREFIX_SECTION .. "tickets"

-- Hiding the ticket board on the HUD from the rest of staff, for the whole server. Declared at `superadmin`, and whoever holds it keeps seeing the board while it is hidden.
MARAUTH_PRIV_TICKETS_BOARD = "admin.tickets.board"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_TICKETS_OPEN, {
        name        = "@admin.shared.privilege.tickets.open.name",
        description = "@admin.shared.privilege.tickets.open.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "user",
    })

    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_TICKETS_BOARD, {
        name        = "@admin.shared.privilege.tickets.board.name",
        description = "@admin.shared.privilege.tickets.board.description",
        category    = MARAUTH_PRIV_CATEGORY_PANEL,
        minAccess   = "superadmin",
    })
end

--- The teams a ticket can be filed under, in the order the picker offers them.
tickets.categories = {
    { id = "staff",       name = "@admin.shared.tickets.category.staff.name", description = "@admin.shared.tickets.category.staff.description" },
    { id = "development", name = "@admin.shared.tickets.category.development.name", description = "@admin.shared.tickets.category.development.description" },
    { id = "creative",    name = "@admin.shared.tickets.category.creative.name", description = "@admin.shared.tickets.category.creative.description" },
    { id = "management",  name = "@admin.shared.tickets.category.management.name", description = "@admin.shared.tickets.category.management.description" },
}

--- Team ids that drafts and tickets filed before the teams existed used, mapped to the team that replaces each.
tickets.legacyCategories = {
    support = "staff",
    report = "staff",
    other = "staff",
    bug = "development",
}

tickets.categoryNames = {}
tickets.categoryDescriptions = {}
for i = 1, #tickets.categories do
    tickets.categoryNames[tickets.categories[i].id] = tickets.categories[i].name
    tickets.categoryDescriptions[tickets.categories[i].id] = tickets.categories[i].description
end

--- How each status reads, per view. A member is told who the ticket is waiting on in their own terms.
tickets.statusLabels = {
    [MARAUTH_TICKET_VIEW_MEMBER] = {
        [MARAUTH_TICKET_STATUS_OPEN]    = "admin.shared.tickets.status.member.open",
        [MARAUTH_TICKET_STATUS_PENDING] = "admin.shared.tickets.status.member.pending",
        [MARAUTH_TICKET_STATUS_CLOSED]  = "admin.shared.tickets.status.closed",
    },
    [MARAUTH_TICKET_VIEW_STAFF] = {
        [MARAUTH_TICKET_STATUS_OPEN]    = "admin.shared.tickets.status.staff.open",
        [MARAUTH_TICKET_STATUS_PENDING] = "admin.shared.tickets.status.staff.pending",
        [MARAUTH_TICKET_STATUS_CLOSED]  = "admin.shared.tickets.status.closed",
    },
}

--- The line under a member's conversation saying what happens next, matching the website's.
tickets.memberFootnotes = {
    [MARAUTH_TICKET_STATUS_OPEN]    = "@admin.shared.tickets.footnote.open",
    [MARAUTH_TICKET_STATUS_PENDING] = "@admin.shared.tickets.footnote.pending",
    [MARAUTH_TICKET_STATUS_CLOSED]  = "@admin.shared.tickets.footnote.closed",
}

--- Whether a value is a ticket status.
---@realm shared
---@param status any
---@return boolean bValid
function tickets:IsStatus(status)
    return status == MARAUTH_TICKET_STATUS_OPEN or status == MARAUTH_TICKET_STATUS_PENDING or status == MARAUTH_TICKET_STATUS_CLOSED
end

--- Whether a value is one of the teams a ticket can be filed under.
---@realm shared
---@param category any
---@return boolean bValid
function tickets:IsCategory(category)
    return isstring(category) and self.categoryNames[category] != nil
end

--- Turns a team id into the current one, so a draft or ticket filed under an old id maps to its replacement, or nil when it is neither.
---@realm shared
---@param category any
---@return string|nil team
function tickets:ResolveCategory(category)
    if ( !isstring(category) ) then return nil end
    if ( self.categoryNames[category] != nil ) then return category end

    return self.legacyCategories[category]
end

--- Whether a value is a view.
---@realm shared
---@param view any
---@return boolean bValid
function tickets:IsView(view)
    return view == MARAUTH_TICKET_VIEW_MEMBER or view == MARAUTH_TICKET_VIEW_STAFF
end

--- Whether a value looks like a platform ticket id.
---@realm shared
---@param ticketID any
---@return boolean bValid
function tickets:IsTicketID(ticketID)
    return isstring(ticketID) and #ticketID >= 1 and #ticketID <= 64 and string.match(ticketID, "^[%w_%-]+$") != nil
end

--- Whether a value is a usable reference for a draft, the key a retried send is recognised by.
---@realm shared
---@param clientRef any
---@return boolean bValid
function tickets:IsClientRef(clientRef)
    return isstring(clientRef) and #clientRef >= 6 and #clientRef <= 64 and string.match(clientRef, "^[%w_%-]+$") != nil
end

--- How a status reads in a view.
---@realm shared
---@param status string
---@param view? string Defaults to the member view.
---@return string label
function tickets:GetStatusLabel(status, view)
    local labels = self.statusLabels[view] or self.statusLabels[MARAUTH_TICKET_VIEW_MEMBER]
    local key = labels[status]

    return key and marauth.language:Get(key) or tostring(status)
end

--- How a team reads, resolving a ticket filed under an old id too.
---@realm shared
---@param category string
---@return string name
function tickets:GetCategoryName(category)
    local team = self:ResolveCategory(category)

    return team and marauth.language:Translate(self.categoryNames[team]) or tostring(category)
end

--- Counts characters the way people do, so an accented letter or an emoji is one character here and on the website alike.
---@realm shared
---@param text string
---@return number length
function tickets:TextLength(text)
    return utf8.len(text) or #text
end

--- What is wrong with a new ticket, in the words the platform would use, or nil when it may be sent.
---@realm shared
---@param subject string
---@param category string
---@param body string
---@return string|nil problem
function tickets:DraftProblem(subject, category, body)
    subject = string.Trim(tostring(subject or ""))
    body = string.Trim(tostring(body or ""))

    if ( subject == "" ) then return marauth.language:Pack("admin.shared.tickets.problem.subject") end
    if ( #subject > MARAUTH_TICKET_SUBJECT_BYTES or self:TextLength(subject) > MARAUTH_TICKET_SUBJECT_MAX ) then return marauth.language:Pack("admin.shared.tickets.problem.subject_long", MARAUTH_TICKET_SUBJECT_MAX) end
    if ( !self:IsCategory(category) ) then return marauth.language:Pack("admin.shared.tickets.problem.category") end
    if ( self:TextLength(body) < MARAUTH_TICKET_OPENING_MIN ) then return marauth.language:Pack("admin.shared.tickets.problem.opening", MARAUTH_TICKET_OPENING_MIN) end
    if ( #body > MARAUTH_TICKET_BODY_BYTES or self:TextLength(body) > MARAUTH_TICKET_BODY_MAX ) then return marauth.language:Pack("admin.shared.tickets.problem.body_long", MARAUTH_TICKET_BODY_MAX) end

    return nil
end

--- What is wrong with a reply, or nil when it may be sent.
---@realm shared
---@param body string
---@return string|nil problem
function tickets:ReplyProblem(body)
    body = string.Trim(tostring(body or ""))

    if ( body == "" ) then return marauth.language:Pack("admin.shared.tickets.problem.reply") end
    if ( #body > MARAUTH_TICKET_BODY_BYTES or self:TextLength(body) > MARAUTH_TICKET_BODY_MAX ) then return marauth.language:Pack("admin.shared.tickets.problem.body_long", MARAUTH_TICKET_BODY_MAX) end

    return nil
end

--- Whether a ticket has something its reader has not seen. Mirrors `isTicketUnread` on the platform: their own messages never count, a member is also told about a ticket closed since they last looked, and staff are only told about tickets still in play.
---@realm shared
---@param summary table A ticket summary.
---@param view string The view it was projected for.
---@param steamID64 string The reader.
---@param readAt? number When they last read it, in unix milliseconds; defaults to the summary's own.
---@return boolean bUnread
function tickets:IsUnread(summary, view, steamID64, readAt)
    if ( !istable(summary) ) then return false end

    readAt = math.max(tonumber(readAt) or 0, tonumber(summary.readAt) or 0)

    if ( view == MARAUTH_TICKET_VIEW_STAFF and summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then return false end
    if ( summary.lastAuthorId != steamID64 and ( tonumber(summary.lastMessageAt) or 0 ) > readAt ) then return true end

    return view == MARAUTH_TICKET_VIEW_MEMBER and isnumber(summary.closedAt) and summary.closedAt > readAt
end

--- Packs a table for the wire, for lists and conversations that would not fit one network message as they are.
---@realm shared
---@param data table
---@return string packed
function tickets:Pack(data)
    return util.Compress(sfs.encode(data)) or ""
end

--- Unpacks what `Pack` produced, or nil for anything that does not decode.
---@realm shared
---@param packed any
---@return table|nil data
function tickets:Unpack(packed)
    if ( !isstring(packed) or packed == "" ) then return nil end

    local raw = util.Decompress(packed)
    if ( !isstring(raw) ) then return nil end

    local bDecoded, data = pcall(sfs.decode, raw)
    if ( !bDecoded or !istable(data) ) then return nil end

    return data
end

--- Unix seconds for a platform time, which arrives in milliseconds.
---@realm shared
---@param milliseconds number|nil
---@return number seconds
function tickets:ToSeconds(milliseconds)
    return math.floor(( tonumber(milliseconds) or 0 ) / 1000)
end
