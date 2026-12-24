--- Vendor placeholder UI. Lists items from `record.data.items`, resolving each id through `marauth.item:Get` for display. Currency / actual buy/sell is intentionally absent: slot in once a wallet system exists.
---@class marauth.npc.vendor.menu : EditablePanel
local PANEL = {}

--- Initializes the vendor menu panel, closing any existing NPC menu first.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.npcMenu) ) then
        marauth.ui.npcMenu:Close()
    end

    marauth.ui.npcMenu = self

    self:SetSize(ScrW(), ScrH())
    self:MakePopup()
    self:SetAlpha(0)
    self:AlphaTo(255, 0.3, 0)

    self.npc = nil
    self.record = nil

    self:BuildLayout()
end

--- Builds the framed title, description, and scrollable item list.
---@realm client
function PANEL:BuildLayout()
    self.frame = vgui.Create("EditablePanel", self)
    self.frame:SetSize(ScreenScale(280), ScreenScale(220))
    self.frame:Center()
    self.frame:DockPadding(ScreenScale(16), ScreenScale(16), ScreenScale(16), ScreenScale(16))

    self.frame.Paint = function(_, w, h)
        marauth.render.DrawBlur(0, 0, w, h)
        marauth.render.Draw(4, 0, 0, w, h, MARAUTH_COLOR_BLACK_70)
        marauth.render.DrawOutlined(4, 0, 0, w, h, MARAUTH_COLOR_WHITE_20, 1)
    end

    self.titleLabel = vgui.Create("marauth.text", self.frame)
    self.titleLabel:Dock(TOP)
    self.titleLabel:DockMargin(0, 0, 0, ScreenScale(8))
    self.titleLabel:SetFont("marauth.npc.title")
    self.titleLabel:SetText("")

    self.descLabel = vgui.Create("marauth.text", self.frame)
    self.descLabel:Dock(TOP)
    self.descLabel:DockMargin(0, 0, 0, ScreenScale(8))
    self.descLabel:SetFont("marauth.npc.body")
    self.descLabel:SetText("")
    self.descLabel:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.descLabel:SetWrap(true)
    self.descLabel:SetAutoStretchVertical(true)

    self.itemList = vgui.Create("DScrollPanel", self.frame)
    self.itemList:Dock(FILL)
end

--- Disables input and fades the panel out before removing it.
---@realm client
function PANEL:Close()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:AlphaTo(0, 0.3, 0, function() self:Remove() end)
end

--- Associates the panel with an `marauth_npc` (vendor type) and lists its configured items.
---@realm client
---@param npc Entity The `marauth_npc` vendor entity to bind this menu to.
function PANEL:SetNpc(npc)
    if ( !IsValid(npc) ) then self:Close() return end

    self.npc = npc
    self.record = npc:GetRecord()

    if ( !istable(self.record) or self.record.type != "vendor" ) then
        marauth.util:PrintWarning("[npc.vendor] menu opened for wrong NPC type")
        self:Close()
        return
    end

    self.titleLabel:SetText(marauth.typography.Upper(marauth.language:Translate(marauth.npc:GetDisplayName(self.record))))
    self.titleLabel:SetTextColor(marauth.npc:GetDisplayColor(self.record))
    self.descLabel:SetText(marauth.language:Translate(marauth.npc:GetDisplayDescription(self.record)))

    self:RefreshItems()
end

--- Rebuilds the item row list from `record.data.items`, resolving each id for display.
---@realm client
function PANEL:RefreshItems()
    self.itemList:Clear()

    local items = self.record.data and self.record.data.items or nil
    if ( !istable(items) or #items == 0 ) then
        local empty = self.itemList:Add("DLabel")
        empty:Dock(TOP)
        empty:SetFont("marauth.npc.body")
        empty:SetTextColor(MARAUTH_COLOR_WHITE_60)
        empty:SetText(marauth.language:Get("npcs.vendor.empty"))
        return
    end

    for i = 1, #items do
        local id = items[i]
        local item = ( marauth.item and isfunction(marauth.item.Get) ) and marauth.item:Get(id) or nil

        local row = self.itemList:Add("DLabel")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 2)
        row:SetFont("marauth.npc.body")
        row:SetTextColor(MARAUTH_COLOR_WHITE)

        local label = marauth.language:Translate(istable(item) and ( isfunction(item.GetName) and item:GetName() or item.name or item.id ) or tostring(id))
        row:SetText("- " .. label)

        if ( istable(item) ) then
            local description = marauth.language:Translate(isfunction(item.GetDescription) and item:GetDescription() or item.description)
            row:SetMouseInputEnabled(true)
            row:SetTooltip(label .. ( isstring(description) and description != "" and ( "\n" .. description ) or "" ))
        end
    end
end

--- Handles the server's response to a vendor action by clearing the pending flag.
---@realm client
---@param bSuccess boolean Whether the server accepted the action.
---@param reason? string Optional failure reason supplied by the server.
function PANEL:OnResult(bSuccess, reason)
    marauth.npc.resultPending = false
end

--- Closes the menu when the escape key is pressed.
---@realm client
---@param code number The pressed key code (a `KEY_*` enum).
function PANEL:OnKeyCodePressed(code)
    if ( code == KEY_ESCAPE ) then self:Close() end
end

vgui.Register("marauth.npc.vendor.menu", PANEL, "EditablePanel")
