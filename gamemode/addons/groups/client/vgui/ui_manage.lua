--- Group management with a persistent identity header, permission-aware subtabs, and one focused page at a time.
---@class marauth.groups.manage : EditablePanel
local PANEL = {}

local ui = marauth.groups.ui

--- Docks a boxed-invert action sized to its own label, the action-bar and section-footer button shape.
---@realm client
---@param parent Panel
---@param text string
---@param accent Color
---@param callback function
---@return Panel
local function barAction(parent, text, accent, callback)
    surface.SetFont("marauth.groups.section")
    local textWidth = surface.GetTextSize(ui.Spaced(text))

    local button = parent:Add("marauth.groups.action")
    button:Dock(LEFT)
    button:DockMargin(0, 0, ScreenScale(2), 0)
    button:SetWide(textWidth + ScreenScale(12))
    button:SetAction(text, accent)
    button:SetCallback(callback)

    return button
end

--- Docks a right-aligned inline action inside a list row.
---@realm client
---@param parent Panel
---@param text string
---@param wide number
---@param accent Color
---@param callback function
---@return Panel
local function rowAction(parent, text, wide, accent, callback)
    local button = parent:Add("marauth.groups.inline")
    button:Dock(RIGHT)
    button:DockMargin(ScreenScale(2), ScreenScale(2), 0, ScreenScale(2))
    button:SetWide(wide)
    button:SetAction(text, accent)
    button:SetCallback(callback)

    return button
end

function PANEL:Init()
    self.groupID = 0
    self.activeTab = "overview"
    self.draft = {}
    self.scrollPositions = {}

    self:BuildHeader()

    self.navigation = self:Add("DScrollPanel")
    self.navigation:Dock(LEFT)
    self.navigation:SetWide(ScreenScale(76))
    self.navigation:DockMargin(0, ScreenScale(5), ScreenScale(8), 0)
    self.navigation:GetVBar():SetWide(ScreenScale(2))

    self.page = self:Add("DScrollPanel")
    self.page:Dock(FILL)
    self.page:DockMargin(0, ScreenScale(5), 0, ScreenScale(4))
    self.page:GetVBar():SetWide(ScreenScale(2))

    self.appearanceHook = "marauth.groups.appearance." .. tostring(self)
    hook.Add("OnGroupAppearanceSaved", self.appearanceHook, function(groupID, requestID)
        if ( IsValid(self) ) then self:AcceptAppearance(groupID, requestID) end
    end)

    hook.Add("OnGroupRankSaved", self.appearanceHook, function(groupID, requestID)
        if ( IsValid(self) ) then self:AcceptRank(groupID, requestID) end
    end)
end

function PANEL:OnRemove()
    hook.Remove("OnGroupAppearanceSaved", self.appearanceHook)
    hook.Remove("OnGroupRankSaved", self.appearanceHook)
end

--- Returns to the rank list only after the matching save has updated the client mirror.
---@realm client
---@param groupID number
---@param requestID string
function PANEL:AcceptRank(groupID, requestID)
    local pending = self.pendingRank
    if ( self.groupID != groupID or !istable(pending) or pending.requestID != requestID ) then return end

    if ( self.rankDraft == pending.draft ) then self.rankDraft = nil end
    self.pendingRank = nil
end

--- Releases confirmed draft fields while preserving any edits made after the save request.
---@realm client
---@param groupID number
---@param requestID string
function PANEL:AcceptAppearance(groupID, requestID)
    local pending = self.pendingAppearance
    if ( self.groupID != groupID or !istable(pending) or pending.requestID != requestID ) then return end

    for _, key in ipairs({ "name", "alignment", "emblem", "color" }) do
        local current = self.draft[key]
        local submitted = pending[key]
        local bMatches = current == submitted
        if ( key == "color" and IsColor(current) and IsColor(submitted) ) then
            bMatches = current.r == submitted.r and current.g == submitted.g and current.b == submitted.b
        end

        if ( bMatches ) then self.draft[key] = nil end
    end

    self.pendingAppearance = nil
end

--- Selects a management page while preserving draft fields and each page's scroll position.
---@realm client
---@param tabID string
function PANEL:SelectTab(tabID)
    if ( self.activeTab == tabID ) then return end

    self.scrollPositions[self.activeTab] = self.page:GetVBar():GetScroll()
    self.activeTab = tabID
    self:Populate(true)
end

--- Builds the available subtabs, falling back to overview if permissions changed.
---@realm client
---@param group table
---@param localCharID number
function PANEL:BuildNavigation(group, localCharID)
    self.navigation:Clear()

    local tabs = {
        { id = "overview", name = marauth.language:Get("groups.manage.tab.overview"), description = marauth.language:Get("groups.manage.tab.overview.description") },
        { id = "members", name = marauth.language:Get("groups.manage.tab.members"), description = marauth.language:Get("groups.manage.tab.members.description") },
        { id = "ranks", name = marauth.language:Get("groups.manage.tab.ranks"), description = marauth.language:Get("groups.manage.tab.ranks.description"), permission = MARAUTH_GROUP_PERM_EDIT_RANKS },
        { id = "appearance", name = marauth.language:Get("groups.manage.tab.appearance"), description = marauth.language:Get("groups.manage.tab.appearance.description"), permission = MARAUTH_GROUP_PERM_CUSTOMIZE },
        { id = "membership", name = marauth.language:Get("groups.manage.tab.membership"), description = marauth.language:Get("groups.manage.tab.membership.description") },
    }

    local bAvailable = false
    for _, tab in ipairs(tabs) do
        if ( tab.permission and !group:HasPermission(localCharID, tab.permission) ) then continue end

        bAvailable = bAvailable or self.activeTab == tab.id
        local button = self.navigation:Add("marauth.groups.choice")
        button:Dock(TOP)
        button:DockMargin(0, 0, 0, ScreenScale(2))
        button:SetTall(ScreenScale(17))
        button:SetChoice(tab.name, group:GetColor())
        button:SetTooltip(tab.description)

        button.Think = function(this)
            this:SetSelected(self.activeTab == tab.id)
            this:SetAccent(self:GetAppearanceColor())
        end

        button.DoClick = function()
            self:SelectTab(tab.id)
        end
    end

    if ( !bAvailable ) then self.activeTab = "overview" end
end

--- Points the panel at a group and rebuilds. Switching groups drops any in-progress edits.
---@realm client
---@param groupID number
function PANEL:SetGroup(groupID)
    groupID = tonumber(groupID) or 0

    local bGroupChanged = self.groupID != groupID
    if ( bGroupChanged ) then
        self.draft = {}
        self.activeTab = "overview"
        self.scrollPositions = {}
        self.pendingAppearance = nil
        self.rankDraft = nil
        self.pendingRank = nil
    end

    self.groupID = groupID
    self:Populate(bGroupChanged)
end

--- Returns the group this panel is bound to, or nil once it is gone.
---@realm client
---@return table|nil
function PANEL:GetGroup()
    return marauth.groups:Get(self.groupID)
end

--- Returns the live appearance draft color, falling back to the latest saved group color.
---@realm client
---@return Color
function PANEL:GetAppearanceColor()
    if ( IsColor(self.draft.color) ) then return self.draft.color end

    local group = self:GetGroup()

    return istable(group) and group:GetColor() or MARAUTH_COLOR_WHITE
end

--- Refreshes only the selected page from the mirror, retaining drafts and scroll positions.
---@realm client
---@param bSwitching? boolean Restore the selected page's saved scroll position.
function PANEL:Populate(bSwitching)
    if ( !bSwitching ) then
        self.scrollPositions[self.activeTab] = self.page:GetVBar():GetScroll()
    end

    self.page:Clear()

    local group = self:GetGroup()
    if ( !istable(group) ) then
        self.navigation:Clear()
        local empty = ui.Body(self.page, marauth.language:Get("groups.manage.unavailable"), MARAUTH_COLOR_WHITE_40)
        empty:SetWrap(true)
        empty:SetAutoStretchVertical(true)
        return
    end

    local localCharID = marauth.groups:LocalCharID()
    self:BuildNavigation(group, localCharID)

    local index = 0
    local function nextIndex()
        index = index + 1
        return index
    end

    if ( self.activeTab == "overview" ) then
        ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.overview.identity"))
        self.actions = self.page:Add("EditablePanel")
        self.actions:Dock(TOP)
        self.actions:SetTall(ScreenScale(16))
        self.actions:DockMargin(0, 0, 0, ScreenScale(6))
        self:BuildActions(group)
        self:BuildAnnouncements(group, localCharID, nextIndex)
    elseif ( self.activeTab == "members" ) then
        self:BuildRoster(group, localCharID, nextIndex)
    elseif ( self.activeTab == "ranks" ) then
        self:BuildRanks(group, localCharID, nextIndex)
    elseif ( self.activeTab == "appearance" ) then
        self:BuildCustomize(group, localCharID, nextIndex)
    elseif ( self.activeTab == "membership" ) then
        self:BuildMembership(group, localCharID, nextIndex)
    end

    self.page:InvalidateLayout(true)
    self.page:GetVBar():SetScroll(self.scrollPositions[self.activeTab] or 0)
end

--- Builds the identity header once. It paints live from the mirror, so a sync never has to rebuild it.
---@realm client
function PANEL:BuildHeader()
    local outer = self

    local header = self:Add("DPanel")
    header:Dock(TOP)
    header:SetTall(ScreenScale(30))
    header:SetMouseInputEnabled(false)

    header.Paint = function(_, w, h)
        local group = outer:GetGroup()
        if ( !istable(group) ) then return end

        local color = outer:GetAppearanceColor()
        local x = 0

        local material = marauth.groups:Material(group:GetEmblemMaterial())
        if ( material ) then
            local size = ScreenScale(22)
            marauth.render.DrawMaterial(0, 0, ( h - ScreenScale(4) - size ) / 2, size, size, color, material)
            x = size + ScreenScale(7)
        end

        draw.SimpleText(ui.Spaced(group:GetName()), "marauth.groups.display", x, h * 0.34, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local alignment = group:GetAlignment()
        local localCharID = marauth.groups:LocalCharID()
        local parts = {
            string.upper(alignment and marauth.language:Translate(alignment.name) or marauth.language:Get("groups.alignment.unaligned")),
            marauth.language:Get("groups.invite.members", group:GetMemberCount()),
            marauth.language:Get("groups.manage.header.you", marauth.typography.Upper(marauth.language:Translate(group:GetRoleName(localCharID)))),
        }
        draw.SimpleText(table.concat(parts, "   /   "), "marauth.groups.meta", x, h * 0.68, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        marauth.render.Draw(0, 0, h - ScreenScale(3), w, 1, MARAUTH_COLOR_WHITE_10)
    end
end

--- Overview control for the active group identity.
---@realm client
---@param group table
function PANEL:BuildActions(group)
    local groupID = group:GetID()

    local active = barAction(self.actions, marauth.language:Get("groups.manage.active.set"), MARAUTH_COLOR_WHITE, function()
        net.Start("marauth.groups.setActive")
            net.WriteUInt(groupID, 32)
        net.SendToServer()
    end)

    active.Think = function(this)
        local character = marauth.client and marauth.client:GetCharacter()
        local bActive = istable(character) and character:GetActiveGroupID() == groupID
        if ( this.bActive == bActive ) then return end

        this.bActive = bActive
        this:SetAction(bActive and marauth.language:Get("groups.manage.active.active") or marauth.language:Get("groups.manage.active.set"), bActive and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE)
        this:SetTooltip(bActive and marauth.language:Get("groups.manage.active.tip") or marauth.language:Get("groups.manage.active.setTip"))
        this:SetLocked(bActive)
    end

end

--- Separates membership changes from everyday group actions, retaining confirmation for destructive actions.
---@realm client
---@param group table
---@param localCharID number
---@param nextIndex function
function PANEL:BuildMembership(group, localCharID, nextIndex)
    local groupID = group:GetID()
    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.membership.leave.title"))
    local hint = ui.Body(self.page, marauth.language:Get("groups.manage.membership.leave.hint"), MARAUTH_COLOR_WHITE_50)
    hint:SetWrap(true)
    hint:SetAutoStretchVertical(true)
    self.actions = self.page:Add("EditablePanel")
    self.actions:Dock(TOP)
    self.actions:DockMargin(0, ScreenScale(4), 0, ScreenScale(8))
    self.actions:SetTall(ScreenScale(16))

    barAction(self.actions, marauth.language:Get("groups.manage.membership.leave.action"), MARAUTH_COLOR_WARNING, function()
        ui.Confirm(marauth.language:Get("groups.manage.membership.leave.title"), marauth.language:Get("groups.manage.membership.leave.confirm", group:GetName()), marauth.language:Get("groups.manage.membership.leave.action"), MARAUTH_COLOR_WARNING, function()
            net.Start("marauth.groups.leave")
                net.WriteUInt(groupID, 32)
            net.SendToServer()
        end)
    end)

    if ( !group:IsLeader(localCharID) ) then return end

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.membership.disband.title"))
    local warning = ui.Body(self.page, marauth.language:Get("groups.manage.membership.disband.hint"), MARAUTH_COLOR_WARNING)
    warning:SetWrap(true)
    warning:SetAutoStretchVertical(true)
    self.actions = self.page:Add("EditablePanel")
    self.actions:Dock(TOP)
    self.actions:DockMargin(0, ScreenScale(4), 0, 0)
    self.actions:SetTall(ScreenScale(16))

    barAction(self.actions, marauth.language:Get("groups.manage.membership.disband.action"), MARAUTH_COLOR_ERROR, function()
        ui.Confirm(marauth.language:Get("groups.manage.membership.disband.title"), marauth.language:Get("groups.manage.membership.disband.confirm", group:GetName()), marauth.language:Get("groups.manage.membership.disband.action"), MARAUTH_COLOR_ERROR, function()
            net.Start("marauth.groups.disband")
                net.WriteUInt(groupID, 32)
            net.SendToServer()
        end)
    end)
end

--- Roster: one row per member with the controls the viewer may use, an invite action, and the pending-invite block.
---@realm client
---@param group table
---@param localCharID number
---@param nextIndex function Section numeral allocator.
function PANEL:BuildRoster(group, localCharID, nextIndex)
    local groupID = group:GetID()
    local bCanKick = group:HasPermission(localCharID, MARAUTH_GROUP_PERM_KICK)
    local bCanPromote = group:HasPermission(localCharID, MARAUTH_GROUP_PERM_PROMOTE)
    local bCanInvite = group:HasPermission(localCharID, MARAUTH_GROUP_PERM_INVITE)
    local bLeader = group:IsLeader(localCharID)

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.roster.title"))

    if ( bCanInvite ) then
        local invite = self.page:Add("marauth.groups.action")
        invite:Dock(TOP)
        invite:DockMargin(0, 0, 0, ScreenScale(3))
        invite:SetTall(ScreenScale(14))
        invite:SetAction(marauth.language:Get("groups.invite.picker.title"), MARAUTH_COLOR_SUCCESS)

        invite:SetCallback(function()
            marauth.groups:OpenInviteBrowser(groupID)
        end)

        invite.Think = function(this)
            local live = marauth.groups:Get(groupID)
            this:SetLocked(istable(live) and live:IsFull())
        end
    end

    local members = {}
    for _, member in pairs(group:GetMembers()) do
        members[#members + 1] = member
    end

    table.sort(members, function(a, b)
        local sa = group:GetSeniority(a.charID)
        local sb = group:GetSeniority(b.charID)
        if ( sa != sb ) then return sa > sb end

        return tostring(a.name) < tostring(b.name)
    end)

    for i = 1, #members do
        self:AddMemberRow(group, members[i], {
            localCharID = localCharID,
            bLeader     = bLeader,
            bCanKick    = bCanKick,
            bCanPromote = bCanPromote,
        })
    end

    self:BuildPending(group, bCanInvite, nextIndex)
end

--- Adds one roster row.
---@realm client
---@param group table
---@param member table Member record.
---@param ctx table { localCharID, bLeader, bCanKick, bCanPromote }.
function PANEL:AddMemberRow(group, member, ctx)
    local groupID = group:GetID()
    local targetCharID = member.charID
    local bTargetLeader = group:IsLeader(targetCharID)
    local bCanAct = group:CanActOn(ctx.localCharID, targetCharID)

    local role = marauth.typography.Upper(marauth.language:Translate(group:GetRoleName(targetCharID)))
    local meta = role
    if ( tonumber(member.joinTime) and member.joinTime > 0 ) then
        meta = role .. "   /   " .. marauth.language:Get("groups.manage.joined", string.upper(ui.RelativeTime(member.joinTime)))
    end

    local row = self.page:Add("marauth.groups.row")
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, ScreenScale(1))
    row:SetTall(ScreenScale(20))
    row:SetInfo(member.name or ( "#" .. targetCharID ), meta, bTargetLeader and group:GetColor() or MARAUTH_COLOR_WHITE)

    if ( ctx.bCanKick and bCanAct ) then
        rowAction(row, marauth.language:Get("groups.manage.row.kick"), ScreenScale(20), MARAUTH_COLOR_ERROR, function()
            ui.Confirm(marauth.language:Get("groups.manage.kick.title"), marauth.language:Get("groups.manage.kick.body", member.name or marauth.language:Get("groups.manage.member.this")), marauth.language:Get("groups.manage.kick.confirm"), MARAUTH_COLOR_ERROR, function()
                net.Start("marauth.groups.kick")
                    net.WriteUInt(groupID, 32)
                    net.WriteUInt(targetCharID, 32)
                net.SendToServer()
            end)
        end)
    end

    if ( ctx.bLeader and !bTargetLeader ) then
        local promote = rowAction(row, marauth.language:Get("groups.manage.leader.action"), ScreenScale(46), MARAUTH_COLOR_INFO, function()
            ui.Confirm(marauth.language:Get("groups.manage.transfer.title"), marauth.language:Get("groups.manage.transfer.body", group:GetName(), member.name or marauth.language:Get("groups.manage.member.this")), marauth.language:Get("groups.manage.transfer.confirm"), MARAUTH_COLOR_INFO, function()
                net.Start("marauth.groups.transferLeadership")
                    net.WriteUInt(groupID, 32)
                    net.WriteUInt(targetCharID, 32)
                net.SendToServer()
            end)
        end)

        promote:SetTooltip(marauth.language:Get("groups.manage.transfer.tip"))
    end

    if ( !ctx.bCanPromote or !bCanAct ) then return end

    local combo = row:Add("DComboBox")
    combo:Dock(RIGHT)
    combo:DockMargin(ScreenScale(2), ScreenScale(3), 0, ScreenScale(3))
    combo:SetWide(ScreenScale(40))
    combo:SetValue(marauth.language:Translate(group:GetRoleName(targetCharID)))

    combo.Paint = function(this, w, h)
        local color = this:IsHovered() and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_50
        draw.SimpleText(string.upper(this:GetValue() or ""), "marauth.groups.meta", 0, h / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("\xE2\x96\xBE", "marauth.groups.meta", w, h / 2, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        ui.Frame(w, h, this:IsHovered() and MARAUTH_COLOR_WHITE_20 or MARAUTH_COLOR_WHITE_10)
    end

    for _, rank in ipairs(group:GetRanks()) do
        if ( ctx.bLeader or ( tonumber(rank.seniority) or 0 ) < group:GetSeniority(ctx.localCharID) ) then
            combo:AddChoice(rank.name, rank.id)
        end
    end

    combo.OnSelect = function(_, _, _, rankID)
        net.Start("marauth.groups.setRank")
            net.WriteUInt(groupID, 32)
            net.WriteUInt(targetCharID, 32)
            net.WriteString(rankID)
        net.SendToServer()
    end
end

--- Pending-invite block. Invites are ephemeral: they lapse on the configured timer and die when the invited player disconnects.
---@realm client
---@param group table
---@param bCanInvite boolean Whether the viewer may revoke.
---@param nextIndex function Section numeral allocator.
function PANEL:BuildPending(group, bCanInvite, nextIndex)
    local groupID = group:GetID()

    local pending = {}
    for _, record in pairs(group:GetInvites()) do
        pending[#pending + 1] = record
    end

    if ( #pending == 0 ) then return end

    table.sort(pending, function(a, b) return ( tonumber(a.time) or 0 ) > ( tonumber(b.time) or 0 ) end)

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.pending.title"))

    local expire = tonumber(MARAUTH_CONFIG_GROUP_INVITE_EXPIRE) or 0

    for i = 1, #pending do
        local record = pending[i]
        local targetCharID = record.charID

        local row = self.page:Add("marauth.groups.row")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, ScreenScale(1))
        row:SetTall(ScreenScale(20))
        row:SetInfo(record.name or ( "#" .. targetCharID ), "", MARAUTH_COLOR_WHITE_60)

        row.Think = function(this)
            local meta = marauth.language:Get("groups.manage.pending.invitedBy", marauth.typography.Upper(marauth.language:Translate(record.inviterName or "?")))
            if ( expire > 0 ) then
                meta = meta .. "   /   " .. marauth.language:Get("groups.invites.left", string.upper(ui.Countdown(expire - ( os.time() - ( tonumber(record.time) or 0 ) ))))
            end

            this:SetInfo(record.name or ( "#" .. targetCharID ), meta, MARAUTH_COLOR_WHITE_60)
        end

        if ( !bCanInvite ) then continue end

        rowAction(row, marauth.language:Get("groups.manage.revoke.action"), ScreenScale(28), MARAUTH_COLOR_ERROR, function()
            ui.Confirm(marauth.language:Get("groups.manage.revoke.title"), marauth.language:Get("groups.manage.revoke.body", record.name or marauth.language:Get("groups.manage.character.that")), marauth.language:Get("groups.manage.revoke.action"), MARAUTH_COLOR_ERROR, function()
                net.Start("marauth.groups.revokeInvite")
                    net.WriteUInt(groupID, 32)
                    net.WriteUInt(targetCharID, 32)
                net.SendToServer()
            end)
        end)
    end
end

--- Rank list with edit / remove, plus the add action. Only rendered for viewers who may edit ranks.
---@realm client
---@param group table
---@param localCharID number
---@param nextIndex function Section numeral allocator.
function PANEL:BuildRanks(group, localCharID, nextIndex)
    if ( !group:HasPermission(localCharID, MARAUTH_GROUP_PERM_EDIT_RANKS) ) then return end

    if ( istable(self.rankDraft) ) then
        self:BuildRankEditor(group, localCharID)
        return
    end

    local groupID = group:GetID()

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.ranks.title"))

    local leader = self.page:Add("marauth.groups.row")
    leader:Dock(TOP)
    leader:DockMargin(0, 0, 0, ScreenScale(1))
    leader:SetTall(ScreenScale(20))
    leader:SetInfo(marauth.language:Translate(group:GetRoleName(group:GetLeaderCharID())), marauth.language:Get("groups.manage.ranks.leader"), self:GetAppearanceColor())

    if ( group:IsLeader(localCharID) ) then
        rowAction(leader, marauth.language:Get("groups.manage.ranks.edit"), ScreenScale(22), MARAUTH_COLOR_INFO, function()
            self:EditRank(nil, true)
        end)
    end

    for _, rank in ipairs(group:GetRanks()) do
        local rankID = rank.id

        local row = self.page:Add("marauth.groups.row")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, ScreenScale(1))
        row:SetTall(ScreenScale(20))
        row:SetInfo(rank.name, marauth.language:Get("groups.manage.ranks.seniority", tonumber(rank.seniority) or 0), MARAUTH_COLOR_WHITE)

        rowAction(row, marauth.language:Get("groups.manage.ranks.delete"), ScreenScale(28), MARAUTH_COLOR_ERROR, function()
            ui.Confirm(marauth.language:Get("groups.manage.ranks.delete.title"), marauth.language:Get("groups.manage.ranks.delete.body", rank.name), marauth.language:Get("groups.manage.ranks.delete"), MARAUTH_COLOR_ERROR, function()
                local rankData = { id = rankID }

                net.Start("marauth.groups.editRank")
                    net.WriteUInt(groupID, 32)
                    net.WriteString("remove")
                    net.WriteTable(rankData)
                    net.WriteBool(false)
                net.SendToServer()
            end)
        end)

        rowAction(row, marauth.language:Get("groups.manage.ranks.edit"), ScreenScale(22), MARAUTH_COLOR_INFO, function()
            self:EditRank(rankID)
        end)
    end

    local add = self.page:Add("marauth.groups.action")
    add:Dock(TOP)
    add:DockMargin(0, ScreenScale(3), 0, 0)
    add:SetTall(ScreenScale(13))
    add:SetAction(marauth.language:Get("groups.manage.ranks.add"), MARAUTH_COLOR_SUCCESS)

    add:SetCallback(function()
        self:EditRank()
    end)
end

--- Announcement history + composer (composer gated by the announce permission).
---@realm client
---@param group table
---@param localCharID number
---@param nextIndex function Section numeral allocator.
function PANEL:BuildAnnouncements(group, localCharID, nextIndex)
    local outer = self
    local groupID = group:GetID()
    local announcements = group:GetAnnouncements()

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.announcements.title"))

    if ( #announcements == 0 ) then
        ui.Body(self.page, marauth.language:Get("groups.manage.announcements.empty"), MARAUTH_COLOR_WHITE_30)
    end

    for i = 1, #announcements do
        local entry = announcements[i]

        local block = self.page:Add("DPanel")
        block:Dock(TOP)
        block:DockMargin(0, 0, 0, ScreenScale(2))
        block:DockPadding(0, ScreenScale(2), 0, ScreenScale(3))

        block.PerformLayout = function(this)
            this:SizeToChildren(false, true)
        end

        block.Paint = function(_, w, h)
            ui.HairlineBottom(w, h)
        end

        local text = block:Add("DLabel")
        text:Dock(TOP)
        text:SetFont("marauth.groups.body")
        text:SetTextColor(MARAUTH_COLOR_WHITE_80)
        text:SetWrap(true)
        text:SetAutoStretchVertical(true)
        text:SetText(tostring(entry.text))

        local meta = block:Add("DLabel")
        meta:Dock(TOP)
        meta:DockMargin(0, ScreenScale(1), 0, 0)
        meta:SetFont("marauth.groups.meta")
        meta:SetTextColor(MARAUTH_COLOR_WHITE_30)
        meta:SetText(string.upper(tostring(entry.author or "?")) .. "   /   " .. string.upper(ui.RelativeTime(entry.time)))
        meta:SizeToContentsY()
    end

    if ( !group:HasPermission(localCharID, MARAUTH_GROUP_PERM_ANNOUNCE) ) then return end

    local entry = self.page:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, ScreenScale(3), 0, ScreenScale(2))
    entry:SetTall(ScreenScale(14))
    entry:SetUpdateOnType(true)
    entry:SetMaximumCharCount(MARAUTH_CONFIG_GROUP_ANNOUNCE_MAX)
    entry:SetPlaceholderText(marauth.language:Get("groups.manage.announcements.placeholder"))
    entry:SetValue(outer.draft.announce or "")
    ui.StyleEntry(entry)

    entry.OnValueChange = function(_, value)
        outer.draft.announce = value
    end

    local post = self.page:Add("marauth.groups.action")
    post:Dock(TOP)
    post:SetTall(ScreenScale(13))
    post:SetAction(marauth.language:Get("groups.manage.announcements.post"), MARAUTH_COLOR_INFO)

    post:SetCallback(function()
        local text = string.Trim(entry:GetValue() or "")
        if ( text == "" ) then return end

        net.Start("marauth.groups.announce")
            net.WriteUInt(groupID, 32)
            net.WriteString(text)
        net.SendToServer()

        outer.draft.announce = nil
        entry:SetValue("")
    end)

    post.Think = function(this)
        this:SetLocked(string.Trim(entry:GetValue() or "") == "")
    end
end

--- Customization form: name, alignment, emblem, color. Only rendered for viewers who may customize.
---@realm client
---@param group table
---@param localCharID number
---@param nextIndex function Section numeral allocator.
function PANEL:BuildCustomize(group, localCharID, nextIndex)
    if ( !group:HasPermission(localCharID, MARAUTH_GROUP_PERM_CUSTOMIZE) ) then return end

    local outer = self
    local groupID = group:GetID()
    local draft = self.draft

    draft.name = draft.name or group:GetName()
    draft.alignment = draft.alignment or group:GetAlignmentID()
    draft.emblem = draft.emblem or group:GetEmblemID()
    draft.color = draft.color or group:GetColor()

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.manage.customize.name"))

    local nameEntry = self.page:Add("DTextEntry")
    nameEntry:Dock(TOP)
    nameEntry:DockMargin(0, 0, 0, ScreenScale(4))
    nameEntry:SetTall(ScreenScale(14))
    nameEntry:SetUpdateOnType(true)
    nameEntry:SetMaximumCharCount(MARAUTH_CONFIG_GROUP_NAME_MAX)
    nameEntry:SetValue(draft.name)
    ui.StyleEntry(nameEntry)

    nameEntry.OnValueChange = function(_, value)
        draft.name = value
    end

    marauth.character:RestrictNameEntry(nameEntry)

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.create.alignment"))

    ui.ChoiceRow(self.page, MARAUTH_CONFIG_GROUP_ALIGNMENTS, {
        wide        = ScreenScale(34),
        getSelected = function() return draft.alignment end,
        setSelected = function(id) draft.alignment = id end,
    })

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.create.emblem"))

    local emblems = ui.EmblemGrid(self.page, {
        getSelected = function() return draft.emblem end,
        setSelected = function(id) draft.emblem = id end,
        getAccent   = function() return draft.color end,
    })

    emblems:DockMargin(0, ScreenScale(4), 0, ScreenScale(4))

    ui.Section(self.page, nextIndex(), marauth.language:Get("groups.create.color"))

    ui.ColorField(self.page, draft.color, function(color)
        draft.color = color
    end)

    local save = self.page:Add("marauth.groups.action")
    save:Dock(TOP)
    save:DockMargin(0, 0, 0, ScreenScale(4))
    save:SetTall(ScreenScale(14))
    save:SetAction(marauth.language:Get("groups.manage.customize.save"), MARAUTH_COLOR_SUCCESS)

    save:SetCallback(function()
        outer.pendingAppearance = table.Copy(draft)
        outer.appearanceSequence = ( outer.appearanceSequence or 0 ) + 1
        local requestID = tostring(outer) .. "." .. outer.appearanceSequence
        outer.pendingAppearance.requestID = requestID

        local fields = {
            name      = draft.name,
            alignment = draft.alignment,
            emblem    = draft.emblem,
            color     = { draft.color.r, draft.color.g, draft.color.b },
        }

        net.Start("marauth.groups.customize")
            net.WriteUInt(groupID, 32)
            net.WriteTable(fields)
            net.WriteString(requestID)
        net.SendToServer()
    end)
end

--- Opens an inline rank draft in the Ranks subtab.
---@realm client
---@param rankID? string
---@param bLeader? boolean Edit the protected leader title.
function PANEL:EditRank(rankID, bLeader)
    local group = self:GetGroup()
    if ( !istable(group) ) then return end

    local rank = rankID and group:GetRank(rankID) or nil
    self.rankDraft = {
        id = rankID,
        bLeader = bLeader == true,
        name = bLeader and marauth.language:Translate(group:GetRoleName(group:GetLeaderCharID())) or ( rank and rank.name or "" ),
        seniority = tostring(rank and rank.seniority or 10),
        permissions = table.Copy(rank and rank.permissions or {}),
    }
    self.scrollPositions.ranks = 0
    self:Populate(true)
end

--- Builds the rank editor inside the management page, preserving its draft across group updates.
---@realm client
---@param group table
---@param localCharID number
function PANEL:BuildRankEditor(group, localCharID)
    local draft = self.rankDraft
    local bLeader = draft.bLeader
    if ( bLeader and !group:IsLeader(localCharID) ) then
        self.rankDraft = nil
        self:BuildRanks(group, localCharID, function() return 1 end)
        return
    end

    ui.Section(self.page, 1, bLeader and marauth.language:Get("groups.manage.ranks.leaderTitle") or ( draft.id and marauth.language:Get("groups.manage.rank.edit") or marauth.language:Get("groups.manage.ranks.add") ))
    local nameEntry = self.page:Add("DTextEntry")
    nameEntry:Dock(TOP)
    nameEntry:SetTall(ScreenScale(16))
    nameEntry:SetMaximumCharCount(24)
    nameEntry:SetUpdateOnType(true)
    nameEntry:SetValue(draft.name)
    nameEntry:SetPlaceholderText(marauth.language:Get("groups.manage.rank.name.placeholder"))
    ui.StyleEntry(nameEntry)

    nameEntry.OnValueChange = function(_, value)
        draft.name = value
    end

    if ( bLeader ) then
        local hint = ui.Body(self.page, marauth.language:Get("groups.manage.rank.leader.hint"), MARAUTH_COLOR_WHITE_50)
        hint:DockMargin(0, ScreenScale(4), 0, ScreenScale(4))
        hint:SetWrap(true)
        hint:SetAutoStretchVertical(true)
    else
        ui.Section(self.page, 2, marauth.language:Get("groups.manage.rank.seniority"))
        local seniorityEntry = self.page:Add("DTextEntry")
        seniorityEntry:Dock(TOP)
        seniorityEntry:SetTall(ScreenScale(16))
        seniorityEntry:SetNumeric(true)
        seniorityEntry:SetUpdateOnType(true)
        seniorityEntry:SetValue(draft.seniority)
        seniorityEntry:SetPlaceholderText("1 - 99")
        ui.StyleEntry(seniorityEntry)

        seniorityEntry.OnValueChange = function(_, value)
            draft.seniority = value
        end

        local hint = ui.Body(self.page, marauth.language:Get("groups.manage.rank.seniority.hint"), MARAUTH_COLOR_WHITE_50)
        hint:DockMargin(0, ScreenScale(3), 0, 0)
        hint:SetWrap(true)
        hint:SetAutoStretchVertical(true)

        ui.Section(self.page, 3, marauth.language:Get("groups.manage.rank.permissions"))
        local permissions = self.page:Add("marauth.groups.permission_grid")
        permissions:Dock(TOP)

        for _, perm in ipairs(MARAUTH_GROUP_PERMISSIONS) do
            if ( !group:IsLeader(localCharID) and !group:HasPermission(localCharID, perm.id) ) then continue end

            local toggle = permissions:Add("marauth.groups.permission")
            toggle:SetPermission(perm, draft.permissions)
        end
    end

    local actions = self.page:Add("EditablePanel")
    actions:Dock(TOP)
    actions:DockMargin(0, ScreenScale(6), 0, ScreenScale(4))
    actions:SetTall(ScreenScale(16))

    local save = barAction(actions, marauth.language:Get("groups.manage.rank.save"), MARAUTH_COLOR_SUCCESS, function()
        draft.name = nameEntry:GetValue()
        self.rankSequence = ( self.rankSequence or 0 ) + 1
        local requestID = tostring(self) .. ".rank." .. self.rankSequence
        self.pendingRank = { requestID = requestID, draft = draft }

        local rankData = {
            id = draft.id,
            name = draft.name,
            seniority = math.Clamp(math.floor(tonumber(draft.seniority) or 10), 1, 99),
            permissions = draft.permissions,
        }

        net.Start("marauth.groups.editRank")
            net.WriteUInt(group:GetID(), 32)
            net.WriteString(bLeader and "editLeader" or ( draft.id and "edit" or "add" ))
            net.WriteTable(rankData)
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
        net.SendToServer()
    end)

    save.Think = function(this)
        this:SetLocked(!marauth.groups:SanitizeName(nameEntry:GetValue(), 2, 24))
    end

    barAction(actions, marauth.language:Get("groups.ui.cancel"), MARAUTH_COLOR_WHITE, function()
        self.rankDraft = nil
        self:Populate(true)
    end)
end

function PANEL:Paint(w, h)
end

vgui.Register("marauth.groups.manage", PANEL, "EditablePanel")
