--- Flat dialogue choice list. Renders one button per `data.choices` entry, gating each by its optional `canDo(client)` predicate. Picking a choice sends `marauth.npc:RequestAction(npc, "pick", index)`; the server re-validates and runs the choice's `onPick`.
---@class marauth.npc.dialogue.menu : EditablePanel
local PANEL = {}

--- Initializes the dialogue menu panel, closing any existing NPC menu first.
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

--- Builds the framed title, description, and scrollable choice list.
---@realm client
function PANEL:BuildLayout()
    self.frame = vgui.Create("EditablePanel", self)
    self.frame:SetSize(ScreenScale(220), ScreenScale(180))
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

    self.choiceList = vgui.Create("DScrollPanel", self.frame)
    self.choiceList:Dock(FILL)
end

--- Disables input and fades the panel out before removing it.
---@realm client
function PANEL:Close()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:AlphaTo(0, 0.3, 0, function() self:Remove() end)
end

--- Associates the panel with an `marauth_npc` (dialogue type) and renders one button per available choice.
---@realm client
---@param npc Entity The `marauth_npc` dialogue entity to bind this menu to.
function PANEL:SetNpc(npc)
    if ( !IsValid(npc) ) then self:Close() return end

    self.npc = npc
    self.record = npc:GetRecord()

    if ( !istable(self.record) or self.record.type != "dialogue" ) then
        marauth.util:PrintWarning("[npc.dialogue] menu opened for wrong NPC type")
        self:Close()
        return
    end

    self.titleLabel:SetText(marauth.typography.Upper(marauth.language:Translate(marauth.npc:GetDisplayName(self.record))))
    self.titleLabel:SetTextColor(marauth.npc:GetDisplayColor(self.record))
    self.descLabel:SetText(marauth.language:Translate(marauth.npc:GetDisplayDescription(self.record)))

    self:RefreshChoices()
end

--- Rebuilds the choice button list, skipping entries whose `canDo(client)` predicate fails.
---@realm client
function PANEL:RefreshChoices()
    self.choiceList:Clear()

    local choices = self.record.data and self.record.data.choices or nil
    if ( !istable(choices) ) then return end

    local client = marauth.client

    for i = 1, #choices do
        local choice = choices[i]
        if ( !istable(choice) ) then continue end

        if ( isfunction(choice.canDo) ) then
            local ok, allowed = pcall(choice.canDo, client)
            if ( !ok or !allowed ) then continue end
        end

        local btn = self.choiceList:Add("marauth.npc.class_picker.action")
        btn:Dock(TOP)
        btn:DockMargin(0, 0, 0, 4)
        btn:SetText(marauth.language:Translate(choice.text))

        btn.DoClick = function()
            self:OnPickClicked(i)
        end
    end
end

--- Sends the chosen choice index to the server, ignoring clicks while a result is pending.
---@realm client
---@param index number The 1-based index of the picked choice.
function PANEL:OnPickClicked(index)
    if ( marauth.npc:IsResultPending() ) then return end
    if ( !IsValid(self.npc) ) then return end

    marauth.npc:SetResultPending()
    marauth.npc:RequestAction(self.npc, "pick", index)
end

--- Handles the server's response to a pick action, closing the menu on success.
---@realm client
---@param bSuccess boolean Whether the server accepted the action.
---@param reason? string Optional failure reason supplied by the server.
function PANEL:OnResult(bSuccess, reason)
    marauth.npc.resultPending = false

    if ( bSuccess ) then
        self:Close()
    end
end

--- Closes the menu when the escape key is pressed.
---@realm client
---@param code number The pressed key code (a `KEY_*` enum).
function PANEL:OnKeyCodePressed(code)
    if ( code == KEY_ESCAPE ) then self:Close() end
end

vgui.Register("marauth.npc.dialogue.menu", PANEL, "EditablePanel")
