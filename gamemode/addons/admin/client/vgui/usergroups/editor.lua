--- The dialogs behind the Usergroups section: create a group, edit its identity, and set its sandbox limits and tool list. All three send a partial update and let the server decide; the client-side guards here are there so a mistake is caught before it becomes a round trip, not because they are trusted.
---@realm client

local kit = marauth.kit

--- Seconds a privilege verdict is trusted over the server's copy when no answer comes back at all. The server answers every edit it receives, and the answer is what clears a verdict, so this only matters for an edit that never arrived.
MARAUTH_USERGROUP_PENDING_TIME = 15

--- Seconds privilege clicks are gathered before they go out as one edit. Kept above the net layer's per-message cooldown, so a quick run of clicks never has a send dropped.
MARAUTH_USERGROUP_EDIT_DELAY = 0.2

marauth.usergroup.pendingVerdicts = marauth.usergroup.pendingVerdicts or {}
marauth.usergroup.editToken = marauth.usergroup.editToken or 0

--- The verdict a group holds on a privilege in the server's last sync.
---@realm client
---@param group table
---@param privilegeID string
---@return number state One of the `MARAUTH_TRISTATE_*` constants.
function marauth.usergroup:GetSyncedPrivilegeState(group, privilegeID)
    if ( group.deny[privilegeID] == true ) then return MARAUTH_TRISTATE_DENY end
    if ( group.allow[privilegeID] == true ) then return MARAUTH_TRISTATE_ALLOW end

    return MARAUTH_TRISTATE_INHERIT
end

--- A verdict this client picked for a privilege that the server has not answered yet, with the time it stops being trusted.
---@realm client
---@param uniqueID string
---@param privilegeID string
---@return number|nil state
---@return number|nil expires `RealTime()` after which the server's copy wins again.
function marauth.usergroup:GetPendingPrivilegeState(uniqueID, privilegeID)
    local pending = self.pendingVerdicts[uniqueID]
    local entry = pending and pending[privilegeID]
    if ( !entry ) then return end

    if ( RealTime() > entry.expires ) then
        pending[privilegeID] = nil
        return
    end

    return entry.state, entry.expires
end

--- Drops every pending verdict carried by an edit the server has now answered, and any that waited past the fallback. The answer arrives after the sync the edit caused, because both travel on the same reliable channel, so once an edit is answered the synced registry already holds its outcome.
---@realm client
---@param token? number The answered edit's request number; nil only expires stale verdicts.
---@return boolean bChanged Whether any verdict was dropped.
function marauth.usergroup:SettlePendingVerdicts(token)
    local bChanged = false

    for uniqueID, pending in pairs(self.pendingVerdicts) do
        for privilegeID, entry in pairs(pending) do
            local bAnswered = isnumber(token) and isnumber(entry.token) and entry.token <= token

            if ( bAnswered or RealTime() > entry.expires or !istable(self:Get(uniqueID)) ) then
                pending[privilegeID] = nil
                bChanged = true
            end
        end

        if ( next(pending) == nil ) then
            self.pendingVerdicts[uniqueID] = nil
        end
    end

    return bChanged
end

--- Sends one group's synced allow/deny pair with every verdict still waiting on the server laid over it, and stamps those verdicts with the request number the server will echo back.
---@realm client
---@param uniqueID string Group id.
function marauth.usergroup:FlushPrivilegeEdit(uniqueID)
    local group = self:Get(uniqueID)
    local pending = self.pendingVerdicts[uniqueID]
    if ( !istable(group) or !istable(pending) ) then return end

    self.editToken = self.editToken + 1

    local allow = table.Copy(group.allow)
    local deny = table.Copy(group.deny)

    for privilegeID in pairs(pending) do
        local state = self:GetPendingPrivilegeState(uniqueID, privilegeID)
        if ( !state ) then continue end

        pending[privilegeID].token = self.editToken

        allow[privilegeID] = nil
        deny[privilegeID] = nil

        if ( state == MARAUTH_TRISTATE_ALLOW ) then allow[privilegeID] = true end
        if ( state == MARAUTH_TRISTATE_DENY ) then deny[privilegeID] = true end
    end

    local changes = { allow = allow, deny = deny }

    net.Start("marauth.usergroup.edit")
        net.WriteString(uniqueID)
        net.WriteTable(changes)
        net.WriteBool(self.editToken != nil)
        if ( self.editToken != nil ) then
            net.WriteUInt(self.editToken, 32)
        end
    net.SendToServer()
end

--- Sets one privilege on a group. The verdict shows at once and goes out with any other clicks made in the next moment as one edit. The whole allow/deny pair is sent rather than a delta, because the server sanitises them as a unit; it is built from the last sync plus every verdict still waiting on the server, so clicking faster than the server answers never sends a set that quietly undoes an earlier click.
---@realm client
---@param uniqueID string Group id.
---@param privilegeID string Privilege to change.
---@param state number One of the `MARAUTH_TRISTATE_*` constants.
function marauth.usergroup:SetPrivilegeState(uniqueID, privilegeID, state)
    if ( !istable(self:Get(uniqueID)) ) then return end

    self.pendingVerdicts[uniqueID] = self.pendingVerdicts[uniqueID] or {}
    self.pendingVerdicts[uniqueID][privilegeID] = {
        state = state,
        expires = RealTime() + MARAUTH_USERGROUP_PENDING_TIME,
    }

    timer.Create("marauth.usergroup.privilegeEdit." .. uniqueID, MARAUTH_USERGROUP_EDIT_DELAY, 1, function()
        marauth.usergroup:FlushPrivilegeEdit(uniqueID)
    end)
end

hook.Add("OnUsergroupsUpdated", "marauth.usergroup.pendingVerdicts", function()
    marauth.usergroup:SettlePendingVerdicts()
end)

hook.Add("OnUsergroupEditAnswered", "marauth.usergroup.pendingVerdicts", function(token)
    if ( !marauth.usergroup:SettlePendingVerdicts(token) ) then return end

    hook.Run("OnUsergroupPendingSettled")
end)

--- Docks a picker of every group, for choosing a parent.
---@realm client
---@param parent Panel
---@param exclude? string Group id to leave out, so a group cannot be offered itself as its own parent.
---@param getSelected fun(): string
---@param setSelected fun(id: string)
---@param bAllowNone? boolean Offer "Nothing" as well, for a group at the bottom of its ladder.
---@return Panel
local function inheritPicker(parent, exclude, getSelected, setSelected, bAllowNone)
    local entries = {}
    local groups = marauth.usergroup:GetSorted()

    if ( bAllowNone ) then
        entries[1] = {
            id = "",
            name = marauth.language:Get("admin.panel.usergroups.inherit.nothing"),
            description = marauth.language:Get("admin.panel.usergroups.inherit.nothing.body"),
        }
    end

    for i = 1, #groups do
        local group = groups[i]
        if ( group.uniqueID == exclude ) then continue end

        entries[#entries + 1] = {
            id = group.uniqueID,
            name = marauth.language:Translate(group.name),
            color = group:GetColor(),
            description = marauth.language:Get("admin.panel.usergroups.inherit.description", marauth.language:Translate(group.name)),
        }
    end

    return kit.ChoiceRow(parent, entries, {
        getSelected = getSelected,
        setSelected = setSelected,
    })
end

--- Whether the local player stands at the top tier.
---@realm client
---@return boolean bOwner
local function localIsOwner()
    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()
    if ( !IsValid(client) ) then return false end

    local group = client:GetUsergroupData()

    return istable(group) and group:IsOwner()
end

--- Docks a picker of the engine tiers the local player may hand out.
---@realm client
---@param parent Panel
---@param getSelected fun(): string
---@param setSelected fun(id: string)
---@return Panel
local function tierPicker(parent, getSelected, setSelected)
    local entries = {
        { id = MARAUTH_USERGROUP_ID_USER, name = marauth.language:Get("admin.panel.usergroups.tier.user.name"), description = marauth.language:Get("admin.panel.usergroups.tier.user.description") },
        { id = MARAUTH_USERGROUP_ID_ADMIN, name = marauth.language:Get("admin.panel.usergroups.tier.admin.name"), description = marauth.language:Get("admin.panel.usergroups.tier.admin.description") },
    }

    if ( localIsOwner() ) then
        entries[3] = { id = MARAUTH_USERGROUP_ID_SUPERADMIN, name = marauth.language:Get("admin.panel.usergroups.tier.superadmin.name"), description = marauth.language:Get("admin.panel.usergroups.tier.superadmin.description") }
    end

    return kit.ChoiceRow(parent, entries, {
        getSelected = getSelected,
        setSelected = setSelected,
    })
end

--- Raises the create-group dialog.
---@realm client
function marauth.usergroup:OpenCreateDialog()
    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.create.title"), ScreenScale(210), ScreenScale(230))

    local idEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.create.id"), marauth.language:Get("admin.panel.usergroups.create.id.placeholder"))
    local nameEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.name"), marauth.language:Get("admin.panel.usergroups.create.name.placeholder"))
    local immunityEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.immunity"), "40", marauth.language:Get("admin.panel.usergroups.field.immunity.tip"))

    local inherits = MARAUTH_USERGROUP_ID_USER
    local tier = MARAUTH_USERGROUP_ID_USER

    kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.field.inherits"))

    local picker = inheritPicker(modal, nil, function() return inherits end, function(id) inherits = id end)
    picker:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))

    kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.detail.tier"))

    local tiers = tierPicker(modal, function() return tier end, function(id) tier = id end)
    tiers:DockMargin(0, ScreenScale(1), 0, 0)

    local confirm = kit.Action(modal, marauth.language:Get("admin.panel.usergroups.create.confirm"), nil, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })
    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    confirm:SetCallback(function()
        local uniqueID = marauth.usergroup:SanitizeID(idEntry:GetValue())
        if ( !uniqueID ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.create.invalid"), 7, MARAUTH_TYPE_ERROR)
            return
        end

        net.Start("marauth.usergroup.create")
            net.WriteString(uniqueID)
            net.WriteString(string.Trim(nameEntry:GetValue() or ""))
            net.WriteString(inherits)
            net.WriteUInt(math.Clamp(math.floor(tonumber(immunityEntry:GetValue()) or 0), 0, 100), 8)
            net.WriteString(tier)
        net.SendToServer()

        modal:Close()
    end)
end

--- Raises the identity editor for an existing group.
---@realm client
---@param uniqueID string
function marauth.usergroup:OpenEditDialog(uniqueID)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.edit.title", group.uniqueID), ScreenScale(210), ScreenScale(250))

    local nameEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.name"), group.name)
    nameEntry:SetValue(group.name)

    local immunityEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.immunity"), tostring(group:GetImmunity()), marauth.language:Get("admin.panel.usergroups.field.immunity.tip"))
    immunityEntry:SetValue(tostring(group:GetImmunity()))

    local tagEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.tag"), marauth.language:Get("admin.panel.usergroups.field.tag.placeholder"))
    tagEntry:SetValue(group.tag or "")

    local colorEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.field.colour"), "255,255,255")
    local color = group:GetColor()
    colorEntry:SetValue(color.r .. "," .. color.g .. "," .. color.b)

    local inherits = group.inherits
    local tier = group:GetTier()
    local bBase = marauth.usergroup:IsValidTier(uniqueID)

    if ( uniqueID != MARAUTH_USERGROUP_ID_USER ) then
        kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.field.inherits"))

        local picker = inheritPicker(modal, uniqueID, function() return inherits end, function(id) inherits = id end, true)
        picker:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))
    end

    if ( !bBase ) then
        kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.detail.tier"))

        local tiers = tierPicker(modal, function() return tier end, function(id) tier = id end)
        tiers:DockMargin(0, ScreenScale(1), 0, 0)
    end

    local confirm = kit.Action(modal, marauth.language:Get("admin.panel.usergroups.edit.save"), nil, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })
    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    confirm:SetCallback(function()
        local changes = {
            name     = string.Trim(nameEntry:GetValue() or ""),
            immunity = math.Clamp(math.floor(tonumber(immunityEntry:GetValue()) or 0), 0, 100),
            tag      = string.Trim(tagEntry:GetValue() or ""),
        }

        if ( uniqueID != MARAUTH_USERGROUP_ID_USER and inherits != group.inherits ) then
            changes.inherits = inherits
        end

        if ( !bBase and tier != group:GetTier() ) then
            changes.tier = tier
        end

        local r, g, b = string.match(colorEntry:GetValue() or "", "^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
        if ( r ) then
            changes.color = { tonumber(r), tonumber(g), tonumber(b) }
        end

        net.Start("marauth.usergroup.edit")
            net.WriteString(uniqueID)
            net.WriteTable(changes)
            net.WriteBool(false)
        net.SendToServer()

        modal:Close()
    end)
end

--- Raises the sandbox limits and tool-list editor.
---@realm client
---@param uniqueID string
function marauth.usergroup:OpenLimitsDialog(uniqueID)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.limits.title", group.uniqueID), ScreenScale(200), ScreenScale(220))

    local body = modal:Add("marauth.kit.page")
    body:Dock(FILL)
    body:SetEdgePadding(0, ScreenScale(4))
    body:Body(marauth.language:Get("admin.panel.usergroups.limits.body"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")

    local entries = {}
    for i = 1, #MARAUTH_USERGROUP_LIMITS do
        local limit = MARAUTH_USERGROUP_LIMITS[i]
        local current = group.limits[limit.id]

        local entry = kit.Field(body, marauth.language:Translate(limit.name), marauth.language:Get("admin.panel.usergroups.limits.inherit"))
        entry:SetValue(isnumber(current) and tostring(current) or "")

        entries[limit.id] = entry
    end

    local toolAllow = kit.Field(body, marauth.language:Get("admin.panel.usergroups.limits.tools.allow"), marauth.language:Get("admin.panel.usergroups.limits.tools.allow.placeholder"))
    toolAllow:SetValue(table.concat(table.GetKeys(group.tools.allow or {}), ", "))

    local toolDeny = kit.Field(body, marauth.language:Get("admin.panel.usergroups.limits.tools.deny"), marauth.language:Get("admin.panel.usergroups.limits.tools.deny.placeholder"))
    toolDeny:SetValue(table.concat(table.GetKeys(group.tools.deny or {}), ", "))

    --- Splits a comma-separated tool list into the set shape the server stores.
    ---@realm client
    ---@param text string
    ---@return table set
    local function parseTools(text)
        local set = {}

        for _, mode in ipairs(string.Explode(",", text or "")) do
            mode = string.lower(string.Trim(mode))
            if ( mode == "" ) then continue end

            set[mode] = true
        end

        return set
    end

    local confirm = kit.Action(modal, marauth.language:Get("admin.panel.usergroups.limits.save"), nil, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })
    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    confirm:SetCallback(function()
        local limits = {}

        for limitID, entry in pairs(entries) do
            local raw = string.Trim(entry:GetValue() or "")
            if ( raw == "" ) then continue end

            limits[limitID] = math.floor(tonumber(raw) or 0)
        end

        local changes = {
            limits = limits,
            tools  = { allow = parseTools(toolAllow:GetValue()), deny = parseTools(toolDeny:GetValue()) },
        }

        net.Start("marauth.usergroup.edit")
            net.WriteString(uniqueID)
            net.WriteTable(changes)
            net.WriteBool(false)
        net.SendToServer()

        modal:Close()
    end)
end

-- ---------------------------------------------------------------------------
-- Bulk edits
-- ---------------------------------------------------------------------------

--- The local player, preferring the framework's cached handle.
---@realm client
---@return Player|nil client
local function localPlayer()
    return IsValid(marauth.client) and marauth.client or LocalPlayer()
end

--- Whether the local player may change a group's verdicts: they manage usergroups, the group is not the top tier, and they outrank it or stand at the top tier themselves.
---@realm client
---@param group table
---@return boolean bEditable
function marauth.usergroup:CanLocalEdit(group)
    local client = localPlayer()
    if ( !IsValid(client) or !istable(group) ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_MANAGE_USERGROUPS) ) then return false end
    if ( localIsOwner() ) then return true end

    return group:GetImmunity() < client:GetImmunity()
end

--- The verdict a group shows for a privilege right now: one still waiting on the server, else the one in the last sync.
---@realm client
---@param group table
---@param privilegeID string
---@return number state One of the `MARAUTH_TRISTATE_*` constants.
function marauth.usergroup:GetShownPrivilegeState(group, privilegeID)
    local pending = self:GetPendingPrivilegeState(group.uniqueID, privilegeID)
    if ( pending ) then return pending end

    return self:GetSyncedPrivilegeState(group, privilegeID)
end

--- Sets one verdict on many privileges of a group, gathered into a single edit the same way quick clicks are. Allow is skipped for any privilege the local player does not hold, since the server would refuse those anyway. Fires `OnUsergroupPendingChanged(uniqueID)` so open views redraw at once.
---@realm client
---@param uniqueID string Group id.
---@param privilegeIDs table Array of privilege ids.
---@param state number One of the `MARAUTH_TRISTATE_*` constants.
---@return number changed Verdicts sent.
---@return number skipped Grants left out because the local player does not hold them.
function marauth.usergroup:SetPrivilegeStates(uniqueID, privilegeIDs, state)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return 0, 0 end

    local client = localPlayer()
    local changed, skipped = 0, 0

    for i = 1, #privilegeIDs do
        local privilegeID = privilegeIDs[i]
        if ( self:GetShownPrivilegeState(group, privilegeID) == state ) then continue end

        if ( state == MARAUTH_TRISTATE_ALLOW and IsValid(client) and !client:HasPrivilege(privilegeID) ) then
            skipped = skipped + 1
            continue
        end

        self:SetPrivilegeState(uniqueID, privilegeID, state)
        changed = changed + 1
    end

    if ( changed > 0 ) then
        hook.Run("OnUsergroupPendingChanged", uniqueID)
    end

    return changed, skipped
end

--- The word a verdict is shown as on buttons and in confirmations.
---@realm client
---@param state number
---@return string word
local function verdictWord(state)
    if ( state == MARAUTH_TRISTATE_ALLOW ) then return marauth.language:Get("admin.panel.usergroups.verdict.allow") end
    if ( state == MARAUTH_TRISTATE_DENY ) then return marauth.language:Get("admin.panel.usergroups.verdict.deny") end

    return marauth.language:Get("admin.panel.usergroups.verdict.inherit")
end

--- Applies one verdict to many privileges, asking first when more than a handful would change, and says what it did.
---@realm client
---@param uniqueID string Group id.
---@param privilegeIDs table Array of privilege ids the action covers.
---@param state number One of the `MARAUTH_TRISTATE_*` constants.
---@param scope string What the ids are, for the confirmation, such as "Moderation" or "the filtered list".
function marauth.usergroup:ConfirmBulk(uniqueID, privilegeIDs, state, scope)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local pending = {}
    for i = 1, #privilegeIDs do
        if ( self:GetShownPrivilegeState(group, privilegeIDs[i]) != state ) then
            pending[#pending + 1] = privilegeIDs[i]
        end
    end

    local word = verdictWord(state)
    scope = marauth.language:Translate(scope)

    if ( #pending == 0 ) then
        marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.bulk.already", scope, word, marauth.language:Translate(group.name)), 5, MARAUTH_TYPE_INFO)
        return
    end

    local function apply()
        local changed, skipped = self:SetPrivilegeStates(uniqueID, pending, state)

        if ( skipped > 0 ) then
            marauth.notifications:Add(marauth.language:GetPlural("admin.panel.usergroups.bulk.skipped", skipped, changed, word), 7, MARAUTH_TYPE_ERROR)
        end
    end

    if ( #pending <= 5 ) then
        apply()
        return
    end

    local accent = state == MARAUTH_TRISTATE_DENY and MARAUTH_COLOR_ERROR or ( state == MARAUTH_TRISTATE_ALLOW and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE )

    kit.Confirm(marauth.language:Get("admin.panel.usergroups.bulk.title", word, #pending), marauth.language:Get("admin.panel.usergroups.bulk.confirm", #pending, scope, word, marauth.language:Translate(group.name)), word, accent, apply)
end

--- Asks, then removes every Allow and Deny a group holds of its own, so it inherits everything again.
---@realm client
---@param uniqueID string
function marauth.usergroup:ConfirmClearVerdicts(uniqueID)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local count = table.Count(group.allow or {}) + table.Count(group.deny or {})

    kit.Confirm(marauth.language:Get("admin.panel.usergroups.action.clear"), marauth.language:Get("admin.panel.usergroups.clear.body", count, marauth.language:Translate(group.name)), marauth.language:Get("admin.panel.usergroups.clear.confirm"), MARAUTH_COLOR_ERROR, function()
        self.pendingVerdicts[uniqueID] = nil

        local changes = { allow = {}, deny = {} }

        net.Start("marauth.usergroup.edit")
            net.WriteString(uniqueID)
            net.WriteTable(changes)
            net.WriteBool(false)
        net.SendToServer()
    end)
end

--- Asks, then puts a group back to its configured definition.
---@realm client
---@param uniqueID string
function marauth.usergroup:ConfirmResetToConfig(uniqueID)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local differences, delta = self:DiffFromConfig(group)
    if ( !istable(differences) ) then return end

    local names = {}

    for i = 1, #differences do
        names[i] = marauth.language:Translate(differences[i])
    end

    local parts = table.concat(names, ", ")
    if ( delta > 0 ) then
        parts = marauth.language:GetPlural("admin.panel.usergroups.reset.delta", delta, parts)
    end

    kit.Confirm(marauth.language:Get("admin.panel.usergroups.action.reset"), marauth.language:Get("admin.panel.usergroups.reset.body", marauth.language:Translate(group.name), parts), marauth.language:Get("admin.panel.usergroups.reset.confirm"), MARAUTH_COLOR_WARNING, function()
        self.pendingVerdicts[uniqueID] = nil

        net.Start("marauth.usergroup.resetConfig")
            net.WriteString(uniqueID)
        net.SendToServer()
    end)
end

--- Asks, then rewrites every group from the config. Groups the config does not describe are deleted, and anyone in one drops to User.
---@realm client
function marauth.usergroup:ConfirmResetAll()
    local orphans = {}

    for _, group in ipairs(self:GetSorted()) do
        if ( !self:GetConfigSeed(group.uniqueID) ) then
            orphans[#orphans + 1] = marauth.language:Translate(group.name)
        end
    end

    local body = marauth.language:Get("admin.panel.usergroups.resetall.body")
    if ( #orphans > 0 ) then
        body = marauth.language:Get("admin.panel.usergroups.resetall.orphans", table.concat(orphans, ", "))
    end

    kit.Confirm(marauth.language:Get("admin.panel.usergroups.action.resetall"), body, marauth.language:Get("admin.panel.usergroups.resetall.confirm"), MARAUTH_COLOR_ERROR, function()
        self.pendingVerdicts = {}
        marauth.command:Send("/groupreset confirm")
    end)
end

-- ---------------------------------------------------------------------------
-- Copy verdicts from another group
-- ---------------------------------------------------------------------------

--- Raises the dialog that copies another group's own verdicts into this one.
---@realm client
---@param uniqueID string The group being written to.
function marauth.usergroup:OpenCopyDialog(uniqueID)
    local group = self:Get(uniqueID)
    if ( !istable(group) ) then return end

    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.copy.title", marauth.language:Translate(group.name)), ScreenScale(220), ScreenScale(190))

    kit.Body(modal, marauth.language:Get("admin.panel.usergroups.copy.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local source = nil
    local mode = "merge"
    local entries = {}

    for _, other in ipairs(self:GetSorted()) do
        if ( other.uniqueID == uniqueID or other:IsOwner() ) then continue end

        local count = table.Count(other.allow or {}) + table.Count(other.deny or {})

        entries[#entries + 1] = {
            id = other.uniqueID,
            name = marauth.language:Translate(other.name),
            color = other:GetColor(),
            description = marauth.language:GetPlural("admin.panel.usergroups.copy.count", count),
        }
    end

    kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.copy.from"))

    local picker = kit.ChoiceRow(modal, entries, {
        getSelected = function() return source end,
        setSelected = function(id) source = id end,
    })

    picker:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))

    kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.copy.how"))

    local modes = kit.ChoiceRow(modal, {
        { id = "merge", name = marauth.language:Get("admin.panel.usergroups.copy.merge.name"), description = marauth.language:Get("admin.panel.usergroups.copy.merge.description") },
        { id = "replace", name = marauth.language:Get("admin.panel.usergroups.copy.replace.name"), description = marauth.language:Get("admin.panel.usergroups.copy.replace.description") },
    }, {
        getSelected = function() return mode end,
        setSelected = function(id) mode = id end,
    })

    modes:DockMargin(0, ScreenScale(1), 0, 0)

    local confirm = kit.Action(modal, marauth.language:Get("admin.panel.usergroups.copy.confirm"), nil, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })
    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    confirm:SetCallback(function()
        local from = self:Get(source)
        if ( !istable(from) ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.copy.pick"), 5, MARAUTH_TYPE_ERROR)
            return
        end

        local allow = mode == "replace" and {} or table.Copy(group.allow or {})
        local deny = mode == "replace" and {} or table.Copy(group.deny or {})

        for privilegeID, value in pairs(from.allow or {}) do
            if ( value != true ) then continue end

            allow[privilegeID] = true
            deny[privilegeID] = nil
        end

        for privilegeID, value in pairs(from.deny or {}) do
            if ( value != true ) then continue end

            deny[privilegeID] = true
            allow[privilegeID] = nil
        end

        self.pendingVerdicts[uniqueID] = nil

        local changes = { allow = allow, deny = deny }

        net.Start("marauth.usergroup.edit")
            net.WriteString(uniqueID)
            net.WriteTable(changes)
            net.WriteBool(false)
        net.SendToServer()

        modal:Close()
    end)
end

-- ---------------------------------------------------------------------------
-- Access checker
-- ---------------------------------------------------------------------------

-- Most privileges the checker lists at once; a narrower filter shows the rest.
local CHECKER_LIMIT = 80

--- Finds a connected player by part of their name or their SteamID.
---@realm client
---@param text string
---@return Player|nil client
local function findPlayer(text)
    text = string.lower(string.Trim(text or ""))
    if ( text == "" ) then return nil end

    for _, client in player.Iterator() do
        if ( client:SteamID64() == text or string.lower(client:SteamID()) == text ) then return client end
    end

    for _, client in player.Iterator() do
        if ( string.find(string.lower(client:Nick()), text, 1, true) ) then return client end
    end

    return nil
end

--- Raises the access checker: pick a group or an online player and a privilege filter, and read what they hold and why.
---@realm client
---@param groupID? string Group to start on; defaults to the local player's.
function marauth.usergroup:OpenAccessChecker(groupID)
    local client = localPlayer()
    local subject = groupID or ( IsValid(client) and client:GetEffectiveUserGroup() ) or MARAUTH_USERGROUP_ID_USER
    local subjectPlayer = nil
    local needle = ""

    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.action.check"), ScreenScale(250), ScreenScale(300))

    local entries = {}
    for _, group in ipairs(self:GetSorted()) do
        entries[#entries + 1] = { id = group.uniqueID, name = marauth.language:Translate(group.name), color = group:GetColor() }
    end

    local results

    local function refresh()
        if ( !IsValid(results) ) then return end

        local group = IsValid(subjectPlayer) and subjectPlayer:GetUsergroupData() or self:Get(subject)
        results:Reset(true)

        if ( !istable(group) ) then
            results:Empty(marauth.language:Get("admin.panel.usergroups.checker.nogroup.title"), marauth.language:Get("admin.panel.usergroups.checker.nogroup.body"))
            return
        end

        local privileges = self:GetPrivileges()
        local held, staff = 0, 0

        for i = 1, #privileges do
            if ( privileges[i].minAccess == MARAUTH_USERGROUP_ID_USER ) then continue end

            staff = staff + 1
            if ( group:HasPrivilege(privileges[i].id) ) then held = held + 1 end
        end

        local who = IsValid(subjectPlayer) and marauth.language:Get("admin.panel.usergroups.checker.resolves", subjectPlayer:Nick(), marauth.language:Translate(group.name)) or marauth.language:Translate(group.name)
        results:Body(marauth.language:Get("admin.panel.usergroups.checker.summary", who, group:GetTier(), held, staff), MARAUTH_COLOR_WHITE_60, "marauth.kit.small")

        local shown = 0

        for i = 1, #privileges do
            local privilege = privileges[i]
            local category = self:GetPrivilegeCategory(privilege)

            if ( needle != "" and !string.find(string.lower(privilege.name .. " " .. marauth.language:Translate(privilege.name) .. " " .. privilege.id .. " " .. category .. " " .. marauth.language:Translate(category)), needle, 1, true) ) then continue end

            shown = shown + 1
            if ( shown > CHECKER_LIMIT ) then continue end

            local bHas, reason = group:Explain(privilege.id)

            results:Row(marauth.language:Translate(privilege.name), marauth.language:Get("admin.panel.pair", reason, privilege.id), {
                accent = bHas and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WHITE_30,
                meta = marauth.language:Get(bHas and "admin.panel.usergroups.checker.allowed" or "admin.panel.usergroups.checker.denied"),
            })
        end

        if ( shown == 0 ) then
            results:Empty(marauth.language:Get("admin.panel.access.nomatch.title"), marauth.language:Get("admin.panel.usergroups.checker.nomatch"))
        elseif ( shown > CHECKER_LIMIT ) then
            results:Body(marauth.language:Get("admin.panel.usergroups.checker.showing", CHECKER_LIMIT, shown), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        end
    end

    kit.Caption(modal, marauth.language:Get("admin.panel.usergroups.checker.group"))

    local picker = kit.ChoiceRow(modal, entries, {
        getSelected = function() return !IsValid(subjectPlayer) and subject or nil end,
        setSelected = function(id)
            subject = id
            subjectPlayer = nil
            refresh()
        end,
    })

    picker:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))

    local playerEntry = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.checker.player"), marauth.language:Get("admin.panel.usergroups.checker.player.placeholder"), marauth.language:Get("admin.panel.usergroups.checker.player.tip"))
    playerEntry:SetUpdateOnType(true)

    playerEntry.OnValueChange = function(_, value)
        subjectPlayer = findPlayer(value)
        refresh()
    end

    local search = kit.Search(modal, marauth.language:Get("admin.panel.usergroups.filter.placeholder"), function(text)
        needle = string.lower(text)
        refresh()
    end)

    kit.Tip(search, marauth.language:Get("admin.panel.usergroups.filter.tip.title"), marauth.language:Get("admin.panel.usergroups.checker.filter.tip"))

    results = modal:Add("marauth.kit.page")
    results:Dock(FILL)
    results:SetEdgePadding(0, ScreenScale(4))

    refresh()
end

-- ---------------------------------------------------------------------------
-- Ladder matrix
-- ---------------------------------------------------------------------------

--- A short column label for a group: its chat tag when it has a short one, else the initials of its name.
---@realm client
---@param group table
---@return string label
local function shortLabel(group)
    if ( isstring(group.tag) and group.tag != "" and utf8.len(group.tag) <= 4 ) then return string.upper(group.tag) end

    local initials = ""
    for word in string.gmatch(marauth.language:Translate(group.name or group.uniqueID), "%S+") do
        initials = initials .. string.sub(word, 1, 1)
    end

    return string.upper(string.sub(initials, 1, 3))
end

--- The verdict a seed holds on a privilege, for marking cells that drifted from the config.
---@realm client
---@param seed table
---@param privilegeID string
---@return number state
local function seedState(seed, privilegeID)
    if ( istable(seed.deny) and seed.deny[privilegeID] == true ) then return MARAUTH_TRISTATE_DENY end
    if ( istable(seed.allow) and seed.allow[privilegeID] == true ) then return MARAUTH_TRISTATE_ALLOW end

    return MARAUTH_TRISTATE_INHERIT
end

---@class marauth.admin.matrixRow : Panel
--- One privilege across every group: the name on the left, then a cell per group showing whether that group holds it, whether the group decides it itself, and whether that verdict differs from the config. Clicking a cell cycles that group's verdict.
local MATRIX_ROW = {}

function MATRIX_ROW:Init()
    self:SetTall(ScreenScale(10))
    self:SetCursor("hand")
end

function MATRIX_ROW:Think()
    local matrix = self.matrix
    if ( !IsValid(matrix) ) then return end

    if ( self:IsHovered() ) then
        matrix:SetHover(self, matrix:GetColumnAt(self:CursorPos()))
    elseif ( matrix.hoverRow == self ) then
        matrix:SetHover(nil, nil)
    end
end

function MATRIX_ROW:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    local matrix = self.matrix
    if ( !IsValid(matrix) ) then return end

    local column = matrix:GetColumnAt(self:CursorPos())
    if ( !column ) then return end

    matrix:CycleCell(self.privilege, matrix.groups[column])
end

function MATRIX_ROW:Paint(width, height)
    local matrix = self.matrix
    if ( !IsValid(matrix) or !istable(self.privilege) ) then return end

    local privilegeID = self.privilege.id
    local bRowHovered = matrix.hoverRow == self

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_05)

    if ( bRowHovered ) then
        marauth.render.Draw(0, 0, 0, width, height, MARAUTH_COLOR_WHITE_05)
    end

    local labelColor = self.privilege.minAccess == MARAUTH_USERGROUP_ID_USER and MARAUTH_COLOR_WHITE_40 or MARAUTH_COLOR_WHITE_80
    draw.SimpleText(kit.Ellipsize(marauth.language:Translate(self.privilege.name), "marauth.kit.small", matrix.labelWide - ScreenScale(5)), "marauth.kit.small", ScreenScale(2), height / 2, labelColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local size = math.max(4, math.floor(math.min(matrix.cellWide, height) * 0.5))
    local pulse = 0.55 + 0.45 * math.abs(math.sin(RealTime() * 5))
    local holds = matrix.cells[privilegeID] or {}

    for i = 1, #matrix.groups do
        local group = matrix.groups[i]
        local centre = matrix.cellsLeft + ( i - 0.5 ) * matrix.cellWide
        local x = math.floor(centre - size / 2)
        local y = math.floor(height / 2 - size / 2)

        if ( bRowHovered and matrix.hoverColumn == i ) then
            marauth.render.Draw(0, math.floor(centre - matrix.cellWide / 2), 0, math.floor(matrix.cellWide), height, MARAUTH_COLOR_WHITE_10)
        end

        local bPending = marauth.usergroup:GetPendingPrivilegeState(group.uniqueID, privilegeID) != nil
        local state = marauth.usergroup:GetShownPrivilegeState(group, privilegeID)

        if ( group:IsOwner() ) then
            marauth.render.Draw(0, x, y, size, size, MARAUTH_COLOR_WHITE_20)
        elseif ( holds[group.uniqueID] ) then
            marauth.render.Draw(0, x, y, size, size, ColorAlpha(MARAUTH_COLOR_WHITE, bPending and 180 * pulse or 180))
        else
            marauth.render.DrawOutlined(0, x, y, size, size, MARAUTH_COLOR_WHITE_10, 1)
        end

        if ( state == MARAUTH_TRISTATE_ALLOW ) then
            marauth.render.DrawOutlined(0, x - 2, y - 2, size + 4, size + 4, ColorAlpha(MARAUTH_COLOR_SUCCESS, bPending and 230 * pulse or 230), 1)
        elseif ( state == MARAUTH_TRISTATE_DENY ) then
            marauth.render.DrawOutlined(0, x - 2, y - 2, size + 4, size + 4, ColorAlpha(MARAUTH_COLOR_ERROR, bPending and 230 * pulse or 230), 1)
        end

        local seed = matrix.seeds[group.uniqueID]
        if ( seed and seedState(seed, privilegeID) != state ) then
            marauth.render.Draw(0, x + size + 1, y - 3, 2, 2, MARAUTH_COLOR_WARNING)
        end
    end
end

vgui.Register("marauth.admin.matrixRow", MATRIX_ROW, "Panel")

---@class marauth.admin.matrixCategory : Panel
--- A category heading inside the matrix. Clicking it folds the category.
local MATRIX_CATEGORY = {}

function MATRIX_CATEGORY:Init()
    self:SetTall(ScreenScale(11))
    self:SetCursor("hand")
end

function MATRIX_CATEGORY:OnMousePressed(code)
    if ( code != MOUSE_LEFT or !IsValid(self.matrix) ) then return end

    self.matrix:ToggleCategory(self.category)
end

function MATRIX_CATEGORY:Paint(width, height)
    if ( !IsValid(self.matrix) ) then return end

    local frac = kit.Hover(self, self:IsHovered())
    local bFolded = self.matrix.folded[self.category] == true

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    draw.SimpleText(bFolded and "+" or "-", "marauth.kit.meta", ScreenScale(2.5), height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 110, 220)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(self.title or "", "marauth.kit.meta", ScreenScale(6), height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 150, 235)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.matrixCategory", MATRIX_CATEGORY, "Panel")

---@class marauth.admin.matrix : EditablePanel
--- The whole ladder at once: every privilege down the side, every group across the top, highest immunity first. A filled cell means the group holds the privilege; a green or red edge means the group decides it itself; a small amber mark means that verdict differs from the config. Clicking a cell cycles the group's own verdict through Inherit, Allow and Deny.
local MATRIX = {}

function MATRIX:Init()
    kit.KeepDockOrder(self)

    self.filter = "staff"
    self.needle = ""
    self.folded = {}
    self.cells = {}
    self.seeds = {}
    self.rows = {}
    self.categoryRows = {}
    self.hooks = {}
    self.labelWide = ScreenScale(120)
    self.cellWide = ScreenScale(14)
    self.cellsLeft = self.labelWide
    self.groups = marauth.usergroup:GetSorted()

    self.search = kit.Search(self, marauth.language:Get("admin.panel.usergroups.filter.placeholder"), function(text)
        self.needle = string.lower(text)
        self:ApplyFilter()
    end)

    kit.Tip(self.search, marauth.language:Get("admin.panel.usergroups.filter.tip.title"), marauth.language:Get("admin.panel.usergroups.checker.filter.tip"))

    self.chips = kit.ChoiceRow(self, {
        { id = "staff", name = marauth.language:Get("admin.panel.usergroups.matrix.staff.name"), description = marauth.language:Get("admin.panel.usergroups.matrix.staff.body") },
        { id = "all", name = marauth.language:Get("admin.panel.usergroups.matrix.all.name"), description = marauth.language:Get("admin.panel.usergroups.matrix.all.body") },
        { id = "owner", name = marauth.language:Get("admin.panel.usergroups.matrix.owner.name"), description = marauth.language:Get("admin.panel.usergroups.matrix.owner.body") },
        { id = "config", name = marauth.language:Get("admin.panel.usergroups.matrix.config.name"), description = marauth.language:Get("admin.panel.usergroups.matrix.config.body") },
    }, {
        getSelected = function() return self.filter end,
        setSelected = function(id)
            self.filter = id
            self:ApplyFilter()
        end,
    })

    self.header = self:Add("Panel")
    self.header:Dock(TOP)
    self.header:SetTall(ScreenScale(14))

    self.header.Paint = function(panel, width, height)
        self:PaintHeader(panel, width, height)
    end

    self.header.Think = function(panel)
        if ( panel:IsHovered() ) then
            self.hoverHeader = self:GetColumnAt(panel:CursorPos())
        else
            self.hoverHeader = nil
        end
    end

    self.readout = self:Add("Panel")
    self.readout:Dock(BOTTOM)
    self.readout:SetTall(ScreenScale(13))

    self.readout.Paint = function(panel, width, height)
        self:PaintReadout(panel, width, height)
    end

    self.scroll = self:Add("marauth.kit.scroll")
    self.scroll:Dock(FILL)

    for _, event in ipairs({ "OnUsergroupsUpdated", "OnUsergroupPendingSettled", "OnUsergroupPendingChanged" }) do
        local id = "marauth.admin.matrix." .. tostring(self)
        self.hooks[event] = id

        hook.Add(event, id, function()
            if ( !IsValid(self) ) then
                hook.Remove(event, id)
                return
            end

            self:RefreshCells()
        end)
    end

    self:BuildRows()
    self:RefreshCells()
end

function MATRIX:OnRemove()
    for event, id in pairs(self.hooks) do
        hook.Remove(event, id)
    end
end

function MATRIX:PerformLayout(width, height)
    local count = math.max(1, #self.groups)
    local inner = width - ScreenScale(4)

    self.labelWide = math.Clamp(math.floor(inner * 0.36), ScreenScale(80), ScreenScale(170))
    self.cellWide = math.Clamp(( inner - self.labelWide ) / count, ScreenScale(8), ScreenScale(26))
    self.cellsLeft = self.labelWide
end

--- The group column under a local x position, if any.
---@realm client
---@param x number
---@return number|nil column
function MATRIX:GetColumnAt(x)
    if ( x < self.cellsLeft ) then return nil end

    local column = math.floor(( x - self.cellsLeft ) / self.cellWide) + 1
    if ( column < 1 or column > #self.groups ) then return nil end

    return column
end

--- Records which cell the cursor is over, for the readout and the hover wash.
---@realm client
---@param row? Panel
---@param column? number
function MATRIX:SetHover(row, column)
    self.hoverRow = row
    self.hoverColumn = column
end

--- Builds a heading and a row for every privilege, in editor order. Visibility is decided afterwards by `ApplyFilter`.
---@realm client
function MATRIX:BuildRows()
    for _, child in ipairs(self.scroll:GetCanvas():GetChildren()) do
        child:Remove()
    end

    self.rows = {}
    self.categoryRows = {}

    local privileges = marauth.usergroup:GetPrivileges()
    local lastCategory = nil

    for i = 1, #privileges do
        local privilege = privileges[i]
        local category = marauth.usergroup:GetPrivilegeCategory(privilege)

        if ( category != lastCategory ) then
            lastCategory = category

            local heading = self.scroll:Add("marauth.admin.matrixCategory")
            heading:Dock(TOP)
            heading.matrix = self
            heading.category = category
            heading.title = kit.Spaced(marauth.language:Translate(category))
            self.categoryRows[#self.categoryRows + 1] = heading
        end

        local row = self.scroll:Add("marauth.admin.matrixRow")
        row:Dock(TOP)
        row.matrix = self
        row.privilege = privilege
        row.category = category
        row.haystack = string.lower(privilege.name .. " " .. marauth.language:Translate(privilege.name) .. " " .. privilege.id .. " " .. category .. " " .. marauth.language:Translate(category))
        self.rows[#self.rows + 1] = row
    end
end

--- Recomputes which group holds which privilege and what the config says, then reapplies the filter. Called on open and after every sync, never per frame.
---@realm client
function MATRIX:RefreshCells()
    self.groups = marauth.usergroup:GetSorted()
    self.cells = {}
    self.seeds = {}

    for i = 1, #self.groups do
        local group = self.groups[i]
        self.seeds[group.uniqueID] = marauth.usergroup:GetConfigSeed(group.uniqueID)
    end

    for i = 1, #self.rows do
        local privilegeID = self.rows[i].privilege.id
        local holds = {}

        for j = 1, #self.groups do
            local group = self.groups[j]
            holds[group.uniqueID] = group:HasPrivilege(privilegeID)
        end

        self.cells[privilegeID] = holds
    end

    self:InvalidateLayout()
    self:ApplyFilter()
end

--- Whether a privilege passes the chip filter.
---@realm client
---@param privilege table
---@return boolean bPasses
function MATRIX:PassesFilter(privilege)
    if ( self.filter == "all" ) then return true end
    if ( privilege.minAccess == MARAUTH_USERGROUP_ID_USER ) then return false end
    if ( self.filter == "staff" ) then return true end

    local holds = self.cells[privilege.id] or {}

    if ( self.filter == "owner" ) then
        for j = 1, #self.groups do
            local group = self.groups[j]
            if ( !group:IsOwner() and holds[group.uniqueID] ) then return false end
        end

        return true
    end

    for j = 1, #self.groups do
        local group = self.groups[j]
        local seed = self.seeds[group.uniqueID]

        if ( seed and seedState(seed, privilege.id) != marauth.usergroup:GetShownPrivilegeState(group, privilege.id) ) then return true end
    end

    return false
end

--- Shows the rows that match the search and the chip, under headings that still have a row beneath them. A search unfolds everything it matches.
---@realm client
function MATRIX:ApplyFilter()
    local shownCategories = {}
    local bSearching = self.needle != ""

    for i = 1, #self.rows do
        local row = self.rows[i]
        local bMatches = ( !bSearching or string.find(row.haystack, self.needle, 1, true) != nil ) and self:PassesFilter(row.privilege)

        if ( bMatches ) then
            shownCategories[row.category] = true
        end

        row:SetVisible(bMatches and ( bSearching or self.folded[row.category] != true ))
    end

    for i = 1, #self.categoryRows do
        local heading = self.categoryRows[i]
        heading:SetVisible(shownCategories[heading.category] == true)
    end

    self.scroll:GetCanvas():InvalidateLayout()
    self.scroll:InvalidateLayout()
end

--- Folds or unfolds a category.
---@realm client
---@param category string
function MATRIX:ToggleCategory(category)
    self.folded[category] = !self.folded[category] or nil
    self:ApplyFilter()
end

--- Cycles one group's own verdict on a privilege through Inherit, Allow and Deny, skipping Allow when the local player could not grant it.
---@realm client
---@param privilege table
---@param group table
function MATRIX:CycleCell(privilege, group)
    if ( !istable(privilege) or !istable(group) ) then return end

    if ( group:IsOwner() ) then
        marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.matrix.owner.notice", marauth.language:Translate(group.name)), 5, MARAUTH_TYPE_INFO)
        return
    end

    if ( !marauth.usergroup:CanLocalEdit(group) ) then
        marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.matrix.cannotedit", marauth.language:Translate(group.name)), 5, MARAUTH_TYPE_ERROR)
        return
    end

    local state = ( marauth.usergroup:GetShownPrivilegeState(group, privilege.id) + 1 ) % 3
    local client = localPlayer()

    if ( state == MARAUTH_TRISTATE_ALLOW and IsValid(client) and !client:HasPrivilege(privilege.id) ) then
        state = MARAUTH_TRISTATE_DENY
    end

    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
    marauth.usergroup:SetPrivilegeState(group.uniqueID, privilege.id, state)
end

function MATRIX:PaintHeader(panel, width, height)
    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    draw.SimpleText(kit.Spaced(marauth.language:Get("admin.panel.usergroups.matrix.privilege")), "marauth.kit.meta", ScreenScale(2), height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    for i = 1, #self.groups do
        local group = self.groups[i]
        local centre = self.cellsLeft + ( i - 0.5 ) * self.cellWide
        local color = group:GetColor()
        local bHovered = self.hoverHeader == i or self.hoverColumn == i

        draw.SimpleText(shortLabel(group), "marauth.kit.meta", centre, height * 0.42, ColorAlpha(color, bHovered and 255 or 190), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        marauth.render.Draw(0, math.floor(centre - self.cellWide * 0.3), height - 3, math.floor(self.cellWide * 0.6), 1, ColorAlpha(color, bHovered and 255 or 120))
    end
end

function MATRIX:PaintReadout(panel, width, height)
    kit.Rule(0, 0, width, MARAUTH_COLOR_WHITE_10)

    local text = marauth.language:Get("admin.panel.usergroups.matrix.readout")
    local color = MARAUTH_COLOR_WHITE_40

    local column = self.hoverColumn or self.hoverHeader
    local group = column and self.groups[column] or nil

    if ( istable(group) and IsValid(self.hoverRow) and istable(self.hoverRow.privilege) ) then
        local privilege = self.hoverRow.privilege
        local bHas, reason = group:Explain(privilege.id)

        text = marauth.language:Get("admin.panel.usergroups.matrix.cell", marauth.language:Translate(group.name), marauth.language:Translate(privilege.name), marauth.language:Get(bHas and "admin.panel.usergroups.matrix.allowed" or "admin.panel.usergroups.matrix.denied"), reason)
        color = bHas and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_WHITE_60
    elseif ( istable(group) ) then
        text = marauth.language:Get("admin.panel.usergroups.matrix.group", marauth.language:Translate(group.name), group:GetTier(), group:GetImmunity(), group.inherits != "" and group.inherits or marauth.language:Get("admin.panel.usergroups.nothing"))
        color = MARAUTH_COLOR_WHITE_80
    end

    draw.SimpleText(kit.Ellipsize(text, "marauth.kit.small", width - ScreenScale(4)), "marauth.kit.small", ScreenScale(2), height / 2 + 1, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.matrix", MATRIX, "EditablePanel")

--- Raises the ladder matrix over the panel.
---@realm client
function marauth.usergroup:OpenMatrix()
    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.action.matrix"), math.min(ScrW() * 0.94, ScreenScale(560)), ScrH() * 0.9)

    local matrix = modal:Add("marauth.admin.matrix")
    matrix:Dock(FILL)
end
