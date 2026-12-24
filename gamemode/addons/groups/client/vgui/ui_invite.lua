--- Invite dialogs: the picker a recruiter uses to send an invite, and the popup an invited character receives. Both sit on the shared `marauth.groups.modal` chrome. Invites only resolve for players who are online with an active character, so the picker lists players rather than roster records.
---@realm client

local ui = marauth.groups.ui

--- Whether a player can be offered an invite into a group: not the local player, has an active character, is not already a member, and has no invite pending.
---@realm client
---@param group table Group record.
---@param target Player Candidate.
---@return boolean
local function isCandidate(group, target)
    if ( !IsValid(target) or target == marauth.client ) then return false end
    if ( !istable(target:GetCharacter()) ) then return false end

    local steamID64 = target:SteamID64()
    if ( group:HasMemberSteamID64(steamID64) ) then return false end

    for _, record in pairs(group:GetInvites()) do
        if ( record.steamID64 == steamID64 ) then return false end
    end

    return true
end

--- Opens the invite picker for a group: a searchable list of online players the group can still take.
---@realm client
---@param groupID number
function marauth.groups:OpenInviteBrowser(groupID)
    local group = self:Get(groupID)
    if ( !istable(group) ) then return end

    local modal = ui.Modal(marauth.language:Get("groups.invite.picker.title"), ScreenScale(180), ScreenScale(150))

    local search = modal:Add("DTextEntry")
    search:Dock(TOP)
    search:DockMargin(0, 0, 0, ScreenScale(4))
    search:SetTall(ScreenScale(14))
    search:SetUpdateOnType(true)
    search:SetPlaceholderText(marauth.language:Get("groups.invite.picker.search"))
    ui.StyleEntry(search)

    local list = modal:Add("DScrollPanel")
    list:Dock(FILL)
    list:GetVBar():SetWide(0)

    local note = modal:Add("DLabel")
    note:Dock(BOTTOM)
    note:DockMargin(0, ScreenScale(3), 0, 0)
    note:SetFont("marauth.groups.small")
    note:SetTextColor(MARAUTH_COLOR_WHITE_30)
    note:SetWrap(true)
    note:SetAutoStretchVertical(true)
    note:SetText(marauth.language:Get("groups.invite.picker.note"))

    --- Rebuilds the candidate list against the current search term.
    ---@realm client
    local function populate()
        list:Clear()

        local live = marauth.groups:Get(groupID)
        if ( !istable(live) ) then
            modal:Close()
            return
        end

        local filter = string.lower(string.Trim(search:GetValue() or ""))
        local count = 0

        for _, target in player.Iterator() do
            if ( !isCandidate(live, target) ) then continue end

            local name = target:GetDisplayName(marauth.client)
            if ( filter != "" and !string.find(string.lower(name), filter, 1, true) and !string.find(string.lower(target:Nick()), filter, 1, true) ) then continue end

            local row = list:Add("marauth.groups.row")
            row:Dock(TOP)
            row:DockMargin(0, 0, 0, ScreenScale(1))
            row:SetTall(ScreenScale(18))
            row:SetInfo(name, string.upper(target:Nick()), MARAUTH_COLOR_WHITE)
            row:SetInset(ScreenScale(18))

            local avatar = row:Add("AvatarImage")
            avatar:Dock(LEFT)
            avatar:DockMargin(0, ScreenScale(2), ScreenScale(4), ScreenScale(2))
            avatar:SetWide(ScreenScale(14))
            avatar:SetPlayer(target, 64)
            avatar:SetMouseInputEnabled(false)

            local invite = row:Add("marauth.groups.inline")
            invite:Dock(RIGHT)
            invite:DockMargin(ScreenScale(2), ScreenScale(3), 0, ScreenScale(3))
            invite:SetWide(ScreenScale(28))
            invite:SetAction(marauth.language:Get("groups.invite.picker.action"), MARAUTH_COLOR_SUCCESS)

            invite:SetCallback(function()
                net.Start("marauth.groups.invite")
                    net.WriteUInt(groupID, 32)
                    net.WriteString(target:SteamID64())
                net.SendToServer()

                modal:Close()
            end)

            count = count + 1
        end

        if ( count > 0 ) then return end

        local empty = ui.Body(list, filter != "" and marauth.language:Get("groups.invite.picker.none.search") or marauth.language:Get("groups.invite.picker.none"), MARAUTH_COLOR_WHITE_30)
        empty:DockMargin(0, ScreenScale(3), 0, 0)
    end

    search.OnValueChange = function()
        populate()
    end

    populate()
end

--- Opens the popup an invited character receives. Dismissing it leaves the invite in the queue, reachable from the groups tab.
---@realm client
---@param invitation table Invitation record from `marauth.groups.invitations`.
function marauth.groups:OpenInvitePopup(invitation)
    if ( !istable(invitation) ) then return end

    local groupID = tonumber(invitation.groupID)
    if ( !groupID ) then return end

    local color = IsColor(invitation.color) and invitation.color or MARAUTH_COLOR_WHITE
    local emblem = self:GetEmblem(invitation.emblem)
    local material = emblem and self:Material(emblem.material)
    local alignment = self:GetAlignment(invitation.alignment)

    local modal = ui.Modal(marauth.language:Get("groups.invite.popup.title"), ScreenScale(160), ScreenScale(105))

    local identity = modal:Add("DPanel")
    identity:Dock(TOP)
    identity:SetTall(ScreenScale(32))
    identity:SetMouseInputEnabled(false)

    identity.Paint = function(_, w, h)
        local x = 0

        if ( material ) then
            local size = ScreenScale(24)
            marauth.render.DrawMaterial(0, 0, ( h - size ) / 2, size, size, color, material)
            x = size + ScreenScale(7)
        end

        draw.SimpleText(ui.Spaced(invitation.name), "marauth.groups.display", x, h * 0.36, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local parts = {
            string.upper(alignment and marauth.language:Translate(alignment.name) or marauth.language:Get("groups.alignment.unaligned")),
            marauth.language:Get("groups.invite.members", invitation.memberCount),
        }
        draw.SimpleText(table.concat(parts, "   /   "), "marauth.groups.meta", x, h * 0.68, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local body = modal:Add("DLabel")
    body:Dock(TOP)
    body:DockMargin(0, ScreenScale(3), 0, 0)
    body:SetFont("marauth.groups.body")
    body:SetTextColor(MARAUTH_COLOR_WHITE_70)
    body:SetWrap(true)
    body:SetAutoStretchVertical(true)
    body:SetText(marauth.language:Get("groups.invite.popup.body", invitation.inviterName))

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(15))

    local decline = row:Add("marauth.groups.action")
    decline:Dock(LEFT)
    decline:DockMargin(0, 0, ScreenScale(3), 0)
    decline:SetAction(marauth.language:Get("groups.invite.popup.decline"), MARAUTH_COLOR_ERROR)

    decline:SetCallback(function()
        marauth.groups:DeclineInvitation(groupID)
        modal:Close()
    end)

    local accept = row:Add("marauth.groups.action")
    accept:Dock(FILL)
    accept:SetAction(marauth.language:Get("groups.invite.popup.accept"), MARAUTH_COLOR_SUCCESS)

    accept:SetCallback(function()
        marauth.groups:AcceptInvitation(groupID)
        modal:Close()
    end)

    row.PerformLayout = function(_, w)
        decline:SetWide(w * 0.4)
    end
end
