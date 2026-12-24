--- The Usergroups section of the admin panel: the group list beside the picked group's record, which holds its identity, how it compares with the config, the actions on it and its privilege grid, plus the dialogs that hang off it (identity, sandbox limits, copying verdicts, the access checker, the ladder matrix and the assignment browser). The section itself is registered in `shared/usergroups/section.lua`, shared, because the server needs the definition. This file only supplies the panel the registry names.
---@realm client

local kit = marauth.kit

--- The local player, preferring the framework's cached handle.
---@realm client
---@return Player|nil client
local function localPlayer()
    return IsValid(marauth.client) and marauth.client or LocalPlayer()
end

--- Whether the local player may change the registry rather than only look at it.
---@realm client
---@return boolean bAllowed
local function canManage()
    local client = localPlayer()
    return IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_MANAGE_USERGROUPS)
end

--- Whether the local player may move accounts between groups.
---@realm client
---@return boolean bAllowed
local function canAssign()
    local client = localPlayer()
    return IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_ASSIGN_USERGROUPS)
end

--- Whether the local player stands at the top tier.
---@realm client
---@return boolean bOwner
local function isOwner()
    local client = localPlayer()
    if ( !IsValid(client) ) then return false end

    local group = client:GetUsergroupData()

    return istable(group) and group:IsOwner()
end

--- The local player's immunity, for the status readout.
---@realm client
---@return number immunity
local function localImmunity()
    local client = localPlayer()
    return IsValid(client) and client:GetImmunity() or 0
end

--- Whether the local player may edit a group.
---@realm client
---@param group table
---@return boolean bEditable
local function canEdit(group)
    return marauth.usergroup:CanLocalEdit(group)
end

--- A group's config status as a short tag and its colour, or nil when it matches.
---@realm client
---@param group table
---@return string|nil tag
---@return Color|nil color
local function configTag(group)
    local differences = marauth.usergroup:DiffFromConfig(group)
    if ( differences == nil ) then return marauth.language:Get("admin.panel.usergroups.config.none"), MARAUTH_COLOR_WHITE_40 end
    if ( #differences > 0 ) then return marauth.language:Get("admin.panel.usergroups.config.differs.tag"), MARAUTH_COLOR_WARNING end

    return nil, nil
end

--- The group's ladder from itself down to where it starts, by name.
---@realm client
---@param group table
---@return string ladder
local function describeLadder(group)
    local names = {}
    local chain = group:GetChain()

    for i = 1, #chain do
        names[i] = marauth.language:Translate(chain[i].name)
    end

    return table.concat(names, "  >  ")
end

-- The privilege grid's view chips.
local PRIVILEGE_VIEWS = {
    { id = "all", name = "@admin.panel.usergroups.view.all.name", description = "@admin.panel.usergroups.view.all.description" },
    { id = "held", name = "@admin.panel.usergroups.view.held.name", description = "@admin.panel.usergroups.view.held.description" },
    { id = "missing", name = "@admin.panel.usergroups.view.missing.name", description = "@admin.panel.usergroups.view.missing.description" },
    { id = "own", name = "@admin.panel.usergroups.view.own.name", description = "@admin.panel.usergroups.view.own.description" },
    { id = "inherited", name = "@admin.panel.usergroups.view.inherited.name", description = "@admin.panel.usergroups.view.inherited.description" },
}

---@class marauth.admin.section.usergroups : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.privilegeFilter = ""
    self.privilegeView = "all"
    self.foldedCategories = {}
    self.split:SetEmptyText(marauth.language:Get("admin.panel.usergroups.split.empty.title"), marauth.language:Get("admin.panel.usergroups.split.empty.body"))

    if ( canManage() ) then
        self:AddAction(marauth.language:Get("admin.panel.usergroups.action.new"), function()
            marauth.usergroup:OpenCreateDialog()
        end, { accent = MARAUTH_COLOR_SUCCESS, tip = marauth.language:Get("admin.panel.usergroups.action.new"), tipBody = marauth.language:Get("admin.panel.usergroups.action.new.body") })
    end

    if ( canAssign() ) then
        self:AddAction(marauth.language:Get("admin.panel.usergroups.action.assign"), function()
            marauth.usergroup:OpenAssignBrowser()
        end, { tip = marauth.language:Get("admin.panel.usergroups.action.assign"), tipBody = marauth.language:Get("admin.panel.usergroups.action.assign.body") })
    end

    self:AddAction(marauth.language:Get("admin.panel.usergroups.action.matrix"), function()
        marauth.usergroup:OpenMatrix()
    end, { tip = marauth.language:Get("admin.panel.usergroups.action.matrix"), tipBody = marauth.language:Get("admin.panel.usergroups.action.matrix.body") })

    self:AddAction(marauth.language:Get("admin.panel.usergroups.action.check"), function()
        marauth.usergroup:OpenAccessChecker(self.selectedKey)
    end, { tip = marauth.language:Get("admin.panel.usergroups.action.check"), tipBody = marauth.language:Get("admin.panel.usergroups.action.check.body") })

    if ( canManage() and isOwner() ) then
        self:AddAction(marauth.language:Get("admin.panel.usergroups.action.resetall"), function()
            marauth.usergroup:ConfirmResetAll()
        end, { accent = MARAUTH_COLOR_ERROR, tip = marauth.language:Get("admin.panel.usergroups.action.resetall"), tipBody = marauth.language:Get("admin.panel.usergroups.action.resetall.body") })
    end

    self:SetupSearch(marauth.language:Get("admin.panel.usergroups.search.placeholder"), marauth.language:Get("admin.panel.usergroups.search.body"))

    self:SetupFilters({
        { id = "all", name = "@admin.panel.usergroups.filter.all.name", description = "@admin.panel.usergroups.filter.all.description" },
        { id = "staff", name = "@admin.panel.usergroups.filter.staff.name", description = "@admin.panel.usergroups.filter.staff.description" },
        { id = "config", name = "@admin.panel.usergroups.filter.config.name", description = "@admin.panel.usergroups.filter.config.description" },
    })

    self:FinishHeader()
    self:ListenFor("OnUsergroupsUpdated")
    self:ListenFor("OnUsergroupPendingSettled")
    self:ListenFor("OnUsergroupPendingChanged")

    marauth.usergroup:RequestAll()
    self:Populate(true)
end

function PANEL:GetEntries()
    return marauth.usergroup:GetSorted()
end

function PANEL:GetEntryKey(group)
    return group.uniqueID
end

function PANEL:PassesFilter(group)
    if ( self.filter == "staff" ) then
        return group:GetTier() != MARAUTH_USERGROUP_ID_USER
    end

    if ( self.filter == "config" ) then
        return configTag(group) != nil
    end

    return true
end

function PANEL:MatchesSearch(group)
    if ( self.search == "" ) then return true end

    local haystack = string.lower(group.name .. " " .. marauth.language:Translate(group.name) .. " " .. group.uniqueID .. " " .. group:GetTier() .. " " .. ( group.inherits or "" ))

    return string.find(haystack, self.search, 1, true) != nil
end

--- The group row's second line: id, tier, immunity and parent.
---@realm client
---@param group table
---@return string line
local function describeGroup(group)
    local parent = marauth.usergroup:Get(group.inherits)

    return marauth.language:Get("admin.panel.usergroups.row.line", group.uniqueID, group:GetTier(), group:GetImmunity(), istable(parent) and marauth.language:Translate(parent.name) or marauth.language:Get("admin.panel.usergroups.nothing"))
end

--- Docks one group row, in the group's own colour, tagged with whatever most needs saying about it.
---@realm client
---@param group table
---@return Panel row
function PANEL:BuildRow(group)
    local row = self:AddRow(marauth.language:Translate(group.name), describeGroup(group), { accent = group:GetColor() })
    local tag, tagColor = configTag(group)

    if ( group:IsOwner() ) then
        row:SetTag(marauth.language:Get("admin.panel.usergroups.tier.top"), MARAUTH_COLOR_WHITE_40)
    elseif ( canManage() and tag ) then
        row:SetTag(tag, tagColor)
    elseif ( canManage() and !canEdit(group) ) then
        row:SetTag(marauth.language:Get("admin.panel.usergroups.readonly"), MARAUTH_COLOR_WHITE_40)
    end

    return row
end

--- Fills the detail with a group's record: identity, how it compares with the config, the actions on it, and the privilege grid.
---@realm client
---@param page Panel
---@param group table
function PANEL:BuildDetail(page, group)
    local bEditable = canEdit(group)
    local color = group:GetColor()

    local identity = page:Add("marauth.admin.identity")
    identity:Dock(TOP)
    identity:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    identity:SetInfo(marauth.language:Translate(group.name), group.uniqueID)
    kit.Stamp(page, identity)

    local tag, tagColor = configTag(group)

    if ( group:IsOwner() ) then
        identity:SetTag(marauth.language:Get("admin.panel.usergroups.tier.top"), MARAUTH_COLOR_WHITE_40)
    elseif ( !bEditable ) then
        identity:SetTag(marauth.language:Get("admin.panel.usergroups.readonly"), MARAUTH_COLOR_WHITE_40)
    elseif ( tag ) then
        identity:SetTag(tag, tagColor)
    end

    self:BuildGroupActions(page, group, bEditable)

    local parent = marauth.usergroup:Get(group.inherits)

    page:Section(marauth.language:Get("admin.panel.usergroups.section.identity"))
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.ladder"), describeLadder(group))
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.inherits"), istable(parent) and marauth.language:Translate(parent.name) or marauth.language:Get("admin.panel.usergroups.nothing.title"))
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.tier"), group:GetTier())
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.immunity"), tostring(group:GetImmunity()))
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.chattag"), isstring(group.tag) and group.tag != "" and group.tag or marauth.language:Get("admin.panel.usergroups.none"))
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.colour"), marauth.language:Get("admin.panel.usergroups.colour.value", color.r, color.g, color.b), color)
    page:Detail(marauth.language:Get("admin.panel.usergroups.detail.config"), self:DescribeConfig(group))

    self:BuildPrivilegeGrid(page, group, bEditable)
end

--- One line saying how the group compares with the config.
---@realm client
---@param group table
---@return string line
function PANEL:DescribeConfig(group)
    local differences, delta = marauth.usergroup:DiffFromConfig(group)
    if ( differences == nil ) then return marauth.language:Get("admin.panel.usergroups.config.notdescribed") end
    if ( #differences == 0 ) then return marauth.language:Get("admin.panel.usergroups.config.matches") end

    local names = {}

    for i = 1, #differences do
        names[i] = marauth.language:Translate(differences[i])
    end

    local list = table.concat(names, ", ")
    if ( delta > 0 ) then
        return marauth.language:GetPlural("admin.panel.usergroups.config.delta", delta, list)
    end

    return marauth.language:Get("admin.panel.usergroups.config.differs", list)
end

--- Docks the actions on a group: identity, limits, copying verdicts, putting it back to the config, clearing its verdicts, checking its access, and deleting it unless it is a base group.
---@realm client
---@param page Panel
---@param group table
---@param bEditable boolean
function PANEL:BuildGroupActions(page, group, bEditable)
    local actions = page:Actions()

    if ( bEditable ) then
        kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.edit"), function()
            marauth.usergroup:OpenEditDialog(group.uniqueID)
        end, { tip = marauth.language:Get("admin.panel.usergroups.action.edit"), tipBody = marauth.language:Get("admin.panel.usergroups.action.edit.body") })

        kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.limits"), function()
            marauth.usergroup:OpenLimitsDialog(group.uniqueID)
        end, { tip = marauth.language:Get("admin.panel.usergroups.action.limits"), tipBody = marauth.language:Get("admin.panel.usergroups.action.limits.body") })
    end

    if ( bEditable and !group:IsOwner() ) then
        kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.copy"), function()
            marauth.usergroup:OpenCopyDialog(group.uniqueID)
        end, { tip = marauth.language:Get("admin.panel.usergroups.action.copy"), tipBody = marauth.language:Get("admin.panel.usergroups.action.copy.body") })
    end

    local differences = marauth.usergroup:DiffFromConfig(group)

    if ( bEditable and istable(differences) and #differences > 0 ) then
        kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.reset"), function()
            marauth.usergroup:ConfirmResetToConfig(group.uniqueID)
        end, { accent = MARAUTH_COLOR_WARNING, tip = marauth.language:Get("admin.panel.usergroups.action.reset"), tipBody = marauth.language:Get("admin.panel.usergroups.action.reset.body") })
    end

    if ( bEditable and !group:IsOwner() and ( next(group.allow or {}) != nil or next(group.deny or {}) != nil ) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.clear"), function()
            marauth.usergroup:ConfirmClearVerdicts(group.uniqueID)
        end, { tip = marauth.language:Get("admin.panel.usergroups.action.clear"), tipBody = marauth.language:Get("admin.panel.usergroups.action.clear.body") })
    end

    kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.check"), function()
        marauth.usergroup:OpenAccessChecker(group.uniqueID)
    end, { tip = marauth.language:Get("admin.panel.usergroups.action.check"), tipBody = marauth.language:Get("admin.panel.usergroups.action.check.group.body") })

    if ( !bEditable or group.bProtected ) then return end

    kit.Action(actions, marauth.language:Get("admin.panel.usergroups.action.delete"), function()
        local parent = marauth.usergroup:Get(group.inherits)

        kit.Confirm(marauth.language:Get("admin.panel.usergroups.delete.title"), marauth.language:Get("admin.panel.usergroups.delete.body", group.name, istable(parent) and marauth.language:Translate(parent.name) or marauth.language:Get("admin.panel.usergroups.user")), marauth.language:Get("admin.panel.usergroups.action.delete"), MARAUTH_COLOR_ERROR, function()
            net.Start("marauth.usergroup.delete")
                net.WriteString(group.uniqueID)
            net.SendToServer()
        end)
    end, { accent = MARAUTH_COLOR_ERROR, tip = marauth.language:Get("admin.panel.usergroups.action.delete"), tipBody = marauth.language:Get("admin.panel.usergroups.action.delete.body") })
end

--- What a group would answer for a privilege with no verdict of its own: its parent's chain, else the parent privilege and the default.
---@realm client
---@param group table
---@param parent? table
---@param privilegeID string
---@return boolean bInherited
local function inheritedVerdict(group, parent, privilegeID)
    if ( istable(parent) ) then
        if ( parent:IsOwner() ) then return true end

        local resolved = parent:Resolve(privilegeID)
        if ( resolved != nil ) then return resolved end
    end

    return group:ResolveUnstated(privilegeID)
end

--- Whether a privilege row passes the view chip.
---@realm client
---@param row Panel
---@param view string
---@return boolean bPasses
local function passesView(row, view)
    if ( view == "held" ) then return row.bHeld == true end
    if ( view == "missing" ) then return row.bHeld != true end
    if ( view == "own" ) then return row.shownState != MARAUTH_TRISTATE_INHERIT end
    if ( view == "inherited" ) then return row.shownState == MARAUTH_TRISTATE_INHERIT end

    return true
end

--- Docks the privilege grid: a filter, view chips, bulk actions over the filtered list, then one foldable heading per category with its own bulk links, and one three-state row per privilege that says what decided it.
---@realm client
---@param page Panel
---@param group table
---@param bEditable boolean
function PANEL:BuildPrivilegeGrid(page, group, bEditable)
    if ( group:IsOwner() ) then
        page:Section(marauth.language:Get("admin.panel.usergroups.section.privileges"))
        page:Body(marauth.language:Get("admin.panel.usergroups.privileges.owner", marauth.language:Translate(group.name)), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
        return
    end

    local privileges = marauth.usergroup:GetPrivileges()
    local held, staff = 0, 0

    for i = 1, #privileges do
        if ( privileges[i].minAccess == MARAUTH_USERGROUP_ID_USER ) then continue end

        staff = staff + 1
        if ( group:HasPrivilege(privileges[i].id) ) then held = held + 1 end
    end

    page:Section(marauth.language:Get("admin.panel.usergroups.section.privileges"), { trailing = marauth.language:Get("admin.panel.usergroups.privileges.counts", held, staff, table.Count(group.allow or {}), table.Count(group.deny or {})) })

    if ( !bEditable ) then
        page:Body(marauth.language:Get(canManage() and "admin.panel.usergroups.privileges.immunity" or "admin.panel.usergroups.privileges.permission"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    end

    local filter = kit.Search(page, marauth.language:Get("admin.panel.usergroups.filter.placeholder"), function(text)
        self.privilegeFilter = string.lower(text)
        self:ApplyPrivilegeFilter(page)
    end)

    kit.Tip(filter, marauth.language:Get("admin.panel.usergroups.filter.tip.title"), marauth.language:Get("admin.panel.usergroups.filter.tip.body"))

    kit.ChoiceRow(page, marauth.admin:TranslateChoices(PRIVILEGE_VIEWS), {
        getSelected = function() return self.privilegeView end,
        setSelected = function(id)
            self.privilegeView = id
            self:ApplyPrivilegeFilter(page)
        end,
    })

    local tools = page:Actions()

    if ( bEditable ) then
        for _, state in ipairs({ MARAUTH_TRISTATE_ALLOW, MARAUTH_TRISTATE_DENY, MARAUTH_TRISTATE_INHERIT }) do
            local word = marauth.language:Get(state == MARAUTH_TRISTATE_ALLOW and "admin.panel.usergroups.verdict.allow" or ( state == MARAUTH_TRISTATE_DENY and "admin.panel.usergroups.verdict.deny" or "admin.panel.usergroups.verdict.inherit" ))
            local accent = state == MARAUTH_TRISTATE_ALLOW and MARAUTH_COLOR_SUCCESS or ( state == MARAUTH_TRISTATE_DENY and MARAUTH_COLOR_ERROR or nil )

            kit.Action(tools, marauth.language:Get("admin.panel.usergroups.bulk.filtered", word), function()
                marauth.usergroup:ConfirmBulk(group.uniqueID, self:GetFilteredPrivileges(page), state, marauth.language:Get("admin.panel.usergroups.bulk.label"))
            end, { accent = accent, tip = marauth.language:Get("admin.panel.usergroups.bulk.filtered", word), tipBody = marauth.language:Get("admin.panel.usergroups.bulk.body", word) })
        end
    end

    kit.Action(tools, marauth.language:Get("admin.panel.usergroups.bulk.fold"), function()
        for _, caption in ipairs(page.privilegeCaptions or {}) do
            self.foldedCategories[caption.privilegeCategory] = true
        end

        self:ApplyPrivilegeFilter(page)
    end, { tip = marauth.language:Get("admin.panel.usergroups.bulk.fold"), tipBody = marauth.language:Get("admin.panel.usergroups.bulk.fold.body") })

    kit.Action(tools, marauth.language:Get("admin.panel.usergroups.bulk.unfold"), function()
        self.foldedCategories = {}
        self:ApplyPrivilegeFilter(page)
    end, { tip = marauth.language:Get("admin.panel.usergroups.bulk.unfold"), tipBody = marauth.language:Get("admin.panel.usergroups.bulk.unfold.body") })

    local parent = marauth.usergroup:Get(group.inherits)
    local category = nil
    local caption = nil
    local captionCounts = {}

    page.privilegeRows = {}
    page.privilegeCaptions = {}

    for i = 1, #privileges do
        local privilege = privileges[i]
        local privilegeCategory = marauth.usergroup:GetPrivilegeCategory(privilege)

        if ( privilegeCategory != category ) then
            category = privilegeCategory
            caption = self:BuildCategoryHeading(page, group, category, bEditable)
            captionCounts[caption] = { held = 0, total = 0, own = 0 }
        end

        local row = self:BuildPrivilegeRow(page, group, privilege, parent, bEditable)
        row.privilegeCaption = caption
        row.privilegeCategory = category
        row.privilegeHaystack = string.lower(privilege.name .. " " .. marauth.language:Translate(privilege.name) .. " " .. privilege.id .. " " .. category .. " " .. marauth.language:Translate(category))
        page.privilegeRows[#page.privilegeRows + 1] = row

        local counts = captionCounts[caption]
        counts.total = counts.total + 1
        if ( row.bHeld ) then counts.held = counts.held + 1 end
        if ( row.shownState != MARAUTH_TRISTATE_INHERIT ) then counts.own = counts.own + 1 end
    end

    for heading, counts in pairs(captionCounts) do
        heading:SetInfo(marauth.language:Translate(heading.privilegeCategory), counts.own > 0 and marauth.language:Get("admin.panel.usergroups.heading.own", counts.held, counts.total, counts.own) or marauth.language:Get("admin.panel.usergroups.heading.held", counts.held, counts.total))
    end

    if ( self.privilegeFilter != "" ) then
        filter:SetText(self.privilegeFilter)
    end

    self:ApplyPrivilegeFilter(page)
end

--- Docks one category heading with its fold toggle and, when the group is editable, its bulk links.
---@realm client
---@param page Panel
---@param group table
---@param category string
---@param bEditable boolean
---@return Panel heading
function PANEL:BuildCategoryHeading(page, group, category, bEditable)
    local heading = page:Add("marauth.admin.privilegeCategory")
    heading:Dock(TOP)
    heading:DockMargin(0, ScreenScale(3), 0, ScreenScale(1))
    heading:SetInfo(marauth.language:Translate(category))
    heading:SetEditable(bEditable)
    heading.privilegeCategory = category
    kit.Stamp(page, heading)

    heading:SetCallbacks(function()
        self.foldedCategories[category] = !self.foldedCategories[category] or nil
        self:ApplyPrivilegeFilter(page)
    end, function(state)
        marauth.usergroup:ConfirmBulk(group.uniqueID, self:GetFilteredPrivileges(page, category), state, category)
    end)

    page.privilegeCaptions[#page.privilegeCaptions + 1] = heading

    return heading
end

--- Docks one privilege row with its verdict, what the group would inherit, what decided it, and the click that changes it.
---@realm client
---@param page Panel
---@param group table
---@param privilege table
---@param parent? table The group's parent group.
---@param bEditable boolean
---@return Panel row
function PANEL:BuildPrivilegeRow(page, group, privilege, parent, bEditable)
    local state = marauth.usergroup:GetSyncedPrivilegeState(group, privilege.id)
    local pendingState, pendingExpires = marauth.usergroup:GetPendingPrivilegeState(group.uniqueID, privilege.id)
    local bInherited = inheritedVerdict(group, parent, privilege.id)
    local bHeld, reason = group:Explain(privilege.id)

    local row = page:Add("marauth.admin.privilege")
    row:Dock(TOP)
    row:SetInfo(marauth.language:Translate(privilege.name), marauth.language:Get("admin.panel.pair", reason, privilege.id))
    row:SetState(state, bInherited)
    row:SetReadOnly(!bEditable)
    row.privilegeID = privilege.id
    row.bHeld = bHeld
    row.shownState = pendingState or state

    if ( pendingState ) then
        row:SetPending(pendingState, pendingExpires)
    end

    kit.Stamp(page, row)

    local hint = marauth.language:Get("admin.panel.usergroups.hint", marauth.language:Get(bInherited and "admin.panel.usergroups.hint.allows" or "admin.panel.usergroups.hint.denies"), marauth.language:Get(bHeld and "admin.panel.usergroups.hint.allowed" or "admin.panel.usergroups.hint.denied"), reason)
    local body = marauth.language:Get(bEditable and "admin.panel.usergroups.tip.edit" or "admin.panel.usergroups.tip.readonly", hint)
    if ( privilege.description != "" ) then
        body = marauth.language:Get("admin.panel.usergroups.tip.described", body, marauth.language:Translate(privilege.description))
    end

    kit.Tip(row, marauth.language:Translate(privilege.name), body)

    if ( bEditable ) then
        row:SetCallback(function(nextState)
            row.shownState = nextState
            marauth.usergroup:SetPrivilegeState(group.uniqueID, privilege.id, nextState)
        end)
    end

    return row
end

--- Whether a row passes the text filter and the view chip, ignoring folding.
---@realm client
---@param row Panel
---@return boolean bMatches
function PANEL:RowMatches(row)
    local query = self.privilegeFilter
    if ( query != "" and string.find(row.privilegeHaystack, query, 1, true) == nil ) then return false end

    return passesView(row, self.privilegeView)
end

--- The ids of every privilege the filter and the view chip leave, optionally within one category, folded or not.
---@realm client
---@param page Panel
---@param category? string
---@return table privilegeIDs
function PANEL:GetFilteredPrivileges(page, category)
    local ids = {}

    for _, row in ipairs(page.privilegeRows or {}) do
        if ( category != nil and row.privilegeCategory != category ) then continue end
        if ( !self:RowMatches(row) ) then continue end

        ids[#ids + 1] = row.privilegeID
    end

    return ids
end

--- Shows only the privilege rows matching the filter and the chip under open categories, and only the headings that still have a match beneath them. A search opens folded categories.
---@realm client
---@param page Panel
function PANEL:ApplyPrivilegeFilter(page)
    local bSearching = self.privilegeFilter != ""
    local shown = {}

    for _, row in ipairs(page.privilegeRows or {}) do
        local bMatches = self:RowMatches(row)

        if ( bMatches and IsValid(row.privilegeCaption) ) then
            shown[row.privilegeCaption] = true
        end

        row:SetVisible(bMatches and ( bSearching or self.foldedCategories[row.privilegeCategory] != true ))
    end

    for _, caption in ipairs(page.privilegeCaptions or {}) do
        caption:SetVisible(shown[caption] == true)
        caption:SetFolded(!bSearching and self.foldedCategories[caption.privilegeCategory] == true)
    end

    page:GetCanvas():InvalidateLayout()
    page:InvalidateLayout()
end

function PANEL:GetEmptyText()
    if ( !marauth.usergroup.bReady ) then
        return marauth.language:Get("admin.panel.access.loading.title"), marauth.language:Get("admin.panel.usergroups.empty.loading")
    end

    if ( self.search != "" ) then
        return marauth.language:Get("admin.panel.access.nomatch.title"), marauth.language:Get("admin.panel.usergroups.empty.nomatch")
    end

    if ( self.filter == "config" ) then
        return marauth.language:Get("admin.panel.usergroups.empty.inline.title"), marauth.language:Get("admin.panel.usergroups.empty.inline")
    end

    return marauth.language:Get("admin.panel.empty.nothing"), marauth.language:Get("admin.panel.usergroups.empty.none")
end

--- Rewrites the registry's state line and readout.
---@realm client
function PANEL:RefreshStatus()
    local bReady = marauth.usergroup.bReady
    local meta, metaColor = marauth.language:Get("admin.panel.usergroups.status.loading"), MARAUTH_COLOR_WARNING

    if ( bReady ) then
        local drifted = 0

        for _, group in pairs(marauth.usergroup:GetAll()) do
            local differences = marauth.usergroup:DiffFromConfig(group)
            if ( istable(differences) and #differences > 0 ) then drifted = drifted + 1 end
        end

        meta = marauth.language:Get("admin.panel.usergroups.status.counts", table.Count(marauth.usergroup:GetAll()), drifted > 0 and marauth.language:Get("admin.panel.usergroups.status.drift", drifted) or marauth.language:Get("admin.panel.usergroups.status.match"), localImmunity())
        if ( MARAUTH_CONFIG_USERGROUP_STRICT == true ) then
            meta = marauth.language:Get("admin.panel.usergroups.status.strict", meta)
        end

        metaColor = nil
    end

    self.status:SetInfo(marauth.language:Get("admin.panel.usergroups.status.title"), bReady and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WARNING, marauth.language:Get("admin.panel.usergroups.status.body"), meta, metaColor)
    self.status:SetPulse(!bReady)
end

function PANEL:GetCount()
    if ( !marauth.usergroup.bReady ) then return nil end

    return table.Count(marauth.usergroup:GetAll())
end

--- Opens the first group once the split has a width, the way the section always opened, unless the split is folded, where opening a record would hide the list.
---@realm client
function PANEL:Think()
    if ( self.bAutoPicked or self.selectedKey != nil ) then return end

    local wide = self.split:GetWide()
    if ( wide <= 0 or wide != self:GetWide() or !marauth.usergroup.bReady ) then return end

    self.bAutoPicked = true
    if ( kit.IsCompact(wide) ) then return end

    local groups = self:GetEntries()
    if ( groups[1] ) then
        self:SelectEntry(groups[1].uniqueID)
    end
end

vgui.Register("marauth.admin.section.usergroups", PANEL, "marauth.admin.listview")
