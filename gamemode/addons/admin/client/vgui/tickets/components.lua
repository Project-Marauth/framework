--- The pieces both ticket surfaces are built from: one message, the reply box, and the conversation view that holds them. The Help page and the Admin section only differ in what they put around a conversation and in the view they open it with, so a ticket reads the same to the member who wrote it and to the staff member answering it.
---@realm client

local tickets = marauth.admin.tickets
local kit = marauth.kit

--- Seconds between two refreshes of a message's age.
local MESSAGE_TICK = 15

--- How close to the bottom, in pixels, a conversation counts as read to the end, so a new message keeps it pinned there.
local PIN_DISTANCE = 24

--- Frames a conversation keeps reaching for its end after messages land, since their heights settle over the first layouts.
local END_FRAMES = 4

local TextBase = baseclass.Get("DTextEntry")

---@class marauth.admin.tickets.message : Panel
--- One message: who wrote it and how long ago on a letterspaced caption line, then the text, wrapped to the width. Staff replies carry a staff tag. An internal note carries a warning-tinted tag and rule, so it is never mistaken for something the member can read. A message shortened for the game says where the rest is.
local MESSAGE = {}

function MESSAGE:Init()
    self:SetMouseInputEnabled(false)

    self.body = self:Add("marauth.kit.text")
    self.body:SetFont("marauth.kit.body")
    self.body:SetTextColor(MARAUTH_COLOR_WHITE_80)

    self.tags = {}
    self.nextTick = 0
end

--- Binds the message.
---@realm client
---@param message table A message view from the platform.
---@param localID string The local player's SteamID64, so their own messages read as theirs.
function MESSAGE:SetMessage(message, localID)
    self.message = message
    self.bOwn = message.authorId == localID
    self.bNote = message.staffOnly == true
    self.spacedAuthor = kit.Spaced(self.bOwn and marauth.language:Get("admin.panel.tickets.message.you") or tostring(message.authorName or marauth.language:Get("admin.panel.moderation.unknown")))

    self.tags = {}
    if ( self.bNote ) then
        self.tags[1] = { text = kit.Spaced(marauth.language:Get("admin.panel.tickets.message.note")), color = MARAUTH_COLOR_WARNING }
    elseif ( message.fromStaff ) then
        self.tags[1] = { text = kit.Spaced(marauth.language:Get("admin.panel.tickets.message.staff")), color = MARAUTH_COLOR_WHITE_60 }
    end

    self.origin = message.origin == "game" and marauth.language:Get("admin.panel.tickets.message.origin.game") or marauth.language:Get("admin.panel.tickets.message.origin.website")
    self.footnote = message.clipped and marauth.language:Get("admin.panel.tickets.message.clipped") or nil

    self.body:SetText(tostring(message.body or ""))
    self.body:SetTextColor(self.bNote and ColorAlpha(MARAUTH_COLOR_WARNING, 225) or MARAUTH_COLOR_WHITE_80)

    self:Tick()
    self:InvalidateLayout()
end

--- Rewrites the message's age.
---@realm client
function MESSAGE:Tick()
    if ( !self.message ) then return end

    self.meta = marauth.language:Get("admin.panel.pair", kit.RelativeTime(tickets:ToSeconds(self.message.createdAt)), self.origin)
    self.nextTick = RealTime() + MESSAGE_TICK
end

--- Space from the left edge to the text, deeper for a note so its rule has room.
---@realm client
---@return number inset
function MESSAGE:GetInset()
    return self.bNote and ScreenScale(4) or 0
end

function MESSAGE:PerformLayout(width)
    local inset = self:GetInset()
    local captionTall = ScreenScale(9)

    self.body:SetPos(inset, captionTall)
    self.body:SetWide(math.max(0, width - inset))
    self.body:Measure()

    local tall = captionTall + self.body:GetTall() + ScreenScale(6)
    if ( self.footnote ) then
        local _, smallTall = kit.TextSize("A", "marauth.kit.small")
        tall = tall + ScreenScale(1.5) + smallTall
    end

    tall = math.ceil(tall)
    if ( self:GetTall() != tall ) then
        self:SetTall(tall)
    end
end

function MESSAGE:Think()
    kit.ApplyReveal(self)

    if ( RealTime() >= self.nextTick ) then
        self:Tick()
    end
end

function MESSAGE:Paint(width, height)
    if ( !self.message ) then return end

    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local inset = self:GetInset()
    local captionY = math.floor(ScreenScale(4) + slide)

    if ( self.bNote ) then
        marauth.render.Draw(0, 0, ScreenScale(1), 1, height - ScreenScale(7), ColorAlpha(MARAUTH_COLOR_WARNING, 170))
    end

    local authorColor = self.bOwn and MARAUTH_COLOR_WHITE_50 or MARAUTH_COLOR_WHITE
    draw.SimpleText(self.spacedAuthor, "marauth.kit.meta", inset, captionY, authorColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local x = inset + kit.TextSize(self.spacedAuthor, "marauth.kit.meta") + ScreenScale(3)
    local tagTall = ScreenScale(6)

    for i = 1, #self.tags do
        local tag = self.tags[i]
        local tagWide = kit.TextSize(tag.text, "marauth.kit.meta") + ScreenScale(4)
        local tagY = math.floor(captionY - tagTall / 2)

        marauth.render.Draw(0, x, tagY, tagWide, tagTall, ColorAlpha(tag.color, 18))
        marauth.render.DrawOutlined(0, x, tagY, tagWide, tagTall, ColorAlpha(tag.color, 90), 1)
        draw.SimpleText(tag.text, "marauth.kit.meta", x + tagWide / 2, captionY, tag.color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        x = x + tagWide + ScreenScale(2)
    end

    if ( self.meta ) then
        draw.SimpleText(kit.Ellipsize(self.meta, "marauth.kit.small", math.max(0, width - x - ScreenScale(2))), "marauth.kit.small", width, captionY, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    if ( self.footnote ) then
        draw.SimpleText(self.footnote, "marauth.kit.small", inset, self.body:GetY() + self.body:GetTall() + ScreenScale(1.5), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    kit.Rule(0, height - ScreenScale(2), width, MARAUTH_COLOR_WHITE_05)
end

vgui.Register("marauth.admin.tickets.message", MESSAGE, "Panel")

---@class marauth.admin.tickets.composer : EditablePanel
--- The reply box under a conversation: a field that grows with the reply, an internal-note switch for staff, a character count, the send action, and one line saying what sending does or what went wrong. The text lives in a draft, so a refresh, the menu closing or a failed send never loses it. Ctrl+Enter sends.
local COMPOSER = {}

function COMPOSER:Init()
    kit.KeepDockOrder(self)
    self:DockPadding(0, ScreenScale(4), 0, 0)

    self.bNote = false
    self.bBusy = false
    self.bLocked = false
    self.submitLabel = marauth.language:Get("admin.panel.tickets.composer.send")

    self.area = kit.TextArea(self, nil, marauth.language:Get("admin.panel.tickets.composer.placeholder"))
    self.area:DockMargin(0, 0, 0, ScreenScale(2))
    self.area:SetLines(2, 6)

    self.area.OnHeightChanged = function()
        self:InvalidateLayout()
    end

    self.area.OnChange = function()
        self:OnTextChanged()
    end

    self.area.OnKeyCodeTyped = function(area, code)
        return self:OnAreaKey(area, code)
    end

    self.footer = self:Add("EditablePanel")
    self.footer:Dock(TOP)
    self.footer:SetTall(ScreenScale(11))

    self.footer.Paint = function(_, width, height)
        self:PaintFooter(width, height)
    end

    self.send = kit.Action(self.footer, self.submitLabel, function()
        self:Submit()
    end, { bPrimary = true })

    self.send:Dock(RIGHT)

    self.noteToggle = self.footer:Add("marauth.kit.toggle")
    self.noteToggle:Dock(LEFT)
    self.noteToggle:DockMargin(0, ScreenScale(2), ScreenScale(2), ScreenScale(2))

    self.noteToggle.OnValueChanged = function(_, bValue)
        self:SetNote(bValue)
    end

    kit.Tip(self.noteToggle, marauth.language:Get("admin.panel.tickets.note.title"), marauth.language:Get("admin.panel.tickets.note.body"))
    self.noteToggle:SetVisible(false)

    self.notice = self:Add("marauth.kit.text")
    self.notice:Dock(TOP)
    self.notice:DockMargin(0, ScreenScale(1.5), 0, 0)
    self.notice:SetFont("marauth.kit.small")
    self.notice:SetTextColor(MARAUTH_COLOR_WHITE_40)

    self.spacedHint = kit.Spaced(marauth.language:Get("admin.panel.tickets.composer.hint"))
    self.spacedNote = kit.Spaced(marauth.language:Get("admin.panel.tickets.message.note"))
end

--- Configures the box. `options`: `draftKey` (where the text is kept), `bNotes` (offer the internal-note switch), `submitLabel`, `guidance` (the line under the box), `noteGuidance` (that line while a note is being written), `placeholder`, and `onSubmit(text, bNote, clientRef, finish)`, which must call `finish(bOk, message)` once the answer is in.
---@realm client
---@param options table
function COMPOSER:Setup(options)
    self.draftKey = options.draftKey
    self.onSubmit = options.onSubmit
    self.bNotes = options.bNotes == true
    self.noteGuidance = isstring(options.noteGuidance) and options.noteGuidance or nil

    self.noteToggle:SetVisible(self.bNotes)
    self:SetSubmitLabel(options.submitLabel or marauth.language:Get("admin.panel.tickets.composer.send"))
    self:SetGuidance(options.guidance)

    self.placeholder = isstring(options.placeholder) and options.placeholder or marauth.language:Get("admin.panel.tickets.composer.placeholder")
    self.area:SetPlaceholderText(self.placeholder)

    local draft = tickets:GetDraft(self.draftKey)
    self.area:SetValue(draft.text or "")
    self:SetNote(self.bNotes and draft.bNote == true)
    self.noteToggle:SetValue(self.bNote, true)
end

--- Sets the send action's label.
---@realm client
---@param text string
function COMPOSER:SetSubmitLabel(text)
    if ( self.submitLabel == text and !self.bBusy ) then return end

    self.submitLabel = text
    self.send:SetWide(0)
    self.send:SetAction(self.bBusy and marauth.language:Get("admin.panel.tickets.composer.sending") or text, self.bNote and MARAUTH_COLOR_WARNING or nil)
end

--- Sets the line under the box when nothing has gone wrong.
---@realm client
---@param text? string
function COMPOSER:SetGuidance(text)
    self.guidance = isstring(text) and text or ""
    self:RefreshNotice()
end

--- The guidance that fits the mode the box is in.
---@realm client
---@return string guidance
function COMPOSER:GetGuidance()
    if ( self.bNote and self.noteGuidance ) then return self.noteGuidance end

    return self.guidance or ""
end

--- Shows the lock reason, the last problem, or the guidance, in that order.
---@realm client
function COMPOSER:RefreshNotice()
    if ( self.bLocked and isstring(self.lockReason) ) then
        self.notice:SetTextColor(MARAUTH_COLOR_WARNING)
        self.notice:SetText(self.lockReason)
    elseif ( self.problem ) then
        self.notice:SetTextColor(MARAUTH_COLOR_ERROR)
        self.notice:SetText(self.problem)
    else
        self.notice:SetTextColor(self.bNote and ColorAlpha(MARAUTH_COLOR_WARNING, 170) or MARAUTH_COLOR_WHITE_40)
        self.notice:SetText(self:GetGuidance())
    end

    self:InvalidateLayout()
end

--- Shows what went wrong under the box, in red, until the text changes or the next send.
---@realm client
---@param text? string Clears it when nil.
function COMPOSER:SetProblem(text)
    self.problem = isstring(text) and text != "" and marauth.language:Translate(text) or nil
    self:RefreshNotice()
end

--- Turns the internal-note mode on or off, tinting the box so a note is never sent by mistake.
---@realm client
---@param bNote boolean
function COMPOSER:SetNote(bNote)
    self.bNote = self.bNotes and bNote == true

    local draft = tickets:GetDraft(self.draftKey)
    draft.bNote = self.bNote

    self.area:SetPlaceholderText(self.bNote and marauth.language:Get("admin.panel.tickets.composer.note.placeholder") or ( self.placeholder or marauth.language:Get("admin.panel.tickets.composer.placeholder") ))
    self.send:SetWide(0)
    self.send:SetAction(self.bBusy and marauth.language:Get("admin.panel.tickets.composer.sending") or ( self.bNote and marauth.language:Get("admin.panel.tickets.composer.addnote") or self.submitLabel ), self.bNote and MARAUTH_COLOR_WARNING or nil)
    self:RefreshNotice()
end

--- Locks the box with a reason, for a desk that is unreachable or a player who may not write.
---@realm client
---@param bLocked boolean
---@param reason? string
function COMPOSER:SetLocked(bLocked, reason)
    self.bLocked = bLocked == true
    self.lockReason = reason

    self.area:SetEditable(!self.bLocked and !self.bBusy)
    self.send:SetLocked(self.bLocked or self.bBusy)
    self:RefreshNotice()
end

--- Keeps the draft current and clears a stale problem once the text changes.
---@realm client
function COMPOSER:OnTextChanged()
    local draft = tickets:GetDraft(self.draftKey)
    draft.text = self.area:GetValue() or ""

    if ( self.problem ) then
        self:SetProblem(nil)
    end
end

--- Sends on Ctrl+Enter and leaves every other key to the field.
---@realm client
---@param area Panel
---@param code number
---@return boolean|nil bHandled
function COMPOSER:OnAreaKey(area, code)
    if ( code == KEY_ENTER and ( input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL) ) ) then
        self:Submit()
        return true
    end

    if ( isfunction(TextBase.OnKeyCodeTyped) ) then
        return TextBase.OnKeyCodeTyped(area, code)
    end
end

--- Characters written so far.
---@realm client
---@return number count
function COMPOSER:GetLength()
    return tickets:TextLength(string.Trim(self.area:GetValue() or ""))
end

--- Sends the reply, keeping the text until the platform has it.
---@realm client
function COMPOSER:Submit()
    if ( self.bBusy or self.bLocked or !isfunction(self.onSubmit) ) then return end

    local text = string.Trim(self.area:GetValue() or "")
    local problem = tickets:ReplyProblem(text)
    if ( problem ) then
        return self:SetProblem(problem)
    end

    self:SetBusy(true)

    local draft = tickets:GetDraft(self.draftKey)
    self.onSubmit(text, self.bNote, draft.clientRef, function(bOk, message)
        if ( !IsValid(self) ) then return end

        self:Finish(bOk, message)
    end)
end

--- Marks the box as waiting on an answer.
---@realm client
---@param bBusy boolean
function COMPOSER:SetBusy(bBusy)
    self.bBusy = bBusy == true
    self.area:SetEditable(!self.bBusy and !self.bLocked)
    self.send:SetLocked(self.bBusy or self.bLocked)
    self.send:SetWide(0)
    self.send:SetAction(self.bBusy and marauth.language:Get("admin.panel.tickets.composer.sending") or ( self.bNote and marauth.language:Get("admin.panel.tickets.composer.addnote") or self.submitLabel ), self.bNote and MARAUTH_COLOR_WARNING or nil)
end

--- Takes the answer: an accepted reply empties the box and starts a fresh draft; a refused one keeps the text and says why.
---@realm client
---@param bOk boolean
---@param message? string
function COMPOSER:Finish(bOk, message)
    self:SetBusy(false)

    if ( !bOk ) then
        return self:SetProblem(isstring(message) and message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.panel.tickets.composer.failed"))
    end

    tickets:ClearDraft(self.draftKey)
    self.area:SetValue("")
    self:SetNote(false)
    self.noteToggle:SetValue(false, true)
    self:SetProblem(nil)
end

--- Puts the cursor in the box.
---@realm client
function COMPOSER:Focus()
    if ( self.bLocked ) then return end

    self.area:RequestFocus()
    self.area:SetCaretPos(#( self.area:GetValue() or "" ))
end

function COMPOSER:PerformLayout()
    local top = select(2, self:GetDockPadding())
    local _, areaTop, _, areaBottom = self.area:GetDockMargin()
    local _, noticeTop = self.notice:GetDockMargin()
    local noticeTall = self.notice:GetText() != "" and ( noticeTop + self.notice:GetTall() ) or 0

    self.notice:SetVisible(noticeTall > 0)

    local tall = math.ceil(top + areaTop + self.area:GetTall() + areaBottom + self.footer:GetTall() + noticeTall + ScreenScale(1))
    if ( self:GetTall() == tall ) then return end

    self:SetTall(tall)
    self:InvalidateParent()
end

--- Paints the footer's note label, the send hint and the character count.
---@realm client
---@param width number
---@param height number
function COMPOSER:PaintFooter(width, height)
    local x = 0
    if ( self.noteToggle:IsVisible() ) then
        x = self.noteToggle:GetWide() + ScreenScale(2)
        draw.SimpleText(self.spacedNote, "marauth.kit.meta", x, height / 2, self.bNote and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        x = x + kit.TextSize(self.spacedNote, "marauth.kit.meta") + ScreenScale(5)
    end

    local right = self.send:GetX() - ScreenScale(3)
    local length = self:GetLength()
    local counter = marauth.language:Get("admin.panel.tickets.composer.count", length, MARAUTH_TICKET_BODY_MAX)
    local counterColor = length > MARAUTH_TICKET_BODY_MAX and MARAUTH_COLOR_ERROR or ( length > MARAUTH_TICKET_BODY_MAX * 0.9 and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_WHITE_30 )

    draw.SimpleText(counter, "marauth.kit.small", right, height / 2, counterColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    right = right - kit.TextSize(counter, "marauth.kit.small") - ScreenScale(5)

    if ( right - x > kit.TextSize(self.spacedHint, "marauth.kit.meta") ) then
        draw.SimpleText(self.spacedHint, "marauth.kit.meta", right, height / 2, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

function COMPOSER:Think()
    self:PerformLayout()
end

function COMPOSER:Paint(width, height)
    kit.Rule(0, 0, width, self.bNote and ColorAlpha(MARAUTH_COLOR_WARNING, 90) or MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.admin.tickets.composer", COMPOSER, "EditablePanel")

---@class marauth.admin.tickets.thread : EditablePanel
--- One conversation, the same for a member in Help and for staff in Admin: what it is and where it stands at the top, the messages between, scrolling on their own, and the reply box held at the bottom. Staff also get its handling: who holds it, its status, and ways to reach whoever opened it.
---
--- A change from anywhere updates it in place. New messages rise in at the bottom while the rest stay put, and neither the half-written reply nor the scroll position is touched, so a busy ticket can be answered while it moves.
local THREAD = {}

function THREAD:Init()
    kit.KeepDockOrder(self)

    self.messagePanels = {}
    self.messageOrder = {}

    self.header = self:Add("marauth.admin.identity")
    self.header:Dock(TOP)
    self.header:DockMargin(0, ScreenScale(1), 0, ScreenScale(1))
    kit.Stamp(self, self.header)

    self.lead = self:Add("marauth.kit.text")
    self.lead:Dock(TOP)
    self.lead:DockMargin(0, 0, 0, ScreenScale(2))
    self.lead:SetFont("marauth.kit.small")
    self.lead:SetTextColor(MARAUTH_COLOR_WHITE_50)
    kit.Stamp(self, self.lead)
end

--- Opens a ticket in this view. `host` is the page the view sits in, whose visible height it fills so the reply box stays on screen.
---@realm client
---@param view string
---@param ticketID string
---@param host Panel
function THREAD:Setup(view, ticketID, host)
    self.view = view
    self.ticketID = ticketID
    self.host = host
    self.bStaff = view == MARAUTH_TICKET_VIEW_STAFF

    if ( self.bStaff ) then
        self:BuildStaffControls()
    end

    self.composer = self:Add("marauth.admin.tickets.composer")
    self.composer:Dock(BOTTOM)

    self.conversation = self:Add("marauth.kit.scroll")
    self.conversation:Dock(FILL)
    self.conversation:DockMargin(0, ScreenScale(1), 0, 0)

    self.composer:Setup({
        draftKey = view .. ":" .. ticketID,
        bNotes = self.bStaff,
        submitLabel = marauth.language:Get("admin.panel.tickets.composer.reply"),
        noteGuidance = marauth.language:Get("admin.panel.tickets.composer.note.guidance"),
        placeholder = self.bStaff and marauth.language:Get("admin.panel.tickets.composer.member") or marauth.language:Get("admin.panel.tickets.composer.staff"),
        onSubmit = function(text, bNote, clientRef, finish)
            tickets:Reply(self.ticketID, text, bNote, self.view, clientRef, function(bOk, message)
                finish(bOk, message)
            end)
        end,
    })

    tickets:OpenThread(ticketID, view, self)
    self:Sync()
end

--- The ticket's current summary, from the store its view keeps, or from the conversation when the store does not have it yet.
---@realm client
---@return table|nil summary
function THREAD:GetSummary()
    local stored = tickets:GetStore(self.view).byID[self.ticketID]
    if ( stored ) then return stored end

    local thread = tickets.thread
    if ( thread and thread.ticketID == self.ticketID ) then
        return thread.ticket
    end
end

--- Brings the whole view up to date from the stores.
---@realm client
function THREAD:Sync()
    self:SetSummary(self:GetSummary())

    local thread = tickets.thread
    if ( thread and thread.ticketID == self.ticketID and thread.view == self.view ) then
        self:SetConversation(thread)
    end
end

--- The status tag's accent: the warning colour while a ticket waits on whoever is looking at it, the plain one otherwise.
---@realm client
---@param summary table
---@return Color accent
function THREAD:GetStatusAccent(summary)
    if ( summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then return MARAUTH_COLOR_WHITE_40 end

    local bWaitingOnViewer = self.bStaff and summary.status == MARAUTH_TICKET_STATUS_OPEN or ( !self.bStaff and summary.status == MARAUTH_TICKET_STATUS_PENDING )

    return bWaitingOnViewer and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_WHITE_70
end

--- The requester's player on this server, when they are on it.
---@realm client
---@param summary table
---@return Player|nil client
local function onlineHere(summary)
    if ( !marauth.util:IsSteamID64(summary.openedById) ) then return nil end

    local client = player.GetBySteamID64(summary.openedById)

    return IsValid(client) and client or nil
end

--- The line under the header: for a member, what happens next; for staff, who opened it, where they are, and who holds it.
---@realm client
---@param summary table
---@return string lead
function THREAD:DescribeLead(summary)
    if ( !self.bStaff ) then
        local lead = marauth.language:Translate(tickets.memberFootnotes[summary.status]) or ""
        if ( isstring(summary.assignedToName) and summary.status != MARAUTH_TICKET_STATUS_CLOSED ) then
            lead = marauth.language:Get("admin.panel.tickets.lead.handling", lead, summary.assignedToName)
        end

        return lead
    end

    local opener = tostring(summary.openedByName)
    local requester = onlineHere(summary)
    local presence = requester and marauth.language:Get("admin.panel.tickets.lead.online", opener, requester:GetName()) or marauth.language:Get("admin.panel.tickets.lead.offline", opener)

    local holder = marauth.language:Get("admin.panel.tickets.lead.nobody")
    if ( isstring(summary.assignedToId) ) then
        holder = summary.assignedToId == tickets:GetLocalID() and marauth.language:Get("admin.panel.tickets.lead.youhold") or marauth.language:Get("admin.panel.tickets.lead.heldby", tostring(summary.assignedToName))
    end

    if ( tickets.desk.access == "view" ) then
        return marauth.language:Get("admin.panel.tickets.lead.staff.view", presence, holder, marauth.language:Get("admin.panel.tickets.lead.view"))
    end

    return marauth.language:Get("admin.panel.tickets.lead.staff", presence, holder)
end

--- Rewrites the header, the lead and, for staff, the handling controls.
---@realm client
---@param summary? table
function THREAD:SetSummary(summary)
    if ( !istable(summary) ) then
        self.header:SetInfo(marauth.language:Get("admin.panel.tickets.loading.title"), marauth.language:Get("admin.panel.tickets.header.loading"))
        self.lead:SetText("")
        return
    end

    self.summary = summary

    local subtitle = marauth.language:Get(summary.origin == "game" and "admin.panel.tickets.header.subtitle.game" or "admin.panel.tickets.header.subtitle", summary.ref, tickets:GetCategoryName(summary.category), kit.RelativeTime(tickets:ToSeconds(summary.createdAt)))

    local headerKey = summary.subject .. "|" .. subtitle
    if ( headerKey != self.headerKey ) then
        self.headerKey = headerKey
        self.header:SetInfo(summary.subject, subtitle, self.bStaff and summary.openedById or nil)
    end

    self.header:SetTag(tickets:GetStatusLabel(summary.status, self.view), self:GetStatusAccent(summary))
    self.lead:SetText(self:DescribeLead(summary))

    self.composer:SetSubmitLabel(( !self.bStaff and summary.status == MARAUTH_TICKET_STATUS_CLOSED ) and marauth.language:Get("admin.panel.tickets.composer.reopen") or marauth.language:Get("admin.panel.tickets.composer.reply"))
    self.composer:SetGuidance(self.bStaff and marauth.language:Get("admin.panel.tickets.guidance.staff") or marauth.language:Get("admin.panel.tickets.guidance.member"))
    self:RefreshLock()

    if ( self.bStaff ) then
        self:RefreshStaffControls()
    end
end

--- Locks the reply box while the desk is unreachable, the conversation is gone, or the player may not write here.
---@realm client
function THREAD:RefreshLock()
    local thread = tickets.thread
    local bGone = thread and thread.ticketID == self.ticketID and thread.bGone

    if ( bGone ) then
        return self.composer:SetLocked(true, marauth.language:Get("admin.panel.tickets.lock.gone"))
    end

    if ( !tickets.bAvailable ) then
        return self.composer:SetLocked(true, marauth.language:Get("admin.panel.tickets.form.unreachable"))
    end

    if ( self.bStaff and tickets.desk.access == "view" ) then
        return self.composer:SetLocked(true, marauth.language:Get("admin.panel.tickets.lock.view"))
    end

    self.composer:SetLocked(false)
end

--- Fills the conversation from the platform's copy: on first fill it lands at the newest message, and afterwards new messages are added at the bottom with their reveal while the rest stay as they are.
---@realm client
---@param thread table
function THREAD:SetConversation(thread)
    local canvas = self.conversation

    if ( thread.problem and !istable(thread.messages) ) then
        return self:ShowConversationNote(marauth.language:Get("admin.panel.tickets.unavailable.title"), marauth.language:Translate(thread.problem))
    end

    if ( !istable(thread.messages) ) then
        return self:ShowConversationNote(marauth.language:Get("admin.panel.tickets.loading.title"), marauth.language:Get("admin.panel.tickets.conversation.loading"))
    end

    if ( IsValid(self.conversationNote) ) then
        self.conversationNote:Remove()
        self.conversationNote = nil
    end

    local messages = thread.messages
    local bAppendOnly = #messages >= #self.messageOrder
    for i = 1, #self.messageOrder do
        if ( !messages[i] or messages[i].id != self.messageOrder[i] ) then
            bAppendOnly = false
            break
        end
    end

    local bFirst = #self.messageOrder == 0
    if ( !bAppendOnly ) then
        for _, panel in pairs(self.messagePanels) do
            if ( IsValid(panel) ) then panel:Remove() end
        end

        self.messagePanels = {}
        self.messageOrder = {}
        bFirst = true
    end

    self:SetOmitted(tonumber(thread.omitted) or 0)

    local bPinned = self:IsPinnedToBottom()
    local localID = tickets:GetLocalID()
    local bAdded = false

    kit.ResetCounters(canvas)

    for i = #self.messageOrder + 1, #messages do
        local message = messages[i]

        local panel = canvas:Add("marauth.admin.tickets.message")
        panel:Dock(TOP)
        panel:SetMessage(message, localID)

        if ( bFirst ) then
            panel.bKitRevealed = true
        else
            kit.Stamp(canvas, panel)
        end

        self.messagePanels[message.id] = panel
        self.messageOrder[#self.messageOrder + 1] = message.id
        bAdded = true
    end

    if ( #messages == 0 ) then
        self:ShowConversationNote(marauth.language:Get("admin.panel.tickets.conversation.none.title"), marauth.language:Get("admin.panel.tickets.conversation.none.body"))
    end

    if ( bFirst ) then
        self.endFrames = END_FRAMES
        self.bGlideToEnd = false
    elseif ( bAdded and bPinned ) then
        self.endFrames = END_FRAMES
        self.bGlideToEnd = true
    end
end

--- Says, above the first message, that older ones were left out of the in-game copy.
---@realm client
---@param omitted number
function THREAD:SetOmitted(omitted)
    if ( omitted <= 0 ) then
        if ( IsValid(self.omittedNote) ) then
            self.omittedNote:Remove()
            self.omittedNote = nil
        end

        return
    end

    if ( !IsValid(self.omittedNote) ) then
        self.omittedNote = self.conversation:Add("marauth.kit.text")
        self.omittedNote:Dock(TOP)
        self.omittedNote:DockMargin(0, 0, 0, ScreenScale(3))
        self.omittedNote:SetFont("marauth.kit.small")
        self.omittedNote:SetTextColor(MARAUTH_COLOR_WHITE_40)
        self.omittedNote:SetZPos(-1)
    end

    self.omittedNote:SetText(marauth.language:GetPlural("admin.panel.tickets.omitted", omitted))
end

--- Replaces the conversation with one centred note, for a conversation still loading or no longer available.
---@realm client
---@param title string
---@param body string
function THREAD:ShowConversationNote(title, body)
    for _, panel in pairs(self.messagePanels) do
        if ( IsValid(panel) ) then panel:Remove() end
    end

    self.messagePanels = {}
    self.messageOrder = {}

    if ( !IsValid(self.conversationNote) ) then
        self.conversationNote = kit.Empty(self.conversation, title, body)
    else
        self.conversationNote:SetInfo(title, body)
    end
end

--- Whether the conversation is scrolled to the end, so a new message should keep it there.
---@realm client
---@return boolean bPinned
function THREAD:IsPinnedToBottom()
    local bar = self.conversation:GetVBar()
    if ( !bar.Enabled ) then return true end

    return bar.CanvasSize - self.conversation:GetScrollY() <= PIN_DISTANCE
end

--- Builds the staff handling controls once; `RefreshStaffControls` keeps them current.
---@realm client
function THREAD:BuildStaffControls()
    self.handling = kit.Actions(self)
    self.handling:DockMargin(0, 0, 0, ScreenScale(2))

    self.statusRow = kit.ChoiceRow(self, marauth.admin:TranslateChoices({
        { id = MARAUTH_TICKET_STATUS_OPEN, name = "@admin.panel.tickets.status.open.name", description = "@admin.panel.tickets.status.open.description" },
        { id = MARAUTH_TICKET_STATUS_PENDING, name = "@admin.panel.tickets.status.pending.name", description = "@admin.panel.tickets.status.pending.description" },
        { id = MARAUTH_TICKET_STATUS_CLOSED, name = "@admin.panel.tickets.status.closed.name", description = "@admin.panel.tickets.status.closed.description" },
    }), {
        getSelected = function()
            return self.pendingStatus or ( self.summary and self.summary.status )
        end,
        setSelected = function(status)
            self:ChangeStatus(status)
        end,
    })

    self.statusRow:DockMargin(0, 0, 0, ScreenScale(1))

    self.feedback = self:Add("marauth.kit.text")
    self.feedback:Dock(TOP)
    self.feedback:SetFont("marauth.kit.small")
    self.feedback:SetTextColor(MARAUTH_COLOR_WHITE_40)
    self.feedback:SetText("")
end

--- Shows the outcome of a handling action under the controls for a few seconds.
---@realm client
---@param text string
---@param bProblem boolean
function THREAD:Flash(text, bProblem)
    if ( !IsValid(self.feedback) ) then return end

    self.feedback:SetTextColor(bProblem and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE_50)
    self.feedback:SetText(marauth.language:Translate(text))
    self.feedbackUntil = RealTime() + ( bProblem and 8 or 4 )
end

--- Sends a status change, showing it at once while the platform confirms.
---@realm client
---@param status string
function THREAD:ChangeStatus(status)
    if ( !self.summary or status == self.summary.status or self.pendingStatus ) then return end

    if ( tickets.desk.access != "manage" ) then
        return self:Flash(marauth.language:Get("admin.panel.tickets.flash.noaccess"), true)
    end

    self.pendingStatus = status

    tickets:SetStatus(self.ticketID, status, function(bOk, message)
        if ( !IsValid(self) ) then return end

        self.pendingStatus = nil

        if ( !bOk ) then
            self:Flash(message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.panel.tickets.change.failed"), true)
        end
    end)
end

--- Gives the ticket to someone, or releases it with an empty target, and reports how it went.
---@realm client
---@param target string
---@param success string What to say when it works.
function THREAD:ChangeHolder(target, success)
    tickets:Assign(self.ticketID, target, function(bOk, message)
        if ( !IsValid(self) ) then return end

        self:Flash(bOk and success or ( message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.panel.tickets.change.failed") ), !bOk)
    end)
end

--- Moves the ticket to another team, and reports how it went.
---@realm client
---@param category string
---@param success string What to say when it works.
function THREAD:ChangeTeam(category, success)
    tickets:Move(self.ticketID, category, function(bOk, message, data)
        if ( bOk and !istable(data.ticket) ) then
            tickets:RequestDesk()
        end

        if ( !IsValid(self) ) then return end

        self:Flash(bOk and success or ( message != "" and marauth.language:Translate(message) or marauth.language:Get("admin.panel.tickets.change.failed") ), !bOk)
    end)
end

--- Runs a framework command on the requester, if the local player may run it.
---@realm client
---@param name string Command name.
---@param summary table
function THREAD:RunCommand(name, summary)
    marauth.command:Send("/" .. name .. " " .. summary.openedById)
end

--- Whether the local player may run a framework command, by the same check the server makes.
---@realm client
---@param name string
---@return boolean bAllowed
local function canRunCommand(name)
    local def = istable(marauth.command) and istable(marauth.command.registry) and marauth.command.registry[name]
    if ( !def ) then return false end

    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    return marauth.command:HasAccess(client, def) == true
end

--- Rebuilds the handling actions for who holds the ticket now, what the local player may do about it, and whether the requester is here to be reached.
---@realm client
function THREAD:RefreshStaffControls()
    local summary = self.summary
    if ( !summary or !IsValid(self.handling) ) then return end

    local me = tickets:GetLocalID()
    local requester = onlineHere(summary)
    local bManage = tickets.desk.access == "manage"
    local key = table.concat({ tostring(summary.assignedToId), tostring(bManage), tostring(tickets.desk.canAssignOthers), tostring(requester != nil), tostring(tickets:HasWebsite()), tostring(#tickets.desk.moveTargets) }, "|")

    if ( self.handlingKey == key ) then return end

    self.handlingKey = key

    self.handling:Clear()

    if ( bManage ) then
        if ( summary.assignedToId == nil ) then
            kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.handling.claim"), function()
                self:ChangeHolder(me, marauth.language:Get("admin.panel.tickets.handling.claim.done"))
            end, { tip = marauth.language:Get("admin.panel.tickets.handling.claim"), tipBody = marauth.language:Get("admin.panel.tickets.handling.claim.body") })
        elseif ( summary.assignedToId == me ) then
            kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.handling.release"), function()
                self:ChangeHolder("", marauth.language:Get("admin.panel.tickets.handling.release.done"))
            end, { tip = marauth.language:Get("admin.panel.tickets.handling.release"), tipBody = marauth.language:Get("admin.panel.tickets.handling.release.body") })
        elseif ( tickets.desk.canAssignOthers ) then
            kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.handling.takeover"), function()
                self:ChangeHolder(me, marauth.language:Get("admin.panel.tickets.handling.takeover.done"))
            end, { tip = marauth.language:Get("admin.panel.tickets.handling.takeover"), tipBody = marauth.language:Get("admin.panel.tickets.handling.takeover.body", tostring(summary.assignedToName)) })
        end

        if ( tickets.desk.canAssignOthers and #tickets.desk.handlers > 0 ) then
            kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.handover.title"), function()
                self:OpenHandOver()
            end, { tip = marauth.language:Get("admin.panel.tickets.handover.title"), tipBody = marauth.language:Get("admin.panel.tickets.handover.body") })
        end

        if ( #tickets.desk.moveTargets > 0 ) then
            kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.moveteam.title"), function()
                self:OpenMoveTeam()
            end, { tip = marauth.language:Get("admin.panel.tickets.moveteam.title"), tipBody = marauth.language:Get("admin.panel.tickets.moveteam.body") })
        end
    end

    if ( requester and canRunCommand("goto") ) then
        kit.Action(self.handling, marauth.language:Get("admin.panel.moderation.tool.goto"), function()
            self:RunCommand("goto", summary)
        end, { tip = marauth.language:Get("admin.panel.moderation.tool.goto"), tipBody = marauth.language:Get("admin.panel.tickets.goto.body", requester:Nick()) })
    end

    if ( requester and canRunCommand("bring") ) then
        kit.Action(self.handling, marauth.language:Get("admin.panel.moderation.tool.bring"), function()
            self:RunCommand("bring", summary)
        end, { tip = marauth.language:Get("admin.panel.moderation.tool.bring"), tipBody = marauth.language:Get("admin.panel.tickets.bring.body", requester:Nick()) })
    end

    if ( tickets:HasWebsite() ) then
        kit.Action(self.handling, marauth.language:Get("admin.panel.tickets.action.website"), function()
            tickets:OpenOnWebsite(self.ticketID)
        end, { tip = marauth.language:Get("admin.panel.tickets.action.website"), tipBody = marauth.language:Get("admin.panel.tickets.handling.website.body") })
    end

    self.handling:SetVisible(#self.handling:GetChildren() > 0)
    self.handling:InvalidateLayout(true)
    self:InvalidateLayout()
end

--- Raises the picker an administrator hands a ticket over with.
---@realm client
function THREAD:OpenHandOver()
    local handlers = tickets.desk.handlers
    local modal = kit.Modal(marauth.language:Get("admin.panel.tickets.handover.title"), ScreenScale(170), ScreenScale(48) + math.min(#handlers, 8) * ScreenScale(12))

    local body = modal:Add("marauth.kit.page")
    body:Dock(FILL)
    body:SetEdgePadding(0, 0)
    body:Body(marauth.language:Get("admin.panel.tickets.handover.pick"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    for i = 1, #handlers do
        local handler = handlers[i]
        if ( !istable(handler) or !marauth.util:IsSteamID64(handler.steamId) ) then continue end

        body:Row(tostring(handler.name or handler.steamId), nil, {
            bSelected = self.summary and self.summary.assignedToId == handler.steamId,
            onClick = function()
                modal:Close()
                self:ChangeHolder(handler.steamId, marauth.language:Get("admin.panel.tickets.handover.done", tostring(handler.name)))
            end,
        })
    end
end

--- Raises the picker a staff member moves the ticket to another team with.
---@realm client
function THREAD:OpenMoveTeam()
    local targets = tickets.desk.moveTargets
    local modal = kit.Modal(marauth.language:Get("admin.panel.tickets.moveteam.title"), ScreenScale(170), ScreenScale(48) + math.min(#targets, 8) * ScreenScale(12))

    local body = modal:Add("marauth.kit.page")
    body:Dock(FILL)
    body:SetEdgePadding(0, 0)
    body:Body(marauth.language:Get("admin.panel.tickets.moveteam.pick"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    for i = 1, #targets do
        local target = targets[i]
        if ( !istable(target) or !tickets:IsCategory(target.id) ) then continue end
        if ( self.summary and self.summary.category == target.id ) then continue end

        body:Row(marauth.language:Translate(tostring(target.name)), nil, {
            onClick = function()
                modal:Close()
                self:ChangeTeam(target.id, marauth.language:Get("admin.panel.tickets.move.done", tostring(target.name)))
            end,
        })
    end
end

--- Fits the view to the visible height of the page it sits in, and lands or glides the conversation to its end once it has been laid out.
---@realm client
function THREAD:Think()
    kit.ApplyReveal(self)

    local host = self.host
    if ( IsValid(host) ) then
        local _, y = self:GetPos()
        local tall = math.max(host:GetTall() - y, ScreenScale(110))

        if ( self:GetTall() != tall ) then
            self:SetTall(tall)
        end
    end

    if ( self.feedbackUntil and RealTime() > self.feedbackUntil and IsValid(self.feedback) ) then
        self.feedbackUntil = nil
        self.feedback:SetText("")
    end

    if ( ( self.endFrames or 0 ) > 0 and IsValid(self.conversation) ) then
        self.endFrames = self.endFrames - 1
        self.conversation:InvalidateLayout(true)

        local target = self.conversation:GetVBar().CanvasSize or 0
        if ( self.bGlideToEnd ) then
            self.conversation:GlideTo(target)
        else
            self.conversation:JumpTo(target)
        end
    end
end

--- Lets go of the conversation a tick later, and only if no other view has taken it over by then: a split folding or unfolding rebuilds this view for the same ticket, and closing straight away would cut the new view off from its live updates.
---@realm client
function THREAD:OnRemove()
    if ( !isstring(self.ticketID) ) then return end

    local ticketID = self.ticketID

    timer.Simple(0, function()
        tickets:CloseThread(ticketID, self)
    end)
end

function THREAD:Paint(width, height)
end

vgui.Register("marauth.admin.tickets.thread", THREAD, "EditablePanel")
