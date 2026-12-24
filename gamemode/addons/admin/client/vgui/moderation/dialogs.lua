--- Dialogs the Records section raises: issuing a sanction, lifting a restriction, striking a record off, and one record read in full. Every one of them sends a request and closes; the answer comes back as a notification, and the open profile refreshes itself when the server reports the change.
---@realm client

local moderation = marauth.admin.moderation
local kit = marauth.kit

--- How each status reads on a record and the colour it carries.
local STATUSES = {
    [MARAUTH_MODERATION_STATUS_ACTIVE]   = { label = "admin.panel.moderation.status.active", color = MARAUTH_COLOR_ERROR },
    [MARAUTH_MODERATION_STATUS_EXPIRED]  = { label = "admin.panel.moderation.status.ended",  color = MARAUTH_COLOR_WHITE_40 },
    [MARAUTH_MODERATION_STATUS_LIFTED]   = { label = "admin.panel.moderation.status.lifted", color = MARAUTH_COLOR_WHITE_40 },
    [MARAUTH_MODERATION_STATUS_VOIDED]   = { label = "admin.panel.moderation.status.struck", color = MARAUTH_COLOR_WHITE_40 },
    [MARAUTH_MODERATION_STATUS_RECORDED] = { label = "admin.panel.moderation.status.recorded", color = MARAUTH_COLOR_WHITE_60 },
}

--- How a status reads on a record, and its colour.
---@realm client
---@param record table
---@return string label
---@return Color color
function moderation:GetStatusStyle(record)
    local style = STATUSES[record.status] or STATUSES[MARAUTH_MODERATION_STATUS_RECORDED]
    local label = marauth.language:Get(style.label)

    if ( record.bChangedOnWebsite ) then
        label = marauth.language:Get("admin.panel.moderation.status.website", label)
    end

    return label, style.color
end

--- How a duration preset reads on its chip.
---@realm client
---@param preset string
---@return string label
local function durationLabel(preset)
    if ( preset == "perm" or preset == "permanent" or preset == "0" ) then return marauth.language:Get("admin.panel.access.deadline.permanent") end

    return preset
end

--- The name a person is shown under: their Steam name, else their SteamID64.
---@realm client
---@param person table
---@return string name
function moderation:GetPersonName(person)
    return isstring(person.name) and person.name != "" and person.name or person.steamID64
end

--- Docks the button that finishes a dialog along its bottom edge.
---@realm client
---@param modal Panel
---@param text string
---@param callback fun()
---@param accent? Color
---@return Panel button
local function dockConfirm(modal, text, callback, accent)
    local button = kit.Action(modal, text, callback, { accent = accent, bPrimary = true })
    button:Dock(BOTTOM)
    button:DockMargin(0, ScreenScale(3), 0, 0)
    button:SetTall(ScreenScale(12))

    return button
end

--- Raises the dialog that issues one kind of sanction against a person: a duration for a restriction, picked from the presets or typed, and a reason. A ban asks once more before it is sent.
---@realm client
---@param person table `{ steamID64, name }`.
---@param kind string
function moderation:OpenIssueDialog(person, kind)
    local def = self:GetKind(kind)
    if ( !def ) then return end

    local name = self:GetPersonName(person)
    local presets = nil
    if ( def.bRestriction ) then
        presets = istable(MARAUTH_CONFIG_MODERATION_DURATIONS) and MARAUTH_CONFIG_MODERATION_DURATIONS[kind] or nil
        presets = istable(presets) and #presets > 0 and presets or { "1h", "1d", "perm" }
    end

    local modal = kit.Modal(marauth.language:Translate(def.name), ScreenScale(200), ScreenScale(presets and 118 or 82))

    kit.Body(modal, name, MARAUTH_COLOR_WHITE)
    kit.Body(modal, marauth.language:Translate(def.description), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local selected = presets and presets[1] or nil
    local custom = nil

    if ( presets ) then
        local entries = {}
        for i = 1, #presets do
            entries[i] = { id = presets[i], name = durationLabel(presets[i]) }
        end

        kit.Caption(modal, marauth.language:Get("admin.panel.access.field.duration"))

        local chips = kit.ChoiceRow(modal, entries, {
            getSelected = function()
                if ( IsValid(custom) and string.Trim(custom:GetValue()) != "" ) then return nil end

                return selected
            end,
            setSelected = function(id)
                selected = id

                if ( IsValid(custom) ) then
                    custom:SetValue("")
                end
            end,
        })

        chips:DockMargin(0, ScreenScale(1), 0, ScreenScale(3))

        custom = kit.Field(modal, marauth.language:Get("admin.panel.moderation.duration.custom"), marauth.language:Get("admin.panel.moderation.duration.custom.placeholder"), marauth.language:Get("admin.panel.moderation.duration.custom.tip"))
    end

    local reason = kit.Field(modal, marauth.language:Get(def.bNeedsReason and "admin.panel.access.field.reason" or "admin.panel.moderation.reason.optional"), marauth.language:Get(def.bPrivate and "admin.panel.moderation.reason.private.placeholder" or "admin.panel.moderation.reason.placeholder"), marauth.language:Get(def.bPrivate and "admin.panel.moderation.reason.private.tip" or "admin.panel.moderation.reason.tip"))

    local function submit()
        local duration = selected or ""
        if ( IsValid(custom) and string.Trim(custom:GetValue()) != "" ) then
            duration = string.Trim(custom:GetValue())
        end

        local seconds = 0
        if ( def.bRestriction ) then
            seconds = marauth.util:ParseDuration(duration)
            if ( !seconds ) then
                marauth.notifications:Add(marauth.language:Get("admin.panel.moderation.duration.invalid"), 5, MARAUTH_TYPE_ERROR)
                custom:RequestFocus()
                return
            end
        end

        local text = string.Trim(reason:GetValue())
        if ( def.bNeedsReason and text == "" ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.moderation.reason.required", def.name), 5, MARAUTH_TYPE_ERROR)
            reason:RequestFocus()
            return
        end

        local function send()
            local payload = {
                kind = kind,
                steamID64 = person.steamID64,
                duration = duration,
                reason = text,
                name = person.name or "",
            }

            net.Start("marauth.moderation.issue")
                net.WriteTable(payload)
            net.SendToServer()

            modal:Close()
        end

        if ( !def.bConfirm ) then return send() end

        local body = marauth.language:Get(moderation.bPlatformAvailable and "admin.panel.moderation.confirm.platform" or "admin.panel.moderation.confirm.body", def.name, name, moderation:FormatWindow(kind, seconds))

        kit.Confirm(marauth.language:Get("admin.panel.moderation.confirm.title", def.name, name), body, marauth.language:Translate(def.name), def.color, send)
    end

    dockConfirm(modal, marauth.language:Translate(def.name), submit, def.color)

    reason.OnEnter = submit
    reason:RequestFocus()
end

--- Raises the dialog that lifts one kind of restriction early, every copy of it on this server and, when the staff member's website role allows it, the copy the website holds.
---@realm client
---@param person table
---@param kind string
function moderation:OpenLiftDialog(person, kind)
    local def = self:GetKind(kind)
    if ( !def ) then return end

    local name = self:GetPersonName(person)
    local modal = kit.Modal(marauth.language:Get("admin.panel.moderation.lift.title", def.name), ScreenScale(180), ScreenScale(84))

    kit.Body(modal, marauth.language:Get("admin.panel.moderation.lift.body", name, string.lower(marauth.language:Translate(def.name))), MARAUTH_COLOR_WHITE_70, "marauth.kit.small")

    local reason = kit.Field(modal, marauth.language:Get("admin.panel.moderation.reason.optional"), marauth.language:Get("admin.panel.moderation.lift.placeholder"), marauth.language:Get("admin.panel.moderation.lift.reason.tip"))

    local function submit()
        net.Start("marauth.moderation.lift")
            net.WriteString(person.steamID64)
            net.WriteString(kind)
            net.WriteString(string.Trim(reason:GetValue()))
        net.SendToServer()

        modal:Close()
    end

    dockConfirm(modal, marauth.language:Get("admin.panel.moderation.action.lift"), submit, MARAUTH_COLOR_SUCCESS)

    reason.OnEnter = submit
    reason:RequestFocus()
end

--- Raises the dialog that strikes a warning, kick or note off a record. The record is kept and marked as struck, so a reason is required.
---@realm client
---@param record table
function moderation:OpenStrikeDialog(record)
    local def = self:GetKind(record.kind)
    if ( !def ) then return end

    local modal = kit.Modal(marauth.language:Get("admin.panel.moderation.strike.title", def.name), ScreenScale(180), ScreenScale(84))

    kit.Body(modal, marauth.language:Get("admin.panel.moderation.strike.body", string.lower(marauth.language:Translate(def.name))), MARAUTH_COLOR_WHITE_70, "marauth.kit.small")

    local reason = kit.Field(modal, marauth.language:Get("admin.panel.access.field.reason"), marauth.language:Get("admin.panel.moderation.strike.placeholder"), marauth.language:Get("admin.panel.moderation.strike.reason.tip"))

    local function submit()
        local text = string.Trim(reason:GetValue())
        if ( text == "" ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.moderation.strike.required"), 5, MARAUTH_TYPE_ERROR)
            reason:RequestFocus()
            return
        end

        net.Start("marauth.moderation.strike")
            net.WriteString(record.uid)
            net.WriteString(text)
        net.SendToServer()

        modal:Close()
    end

    dockConfirm(modal, marauth.language:Get("admin.panel.moderation.action.strike"), submit, MARAUTH_COLOR_WARNING)

    reason.OnEnter = submit
    reason:RequestFocus()
end

--- The facts one record's dialog lists, as `{ caption, value, color? }` lines in reading order.
---@realm client
---@param record table A merged record.
---@return table details
function moderation:GetRecordDetails(record)
    local def = self:GetKind(record.kind)
    local statusLabel, statusColor = self:GetStatusStyle(record)
    local issuedAt = tonumber(record.issuedAt) or 0
    local unknown = marauth.language:Get("admin.panel.moderation.unknown")
    local details = {
        { marauth.language:Get("admin.panel.moderation.detail.status"), statusLabel, statusColor },
        { marauth.language:Get("admin.panel.moderation.detail.issued"), issuedAt > 0 and marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M", issuedAt), kit.RelativeTime(issuedAt)) or unknown },
        { marauth.language:Get("admin.panel.access.detail.by"), isstring(record.issuedByName) and record.issuedByName != "" and record.issuedByName or unknown },
    }

    if ( def.bRestriction ) then
        local duration = tonumber(record.duration) or 0
        local expires = tonumber(record.expires) or 0

        if ( duration <= 0 and expires > 0 and issuedAt > 0 ) then
            duration = expires - issuedAt
        end

        details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.length"), expires <= 0 and marauth.language:Get("admin.panel.access.deadline.permanent") or marauth.util:FormatDuration(duration) }

        if ( record.status == MARAUTH_MODERATION_STATUS_ACTIVE or record.status == MARAUTH_MODERATION_STATUS_EXPIRED ) then
            details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.ends"), expires <= 0 and marauth.language:Get("admin.panel.access.expiry.never") or marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M", expires), self:DescribeRemaining(record)) }
        end
    end

    details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.from"), self:GetOriginLabel(record) }

    local sync = self:GetSyncLabel(record)
    if ( sync ) then
        details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.website"), sync }
    end

    if ( ( tonumber(record.removedAt) or 0 ) > 0 ) then
        details[#details + 1] = { marauth.language:Get(def.bRestriction and "admin.panel.moderation.detail.lifted" or "admin.panel.moderation.detail.struck"), marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M", record.removedAt), tostring(record.removedByName or unknown)) }

        if ( isstring(record.removedReason) and record.removedReason != "" ) then
            details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.because"), record.removedReason }
        end
    end

    if ( ( tonumber(record.points) or 0 ) > 0 ) then
        details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.points"), tostring(record.points) }
    end

    if ( ( tonumber(record.appeals) or 0 ) > 0 ) then
        details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.appeals"), marauth.language:Get(record.bOpenAppeal and "admin.panel.moderation.appeals.open" or "admin.panel.moderation.appeals", record.appeals) }
    end

    if ( record.bSeen != nil and record.kind == MARAUTH_MODERATION_KIND_WARN and !record.bPlatformOnly ) then
        details[#details + 1] = { marauth.language:Get("admin.panel.moderation.detail.read"), marauth.language:Get(record.bSeen and "admin.panel.moderation.read.seen" or "admin.panel.moderation.read.unseen") }
    end

    return details
end

--- Raises one record in full: what it is, where it stands, who issued it and from where, how far it has reached the website, and what can still be done with it.
---@realm client
---@param person table
---@param record table A merged record from `GetMergedRecords`.
---@param platform? table The website's side of the profile.
function moderation:OpenRecordDialog(person, record, platform)
    local def = self:GetKind(record.kind)
    if ( !def ) then return end

    local client = self:GetLocalPlayer()
    local details = self:GetRecordDetails(record)
    local reason = isstring(record.reason) and record.reason != "" and record.reason or marauth.language:Get("admin.panel.moderation.reason.none")
    local wide = math.min(ScreenScale(210), ScrW() * 0.9)
    local lines = kit.WrapText(reason, "marauth.kit.body", wide - ScreenScale(16))
    local _, lineTall = kit.TextSize("A", "marauth.kit.body")

    local modal = kit.Modal(marauth.language:Translate(def.name), wide, ScreenScale(70) + #details * ScreenScale(10) + math.max(1, #lines) * lineTall)

    kit.Body(modal, self:GetPersonName(person), MARAUTH_COLOR_WHITE)

    local page = modal:Add("marauth.kit.page")
    page:Dock(FILL)
    page:SetEdgePadding(0, 0)

    for i = 1, #details do
        page:Detail(details[i][1], details[i][2], details[i][3])
    end

    page:Section(marauth.language:Get(def.bPrivate and "admin.panel.moderation.section.note" or "admin.panel.access.section.reason"), { index = false })
    page:Body(reason, MARAUTH_COLOR_WHITE_70)

    local actions = page:Actions()

    if ( record.status == MARAUTH_MODERATION_STATUS_ACTIVE and self:CanLift(client, record.kind) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.moderation.action.lift"), function()
            modal:Close()
            moderation:OpenLiftDialog(person, record.kind)
        end, { accent = MARAUTH_COLOR_SUCCESS, tip = marauth.language:Get("admin.panel.moderation.action.lift"), tipBody = marauth.language:Get("admin.panel.moderation.lift.tip", string.lower(marauth.language:Translate(def.name))) })
    end

    if ( record.status == MARAUTH_MODERATION_STATUS_RECORDED and !record.bPlatformOnly and self:CanLift(client, record.kind) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.moderation.action.strike"), function()
            modal:Close()
            moderation:OpenStrikeDialog(record)
        end, { accent = MARAUTH_COLOR_WARNING, tip = marauth.language:Get("admin.panel.moderation.action.strike"), tipBody = marauth.language:Get("admin.panel.moderation.action.strike.tip") })
    end

    if ( istable(platform) and isstring(platform.dossierUrl) and platform.dossierUrl != "" and isstring(record.platformID) and record.platformID != "" ) then
        kit.Action(actions, marauth.language:Get("admin.panel.moderation.action.website"), function()
            gui.OpenURL(platform.dossierUrl)
        end, { tip = marauth.language:Get("admin.panel.moderation.action.website"), tipBody = marauth.language:Get("admin.panel.moderation.action.website.tip") })
    end

    kit.Action(actions, marauth.language:Get("admin.panel.moderation.action.close"), function()
        modal:Close()
    end)
end
