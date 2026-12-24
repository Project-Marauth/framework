--- Invitations view: the queue of invites addressed to the local character, one card each with accept / decline and the time it has left. Invites the player dismissed from the popup live here until they answer or the invite lapses. Registered as `marauth.groups.invites` so the panel class never reads as the `marauth.groups.invitations` queue table it renders.
---@class marauth.groups.invites : EditablePanel
local PANEL = {}

local ui = marauth.groups.ui

function PANEL:Init()
    self:BuildHeader()

    self.scroll = self:Add("DScrollPanel")
    self.scroll:Dock(FILL)
    self.scroll:GetVBar():SetWide(0)

    self.hookName = "marauth.groups.invitations." .. tostring(self)
    hook.Add("OnGroupInvitesUpdated", self.hookName, function()
        if ( !IsValid(self) ) then
            hook.Remove("OnGroupInvitesUpdated", self.hookName)
            return
        end

        self:Populate()
    end)

    self:Populate()
end

function PANEL:OnRemove()
    hook.Remove("OnGroupInvitesUpdated", self.hookName)
end

--- Builds the static header.
---@realm client
function PANEL:BuildHeader()
    local spacedTitle = ui.Spaced(marauth.language:Get("groups.invites.title"))

    local header = self:Add("DPanel")
    header:Dock(TOP)
    header:SetTall(ScreenScale(26))
    header:SetMouseInputEnabled(false)
    marauth.typography.SetRevealIndex(header, 0)

    header.Paint = function(this, w, h)
        local a = marauth.typography.GetRevealFrac(this)
        if ( a <= 0 ) then return end

        draw.SimpleText(spacedTitle, "marauth.groups.display", 0, h * 0.34, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(marauth.language:Get("groups.invites.subtitle"), "marauth.groups.small", 0, h * 0.66, ColorAlpha(MARAUTH_COLOR_WHITE, 90 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        marauth.render.Draw(0, 0, h - ScreenScale(4), w, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 * a))
    end
end

--- Rebuilds one card per outstanding invitation.
---@realm client
function PANEL:Populate()
    if ( !IsValid(self.scroll) ) then return end

    self.scroll:Clear()

    local invitations = marauth.groups:GetInvitations()
    if ( #invitations == 0 ) then
        local empty = ui.Body(self.scroll, marauth.language:Get("groups.invites.empty"), MARAUTH_COLOR_WHITE_30)
        empty:DockMargin(0, ScreenScale(4), 0, 0)
        return
    end

    for i = 1, #invitations do
        self:AddCard(invitations[i], i)
    end
end

--- Adds one invitation card.
---@realm client
---@param invitation table Invitation record.
---@param index number Build order, used for the reveal cascade.
function PANEL:AddCard(invitation, index)
    local groupID = invitation.groupID
    local color = IsColor(invitation.color) and invitation.color or MARAUTH_COLOR_WHITE
    local emblem = marauth.groups:GetEmblem(invitation.emblem)
    local material = emblem and marauth.groups:Material(emblem.material)
    local alignment = marauth.groups:GetAlignment(invitation.alignment)

    local card = self.scroll:Add("DPanel")
    card:Dock(TOP)
    card:DockMargin(0, ScreenScale(4), 0, 0)
    card:SetTall(ScreenScale(30))
    card:DockPadding(ScreenScale(4), ScreenScale(4), ScreenScale(4), ScreenScale(4))
    marauth.typography.SetRevealIndex(card, index)

    card.Paint = function(this, w, h)
        local a = marauth.typography.GetRevealFrac(this)
        if ( a <= 0 ) then return end

        ui.Frame(w, h, ColorAlpha(color, 60 * a))

        local x = ScreenScale(4)
        if ( material ) then
            local size = ScreenScale(18)
            marauth.render.DrawMaterial(0, x, ( h - size ) / 2, size, size, ColorAlpha(color, 255 * a), material)
            x = x + size + ScreenScale(6)
        end

        draw.SimpleText(ui.Spaced(invitation.name), "marauth.groups.section", x, h * 0.34, ColorAlpha(color, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local parts = {
            string.upper(alignment and marauth.language:Translate(alignment.name) or marauth.language:Get("groups.alignment.unaligned")),
            marauth.language:Get("groups.invite.members", invitation.memberCount),
            marauth.language:Get("groups.invites.from", marauth.typography.Upper(marauth.language:Translate(invitation.inviterName or "?"))),
        }

        local timeLeft = marauth.groups:GetInvitationTimeLeft(invitation)
        if ( timeLeft ) then
            parts[#parts + 1] = marauth.language:Get("groups.invites.left", string.upper(ui.Countdown(timeLeft)))
        end

        draw.SimpleText(table.concat(parts, "   /   "), "marauth.groups.meta", x, h * 0.66, ColorAlpha(MARAUTH_COLOR_WHITE, 110 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local accept = card:Add("marauth.groups.action")
    accept:Dock(RIGHT)
    accept:SetWide(ScreenScale(34))
    accept:SetAction(marauth.language:Get("groups.invite.popup.accept"), MARAUTH_COLOR_SUCCESS)

    accept:SetCallback(function()
        marauth.groups:AcceptInvitation(groupID)
    end)

    local decline = card:Add("marauth.groups.action")
    decline:Dock(RIGHT)
    decline:DockMargin(0, 0, ScreenScale(2), 0)
    decline:SetWide(ScreenScale(34))
    decline:SetAction(marauth.language:Get("groups.invite.popup.decline"), MARAUTH_COLOR_ERROR)

    decline:SetCallback(function()
        marauth.groups:DeclineInvitation(groupID)
    end)
end

function PANEL:Paint(w, h)
end

vgui.Register("marauth.groups.invites", PANEL, "EditablePanel")
