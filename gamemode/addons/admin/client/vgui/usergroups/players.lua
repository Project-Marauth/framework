--- The assignment browser: a searchable, paged list of every account the server has seen, plus a field for an account it has never seen. Offline assignment is the whole reason it browses the database rather than `player.Iterator`.
---@realm client

local kit = marauth.kit

--- Raises the assignment browser.
---@realm client
function marauth.usergroup:OpenAssignBrowser()
    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.assign.title"), ScreenScale(210), ScreenScale(230))

    local search = ""
    local offset = 0

    local raw = kit.Field(modal, marauth.language:Get("admin.panel.usergroups.assign.raw"), "76561198000000000")
    raw:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))

    local rawActions = kit.Actions(modal)
    rawActions:DockMargin(0, 0, 0, ScreenScale(5))

    kit.Action(rawActions, marauth.language:Get("admin.panel.usergroups.assign.id"), function()
        local steamID64 = string.Trim(raw:GetValue() or "")
        if ( !marauth.util:IsSteamID64(steamID64) ) then
            marauth.notifications:Add(marauth.language:Get("admin.panel.usergroups.assign.invalid"), 6, MARAUTH_TYPE_ERROR)
            return
        end

        marauth.usergroup:OpenGroupPicker(steamID64, steamID64)
    end, { tip = marauth.language:Get("admin.panel.usergroups.assign.id"), tipBody = marauth.language:Get("admin.panel.usergroups.assign.id.body") })

    local searchEntry = kit.Search(modal, marauth.language:Get("admin.panel.usergroups.assign.search"), function(text)
        search = text
        offset = 0
        marauth.usergroup:RequestPlayers(search, offset)
    end)

    searchEntry:DockMargin(0, 0, 0, ScreenScale(2))

    local pager = modal:Add("EditablePanel")
    pager:Dock(BOTTOM)
    pager:DockMargin(0, ScreenScale(3), 0, 0)
    pager:SetTall(ScreenScale(11))

    local list = modal:Add("marauth.kit.page")
    list:Dock(FILL)
    list:SetEdgePadding(0, 0)

    --- Redraws the current page from the client mirror.
    ---@realm client
    local function populate()
        list:Reset()

        local page = marauth.usergroup.playerPage
        local rows = istable(page) and page.rows or {}

        for i = 1, #rows do
            local entry = rows[i]
            local group = marauth.usergroup:Get(entry.userGroup)
            local label = entry.name != "" and entry.name or entry.steamID64

            local row = list:Add("marauth.admin.record")
            row:Dock(TOP)
            row:SetInfo(label, entry.lastJoin > 0 and marauth.language:Get("admin.panel.usergroups.assign.line.seen", entry.steamID64, entry.userGroup, kit.RelativeTime(entry.lastJoin)) or marauth.language:Get("admin.panel.usergroups.assign.line.never", entry.steamID64, entry.userGroup), istable(group) and group:GetColor() or nil)
            row:SetAvatar(entry.steamID64)
            kit.Stamp(list, row)

            local assign = row:AddTrailing(vgui.Create("marauth.kit.inline"))
            assign:SetAction(marauth.language:Get("admin.panel.usergroups.assign.action"), MARAUTH_COLOR_SUCCESS)

            assign:SetCallback(function()
                marauth.usergroup:OpenGroupPicker(entry.steamID64, label)
            end)
        end

        if ( #rows > 0 ) then return end

        list:Empty(marauth.language:Get("admin.panel.usergroups.accounts.empty.title"), marauth.language:Get("admin.panel.usergroups.accounts.empty.body"))
    end

    local previousButton = kit.Action(pager, marauth.language:Get("admin.panel.usergroups.page.previous"), function()
        offset = math.max(0, offset - MARAUTH_USERGROUP_PLAYER_PAGE)
        marauth.usergroup:RequestPlayers(search, offset)
    end)

    previousButton:Dock(LEFT)

    local nextButton = kit.Action(pager, marauth.language:Get("admin.panel.usergroups.page.next"), function()
        if ( !marauth.usergroup.playerPage.bMore ) then return end

        offset = offset + MARAUTH_USERGROUP_PLAYER_PAGE
        marauth.usergroup:RequestPlayers(search, offset)
    end)

    nextButton:Dock(RIGHT)

    pager.Paint = function(_, width, height)
        draw.SimpleText(marauth.language:Get("admin.panel.usergroups.page", math.floor(offset / MARAUTH_USERGROUP_PLAYER_PAGE) + 1), "marauth.kit.small", width / 2, height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    pager.Think = function()
        previousButton:SetLocked(offset <= 0)
        nextButton:SetLocked(!marauth.usergroup.playerPage.bMore)
    end

    local hookName = "marauth.admin.usergroups.players." .. tostring(modal)
    hook.Add("OnUsergroupPlayersUpdated", hookName, function()
        if ( !IsValid(modal) ) then
            hook.Remove("OnUsergroupPlayersUpdated", hookName)
            return
        end

        populate()
    end)

    modal.OnRemove = function()
        hook.Remove("OnUsergroupPlayersUpdated", hookName)
    end

    marauth.usergroup:RequestPlayers("", 0)
    populate()
end

--- Raises the group picker for one account. Only groups the local player outranks are offered, every group for the top tier; the server checks the same thing again.
---@realm client
---@param steamID64 string Target account.
---@param label string Display label for the heading.
function marauth.usergroup:OpenGroupPicker(steamID64, label)
    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()
    local actorGroup = IsValid(client) and client:GetUsergroupData() or nil
    local ceiling = ( istable(actorGroup) and actorGroup:IsOwner() ) and math.huge or ( IsValid(client) and client:GetImmunity() or 0 )

    local modal = kit.Modal(marauth.language:Get("admin.panel.usergroups.picker.title"), ScreenScale(170), ScreenScale(170))

    local list = modal:Add("marauth.kit.page")
    list:Dock(FILL)
    list:SetEdgePadding(0, 0)
    list:Body(marauth.language:Get("admin.panel.usergroups.picker.body", label), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local groups = self:GetSorted()
    local offered = 0

    for i = 1, #groups do
        local group = groups[i]
        if ( group:GetImmunity() >= ceiling ) then continue end

        offered = offered + 1

        local row = list:Row(marauth.language:Translate(group.name), marauth.language:Get("admin.panel.usergroups.picker.line", group.uniqueID, group:GetTier(), group:GetImmunity()), {
            accent = group:GetColor(),
            onClick = function()
                net.Start("marauth.usergroup.assign")
                    net.WriteString(steamID64)
                    net.WriteString(group.uniqueID)
                net.SendToServer()

                modal:Close()
            end,
        })

        local pick = row:AddTrailing(vgui.Create("marauth.kit.inline"))
        pick:SetAction(marauth.language:Get("admin.panel.usergroups.picker.pick"), MARAUTH_COLOR_SUCCESS)

        pick:SetCallback(function()
            row:DoClick()
        end)
    end

    if ( offered > 0 ) then return end

    list:Empty(marauth.language:Get("admin.panel.usergroups.picker.empty.title"), marauth.language:Get("admin.panel.usergroups.picker.empty.body"))
end
