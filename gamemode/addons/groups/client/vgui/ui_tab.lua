--- Registers the "Groups" tab in the F1 main menu and implements its panel: the full width hosts the manage view, the create form, or the invitation queue, with a slim chip row on top to switch between them. Groups are invite-only, so there is nothing to browse and no list column.
---@realm client

hook.Add("CreateTabButtons", "marauth.tab.buttons.groups", function(buttons)
    buttons[#buttons + 1] = {
        title    = "@groups.tab.title",
        description = "@groups.tab.description",
        icon     = MARAUTH_MATERIAL_ICON_SHIELD,
        glyph    = "users-round",
        panel    = "marauth.tab.groups",
        callback = function(panel)
            panel:Refresh()
        end,
    }
end)

---@class marauth.tab.groups : EditablePanel
local PANEL = {}

function PANEL:Init()
    self.activeView = "none"
    self.activeGroupID = 0

    self.switcher = self:Add("DIconLayout")
    self.switcher:Dock(TOP)
    self.switcher:DockMargin(0, 0, 0, ScreenScale(4))
    self.switcher:SetSpaceX(ScreenScale(2))
    self.switcher:SetSpaceY(ScreenScale(2))

    self.contentCard = self:Add("EditablePanel")
    self.contentCard:Dock(FILL)
    self.contentCard:DockPadding(0, 0, ScreenScale(2), ScreenScale(4))

    self.hookName = "marauth.groups.tab.refresh." .. tostring(self)
    hook.Add("OnGroupCreated", self.hookName, function(groupID)
        if ( IsValid(self) ) then self:OnGroupCreated(groupID) end
    end)

    hook.Add("OnGroupsUpdated", self.hookName, function()
        if ( !IsValid(self) ) then
            hook.Remove("OnGroupsUpdated", self.hookName)
            return
        end

        self:Refresh()
    end)

    hook.Add("OnGroupInvitesUpdated", self.hookName, function()
        if ( !IsValid(self) ) then
            hook.Remove("OnGroupInvitesUpdated", self.hookName)
            return
        end

        self:Refresh()
    end)

    marauth.groups:RequestAll()
end

function PANEL:OnRemove()
    if ( !isstring(self.hookName) ) then return end

    hook.Remove("OnGroupsUpdated", self.hookName)
    hook.Remove("OnGroupInvitesUpdated", self.hookName)
    hook.Remove("OnGroupCreated", self.hookName)
end

--- Selects the newly founded group before the confirmed server update refreshes the tab.
---@realm client
---@param groupID number
function PANEL:OnGroupCreated(groupID)
    self.activeView = "manage"
    self.activeGroupID = groupID
end

--- Rebuilds the switcher and re-resolves the content view.
---@realm client
function PANEL:Refresh()
    if ( !IsValid(self.switcher) ) then return end

    local character = marauth.client and marauth.client:GetCharacter()
    local groups = istable(character) and character:GetGroups() or {}

    local invitationCount = marauth.groups:GetInvitationCount()

    self:RebuildSwitcher(groups, invitationCount)

    if ( self.activeView == "create" ) then
        self:ShowCreate()
        return
    end

    if ( self.activeView == "invitations" and invitationCount > 0 ) then
        self:ShowInvitations()
        return
    end

    if ( self.activeGroupID > 0 and marauth.groups:Get(self.activeGroupID) ) then
        self:ShowManage(self.activeGroupID)
        return
    end

    if ( #groups > 0 ) then
        self:ShowManage(groups[1]:GetID())
        return
    end

    self:ShowCreate()
end

--- Rebuilds the chip row: one chip per group the character belongs to, an invitations chip while any are outstanding, and the founding chip. Hidden entirely when the character has neither groups nor invitations, so the create form owns the whole tab.
---@realm client
---@param groups table Array of group objects.
---@param invitationCount number Outstanding invitations.
function PANEL:RebuildSwitcher(groups, invitationCount)
    self.switcher:Clear()

    local bAny = #groups > 0 or invitationCount > 0
    self.switcher:SetVisible(bAny)
    self.switcher:SetTall(bAny and ScreenScale(14) or 0)
    self.switcher:DockMargin(0, 0, 0, bAny and ScreenScale(4) or 0)

    if ( !bAny ) then return end

    for i = 1, #groups do
        local group = groups[i]
        local groupID = group:GetID()

        local chip = self:AddChip(group:GetName(), group:GetColor())
        chip.Think = function(this)
            this:SetSelected(self.activeView == "manage" and self.activeGroupID == groupID)
            local live = marauth.groups:Get(groupID)
            local color = istable(live) and live:GetColor() or MARAUTH_COLOR_WHITE
            if ( self.activeView == "manage" and self.activeGroupID == groupID and IsValid(self.content) ) then
                color = self.content:GetAppearanceColor()
            end

            this:SetAccent(color)
        end

        chip.DoClick = function()
            self.activeView = "manage"
            self.activeGroupID = groupID
            self:Refresh()
        end
    end

    if ( invitationCount > 0 ) then
        local invitations = self:AddChip(marauth.language:Get("groups.tab.invitations", invitationCount), MARAUTH_COLOR_INFO)
        invitations.Think = function(this)
            this:SetSelected(self.activeView == "invitations")
        end

        invitations.DoClick = function()
            self.activeView = "invitations"
            self:Refresh()
        end
    end

    local create = self:AddChip(marauth.language:Get("groups.tab.found"), MARAUTH_COLOR_SUCCESS)
    create.Think = function(this)
        this:SetSelected(self.activeView == "create")
    end

    create.DoClick = function()
        self.activeView = "create"
        self.activeGroupID = 0
        self:Refresh()
    end
end

--- Adds one chip to the switcher, sized to its letterspaced label.
---@realm client
---@param text string
---@param accent Color
---@return Panel
function PANEL:AddChip(text, accent)
    local chip = self.switcher:Add("marauth.groups.choice")
    chip:SetChoice(text, accent)

    surface.SetFont("marauth.groups.section")
    local textWidth = surface.GetTextSize(marauth.groups.ui.Spaced(text))
    chip:SetSize(textWidth + ScreenScale(14), ScreenScale(14))

    return chip
end

--- Swaps the content area to the create form.
---@realm client
function PANEL:ShowCreate()
    self.activeView = "create"
    self:SwapContent("create", "marauth.groups.create")
end

--- Swaps the content area to the invitation queue.
---@realm client
function PANEL:ShowInvitations()
    self.activeView = "invitations"
    self:SwapContent("invitations", "marauth.groups.invites")
end

--- Swaps the content area to the manage view for a group.
---@realm client
---@param groupID number
function PANEL:ShowManage(groupID)
    self.activeView = "manage"
    self.activeGroupID = groupID

    self:SwapContent("manage." .. groupID, "marauth.groups.manage")
    self.content:SetGroup(groupID)
end

--- Puts a panel in the content card, reusing whatever is already there when it is the same view. Reuse is what keeps a sync landing mid-edit from tearing the open form down under the player; `view` therefore has to be unique per rendered thing (the manage view keys on its group id).
---@realm client
---@param view string Identity of the view being shown.
---@param class string Panel class to create when a swap is needed.
---@return Panel
function PANEL:SwapContent(view, class)
    if ( self.contentView == view and IsValid(self.content) ) then return self.content end

    self.contentCard:Clear()

    self.contentView = view
    self.content = self.contentCard:Add(class)
    self.content:Dock(FILL)

    return self.content
end

vgui.Register("marauth.tab.groups", PANEL, "EditablePanel")
