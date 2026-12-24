--- Every dialog the access section raises: the single add, the batch paste, one entry's full record, the explainer, and the confirmations that stand in front of the destructive actions.
---@realm client

local access = marauth.admin.access
local kit = marauth.kit

--- Offered as chips beside the duration field so the common windows never have to be typed. Ids are what `ParseDuration` reads.
local DURATIONS = {
    { id = "0",   name = "@admin.panel.access.duration.forever.name",  description = "@admin.panel.access.duration.forever.description" },
    { id = "1d",  name = "@admin.panel.access.duration.1d.name",       description = "@admin.panel.access.duration.1d.description" },
    { id = "7d",  name = "@admin.panel.access.duration.7d.name",       description = "@admin.panel.access.duration.7d.description" },
    { id = "30d", name = "@admin.panel.access.duration.30d.name",      description = "@admin.panel.access.duration.30d.description" },
}

local KINDS = {
    { id = MARAUTH_ACCESS_TYPE_ALLOW, name = "@admin.panel.access.state.allow", color = MARAUTH_COLOR_SUCCESS, description = "@admin.panel.access.kind.allow.description" },
    { id = MARAUTH_ACCESS_TYPE_DENY,  name = "@admin.panel.access.state.deny",  color = MARAUTH_COLOR_ERROR,   description = "@admin.panel.access.kind.deny.description" },
}

--- Phrase keys for what to say about a cell the parser could not read, keyed by the reason it gave.
local REJECTIONS = {
    [MARAUTH_ACCESS_INPUT_VANITY]     = "admin.panel.access.rejection.vanity",
    [MARAUTH_ACCESS_INPUT_UNREADABLE] = "admin.panel.access.rejection.unreadable",
}

--- Expresses what is left of an entry's deadline as text `ParseDuration` can read back, so reopening an entry to edit it does not quietly turn a timed pass into a permanent one. Rounded up into a single unit, because the field only speaks one.
---@realm client
---@param entry table Roster entry.
---@return string duration
local function remainingDuration(entry)
    local remaining = ( tonumber(entry.expires) or 0 ) - os.time()
    if ( remaining <= 0 ) then return "0" end

    if ( remaining >= 86400 ) then return math.ceil(remaining / 86400) .. "d" end
    if ( remaining >= 3600 ) then return math.ceil(remaining / 3600) .. "h" end

    return math.max(1, math.ceil(remaining / 60)) .. "m"
end

--- Keeps a boxed action's label in step with a value that changes while the dialog is open, without rebuilding the label every frame.
---@realm client
---@param button Panel A `marauth.kit.action`.
---@param resolve fun(): string, Color Returns the label and its accent.
local function liveAction(button, resolve)
    local shown = nil

    button.Think = function(this)
        local label, accent = resolve()
        if ( label == shown ) then return end

        shown = label
        this:SetAction(label, accent)
    end

    button:Think()
end

--- Docks a duration field with its preset chips. Both edit the same value, so a preset can be picked and then adjusted by hand.
---@realm client
---@param parent Panel
---@param initial string Starting duration text.
---@return function getDuration Reads the current duration text.
local function durationField(parent, initial)
    local duration = initial

    local entry = kit.Field(parent, marauth.language:Get("admin.panel.access.field.duration"), marauth.language:Get("admin.panel.access.field.duration.placeholder"), marauth.language:Get("admin.panel.access.field.duration.tip"))
    entry:SetUpdateOnType(true)
    entry:SetValue(initial)
    entry:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))

    local chips = kit.ChoiceRow(parent, marauth.admin:TranslateChoices(DURATIONS), {
        getSelected = function() return duration end,
        setSelected = function(id)
            duration = id
            entry:SetValue(id)
        end,
    })

    chips:DockMargin(0, 0, 0, ScreenScale(5))

    entry.OnValueChange = function(this)
        duration = string.Trim(this:GetValue() or "")
    end

    return function() return duration end
end

--- Docks the kind picker under its caption.
---@realm client
---@param parent Panel
---@param initial string One of the `MARAUTH_ACCESS_TYPE_*` constants.
---@return function getKind Reads the selected kind.
local function kindField(parent, initial)
    local kind = initial

    kit.Caption(parent, marauth.language:Get("admin.panel.access.detail.kind"))

    local chips = kit.ChoiceRow(parent, marauth.admin:TranslateChoices(KINDS), {
        getSelected = function() return kind end,
        setSelected = function(id) kind = id end,
    })

    chips:DockMargin(0, ScreenScale(1), 0, ScreenScale(5))

    return function() return kind end
end

--- Docks a dialog's confirming action along its bottom edge, filled at rest.
---@realm client
---@param modal Panel
---@return Panel button
local function confirmAction(modal)
    local confirm = kit.Action(modal, marauth.language:Get("admin.panel.confirm"), nil, { bPrimary = true })
    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    return confirm
end

--- Raises the dialog that adds or replaces one entry. The account field takes any spelling of an id and converts as you type, so a STEAM_0 id copied out of a console log or a profile link pasted out of a browser both work without anyone converting them first.
---@realm client
---@param prefill? table Existing entry to start from, when the dialog was opened to edit one.
function access:OpenAddDialog(prefill)
    prefill = istable(prefill) and prefill or {}
    if ( self:IsPlaytesterEntry(prefill) ) then return self:OpenEntryDialog(prefill) end

    local modal = kit.Modal(marauth.language:Get(prefill.steamID64 and "admin.panel.access.dialog.edit" or "admin.panel.access.dialog.add"), ScreenScale(200), ScreenScale(196))

    local resolved = prefill.steamID64
    local idleHint = marauth.language:Get("admin.panel.access.hint.idle")

    kit.Caption(modal, marauth.language:Get("admin.panel.access.field.account"))

    local steamEntry = modal:Add("DTextEntry")
    steamEntry:Dock(TOP)
    steamEntry:DockMargin(0, ScreenScale(1), 0, 0)
    steamEntry:SetTall(ScreenScale(11))
    steamEntry:SetUpdateOnType(true)
    kit.StyleEntry(steamEntry, "76561198000000000")
    kit.Tip(steamEntry, marauth.language:Get("admin.panel.access.field.account"), marauth.language:Get("admin.panel.access.field.account.tip"))

    local status = kit.Body(modal, idleHint, MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
    status:DockMargin(0, ScreenScale(1.5), 0, ScreenScale(5))

    local getDuration = durationField(modal, prefill.steamID64 and remainingDuration(prefill) or "0")
    local reasonEntry = kit.Field(modal, marauth.language:Get("admin.panel.access.field.reason"), marauth.language:Get("admin.panel.access.field.reason.placeholder"), marauth.language:Get("admin.panel.access.field.reason.tip"))
    local getKind = kindField(modal, prefill.type or MARAUTH_ACCESS_TYPE_ALLOW)

    if ( isstring(prefill.reason) ) then
        reasonEntry:SetValue(prefill.reason)
    end

    --- Shows what the account field currently reads as.
    ---@realm client
    ---@param text string
    ---@param color Color
    local function setHint(text, color)
        status:SetText(text)
        status:SetTextColor(color)
    end

    local confirm = confirmAction(modal)
    confirm:SetCallback(function()
        if ( !resolved ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.access.enter.first", idleHint), 6, MARAUTH_TYPE_ERROR)
            return
        end

        local entryType = getKind()
        local duration = getDuration()

        net.Start("marauth.access.add")
            net.WriteString(resolved)
            net.WriteString(entryType)
            net.WriteString(duration)
            net.WriteString(string.Trim(reasonEntry:GetValue() or ""))
        net.SendToServer()

        modal:Close()
    end)

    liveAction(confirm, function()
        local bDeny = getKind() == MARAUTH_ACCESS_TYPE_DENY

        return marauth.language:Get(bDeny and "admin.panel.access.confirm.block" or "admin.panel.access.confirm.grant"), bDeny and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_SUCCESS
    end)

    --- Re-reads the account field, converting whatever spelling was typed and reporting what it became.
    ---@realm client
    local function refresh()
        local text = string.Trim(steamEntry:GetValue() or "")

        if ( text == "" ) then
            resolved = nil
            setHint(idleHint, MARAUTH_COLOR_WHITE_30)
            return
        end

        local steamID64, reason = access:NormalizeInput(text)
        if ( !steamID64 ) then
            resolved = nil

            local found = access:ParseIdList(text)
            if ( #found > 1 ) then
                setHint(marauth.language:GetPlural("admin.panel.access.hint.many", #found), MARAUTH_COLOR_ERROR)
            elseif ( reason == MARAUTH_ACCESS_INPUT_VANITY ) then
                setHint(marauth.language:Get("admin.panel.access.hint.vanity"), MARAUTH_COLOR_ERROR)
            else
                setHint(marauth.language:Get("admin.panel.access.hint.unreadable"), MARAUTH_COLOR_ERROR)
            end

            return
        end

        resolved = steamID64
        setHint(marauth.language:Get("admin.panel.access.hint.resolved", steamID64), MARAUTH_COLOR_SUCCESS)

        access:ResolveName(steamID64, function(name)
            if ( !IsValid(modal) or resolved != steamID64 ) then return end

            setHint(marauth.language:Get("admin.panel.pair", marauth.language:Get("admin.panel.access.hint.resolved", steamID64), name), MARAUTH_COLOR_SUCCESS)
        end)
    end

    steamEntry.OnValueChange = refresh

    steamEntry.OnEnter = function()
        confirm:DoClick()
    end

    if ( prefill.steamID64 ) then
        steamEntry:SetValue(prefill.steamID64)
        refresh()
    end

    steamEntry:RequestFocus()
end

---@class marauth.admin.access.summary : Panel
--- The batch dialog's count line: how many accounts the paste reads as, in the colour of whether that can be sent, and how many cells were skipped.
local SUMMARY = {}

function SUMMARY:Init()
    self:SetTall(ScreenScale(9))
    self:SetMouseInputEnabled(false)
    self:SetInfo(0, 0)
end

--- Binds the counts, letterspacing the label here rather than every frame.
---@realm client
---@param count number Accounts read.
---@param skipped number Cells that could not be read.
function SUMMARY:SetInfo(count, skipped)
    self.label = kit.Spaced(marauth.language:GetPlural("admin.panel.access.batch.count", count))
    self.accent = count > 0 and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE_30

    if ( count > MARAUTH_ACCESS_BATCH_MAX ) then
        self.accent = MARAUTH_COLOR_ERROR
    end

    self.skipped = skipped > 0 and marauth.language:GetPlural("admin.panel.access.batch.skipped", skipped) or nil
end

function SUMMARY:Think()
    kit.ApplyReveal(self)
end

function SUMMARY:Paint(width, height)
    draw.SimpleText(self.label or "", "marauth.kit.section", 0, height / 2, self.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( !self.skipped ) then return end

    draw.SimpleText(self.skipped, "marauth.kit.small", width, height / 2, MARAUTH_COLOR_WARNING, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.access.summary", SUMMARY, "Panel")

--- Raises the batch dialog: a paste box that takes a whole spreadsheet column at once. Everything it cannot read is listed back with a reason rather than dropped, because a silently skipped line is somebody who never got their invite.
---@realm client
function access:OpenBatchDialog()
    local modal = kit.Modal(marauth.language:Get("admin.panel.access.dialog.batch"), ScreenScale(230), ScreenScale(250))

    local ids, rejected = {}, {}

    kit.Body(modal, marauth.language:Get("admin.panel.access.batch.hint", MARAUTH_ACCESS_BATCH_MAX), MARAUTH_COLOR_WHITE_50)

    local paste = modal:Add("DTextEntry")
    paste:Dock(TOP)
    paste:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    paste:SetTall(ScreenScale(56))
    paste:SetMultiline(true)
    paste:SetVerticalScrollbarEnabled(true)
    paste:SetUpdateOnType(true)
    kit.StyleEntry(paste)

    local summary = modal:Add("marauth.admin.access.summary")
    summary:Dock(TOP)
    summary:DockMargin(0, 0, 0, ScreenScale(4))
    kit.Stamp(modal, summary)

    local confirm = confirmAction(modal)

    local getKind = kindField(modal, MARAUTH_ACCESS_TYPE_ALLOW)
    local getDuration = durationField(modal, "0")
    local reasonEntry = kit.Field(modal, marauth.language:Get("admin.panel.access.field.reason"), marauth.language:Get("admin.panel.access.field.reason.placeholder"), marauth.language:Get("admin.panel.access.batch.reason.tip"))

    local skipped = modal:Add("marauth.kit.page")
    skipped:Dock(FILL)
    skipped:SetEdgePadding(0, 0)

    confirm:SetCallback(function()
        if ( #ids == 0 ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.access.batch.none"), 6, MARAUTH_TYPE_ERROR)
            return
        end

        if ( #ids > MARAUTH_ACCESS_BATCH_MAX ) then
            marauth.notifications:Add(marauth.language:GetPlural("admin.panel.access.batch.split", #ids, MARAUTH_ACCESS_BATCH_MAX), 6, MARAUTH_TYPE_ERROR)
            return
        end

        local entryType = getKind()
        local duration = getDuration()

        net.Start("marauth.access.addBatch")
            net.WriteUInt(#ids, 16)
            for i = 1, #ids do
                net.WriteString(ids[i])
            end
            net.WriteString(entryType)
            net.WriteString(duration)
            net.WriteString(string.Trim(reasonEntry:GetValue() or ""))
        net.SendToServer()

        modal:Close()
    end)

    liveAction(confirm, function()
        local bDeny = getKind() == MARAUTH_ACCESS_TYPE_DENY

        return marauth.language:GetPlural(bDeny and "admin.panel.access.batch.block" or "admin.panel.access.batch.grant", #ids), bDeny and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_SUCCESS
    end)

    --- Re-reads the paste box and rebuilds both the count and the list of cells that were dropped.
    ---@realm client
    local function refresh()
        ids, rejected = access:ParseIdList(paste:GetValue() or "")
        summary:SetInfo(#ids, #rejected)

        skipped:Reset(true)

        for i = 1, #rejected do
            local line = skipped:Body(marauth.language:Get("admin.panel.access.batch.rejected", string.sub(rejected[i].text, 1, 60), marauth.language:Get(REJECTIONS[rejected[i].reason] or "admin.panel.access.rejection.other")), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
            line:DockMargin(0, 0, 0, ScreenScale(1))
            line.fRevealStart = nil
        end
    end

    paste.OnValueChange = refresh

    refresh()
    paste:RequestFocus()
end

--- Raises the full record for one entry in a dialog. The Access section shows the same record beside the roster; this is the way in from anywhere else, such as editing a pass the playtester whitelist manages.
---@realm client
---@param entry table Roster entry.
function access:OpenEntryDialog(entry)
    local modal = kit.Modal(marauth.language:Get("admin.panel.access.dialog.entry"), ScreenScale(200), ScreenScale(self:IsPlaytesterEntry(entry) and 196 or 176))

    local page = modal:Add("marauth.kit.page")
    page:Dock(FILL)
    page:SetEdgePadding(0, 0)

    self:BuildEntryDetail(page, entry, function()
        modal:Close()
    end)
end

--- Raises the explainer. The decision order below is the one `Evaluate` actually walks, and it is not guessable from the panel: staff bypass the roster entirely, a deny beats a pass, and a lapsed pass reports differently from never having been listed.
---@realm client
function access:OpenInfoDialog()
    local modal = kit.Modal(marauth.language:Get("admin.panel.access.dialog.info"), ScreenScale(210), ScreenScale(220))

    local body = modal:Add("marauth.kit.page")
    body:Dock(FILL)
    body:SetEdgePadding(0, ScreenScale(4))

    body:Section(marauth.language:Get("admin.panel.access.info.switch.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.switch.body"), MARAUTH_COLOR_WHITE_60)

    body:Section(marauth.language:Get("admin.panel.access.info.order.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.order.intro"), MARAUTH_COLOR_WHITE_60)
    body:Body(marauth.language:Get("admin.panel.access.info.order.body"), MARAUTH_COLOR_WHITE_50)

    body:Section(marauth.language:Get("admin.panel.access.info.passes.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.passes.body"), MARAUTH_COLOR_WHITE_60)

    body:Section(marauth.language:Get("admin.panel.access.info.bypass.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.bypass.body"), MARAUTH_COLOR_WHITE_60)
    body:Body(marauth.language:Get("admin.panel.access.info.bypass.detail"), MARAUTH_COLOR_WHITE_50)

    body:Section(marauth.language:Get("admin.panel.access.info.deadlines.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.deadlines.body"), MARAUTH_COLOR_WHITE_60)

    body:Section(marauth.language:Get("admin.panel.access.info.playtesters.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.playtesters.body"), MARAUTH_COLOR_WHITE_60)

    body:Section(marauth.language:Get("admin.panel.access.info.where.title"))
    body:Body(marauth.language:Get("admin.panel.access.info.where.body"), MARAUTH_COLOR_WHITE_60)
end

--- Confirms deleting an entry.
---@realm client
---@param entry table Roster entry.
function access:ConfirmRemove(entry)
    if ( self:IsPlaytesterEntry(entry) ) then
        marauth.notifications:Add(marauth.language:Get("admin.panel.access.playtester.manage"), 6, MARAUTH_TYPE_ERROR)
        return
    end

    local label = self:GetDisplayName(entry)
    local bDeny = entry.type == MARAUTH_ACCESS_TYPE_DENY

    kit.Confirm(marauth.language:Get("admin.panel.access.remove.title"), marauth.language:Get(bDeny and "admin.panel.access.remove.block" or "admin.panel.access.remove.pass", label), marauth.language:Get("admin.panel.access.action.remove"), MARAUTH_COLOR_ERROR, function()
        net.Start("marauth.access.remove")
            net.WriteString(entry.steamID64)
            net.WriteString(entry.type)
        net.SendToServer()
    end)
end

--- Confirms turning a pass into a block, or a block into a pass.
---@realm client
---@param entry table Roster entry.
function access:ConfirmFlip(entry)
    local label = self:GetDisplayName(entry)
    local bDeny = entry.type == MARAUTH_ACCESS_TYPE_DENY
    local wanted = bDeny and MARAUTH_ACCESS_TYPE_ALLOW or MARAUTH_ACCESS_TYPE_DENY

    kit.Confirm(marauth.language:Get(bDeny and "admin.panel.access.flip.allow.title" or "admin.panel.access.flip.block.title"), marauth.language:Get(bDeny and "admin.panel.access.flip.allow.confirm" or "admin.panel.access.flip.block.confirm", label), marauth.language:Get(bDeny and "admin.panel.access.state.allow" or "admin.panel.access.action.block"), bDeny and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR, function()
        local reason = self:IsPlaytesterEntry(entry) and "" or entry.reason

        net.Start("marauth.access.add")
            net.WriteString(entry.steamID64)
            net.WriteString(wanted)
            net.WriteString("0")
            net.WriteString(reason)
        net.SendToServer()
    end)
end

--- Confirms opening or closing the server.
---@realm client
---@param bEnforce boolean The state being switched to.
function access:ConfirmToggle(bEnforce)
    kit.Confirm(marauth.language:Get(bEnforce and "admin.panel.access.toggle.close.title" or "admin.panel.access.toggle.open.title"), marauth.language:Get(bEnforce and "admin.panel.access.toggle.close.confirm" or "admin.panel.access.toggle.open.confirm"), marauth.language:Get(bEnforce and "admin.panel.access.action.close" or "admin.panel.access.action.open"), bEnforce and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_SUCCESS, function()
        net.Start("marauth.access.toggle")
            net.WriteBool(bEnforce)
        net.SendToServer()
    end)
end
