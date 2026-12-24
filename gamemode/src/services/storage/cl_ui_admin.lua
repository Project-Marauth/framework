--- Admin storage browser. `/storageadmin` opens a list of every persisted record; double-clicking a row opens it through the standard container grid (with the server's admin override skipping the access check). Action buttons handle reassign / clear / delete / detach / link.
---@realm client

local PANEL = {}

--- Builds the record list view, action button row, and requests the initial record set.
---@realm client
function PANEL:Init()
    self:SetSize(ScrW() * 0.8, ScrH() * 0.8)
    self:Center()
    self:SetTitle(marauth.language:Get("storage.admin.title"))
    self:SetDraggable(true)
    self:SetSizable(true)
    self:MakePopup()

    self.list = self:Add("DListView")
    self.list:Dock(FILL)
    self.list:AddColumn(marauth.language:Get("storage.admin.column.id"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.type"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.ownercid"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.ownername"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.invid"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.items"))
    self.list:AddColumn(marauth.language:Get("storage.admin.column.entity"))

    local outer = self
    self.list.OnRowSelected = function(_, _, row)
        outer.selectedID = tonumber(row:GetColumnText(1))
    end

    self.list.DoDoubleClick = function(_, _, row)
        local id = tonumber(row:GetColumnText(1))
        if ( !id ) then return end

        net.Start("marauth.storage.admin.open")
            net.WriteUInt(id, 32)
        net.SendToServer()
    end

    local actions = self:Add("DPanel")
    actions:Dock(BOTTOM)
    actions:SetTall(ScreenScale(20))
    actions.Paint = nil

    self:AddButton(actions, marauth.language:Get("storage.admin.button.refresh"), function()
        outer:RequestList()
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.open"), function()
        if ( !outer.selectedID ) then return end

        net.Start("marauth.storage.admin.open")
            net.WriteUInt(outer.selectedID, 32)
        net.SendToServer()
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.reassign"), function()
        if ( !outer.selectedID ) then return end

        Derma_StringRequest(marauth.language:Get("storage.admin.reassign.title"), marauth.language:Get("storage.admin.reassign.body"), "0", function(text)
            local newCharID = tonumber(text)
            if ( !newCharID ) then return end

            local payload = { recordID = outer.selectedID, op = "reassign", charID = newCharID }

            net.Start("marauth.storage.admin.mutate")
                net.WriteTable(payload)
            net.SendToServer()

            outer:RequestList()
        end)
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.detach"), function()
        if ( !outer.selectedID ) then return end

        local payload = { recordID = outer.selectedID, op = "detach" }

        net.Start("marauth.storage.admin.mutate")
            net.WriteTable(payload)
        net.SendToServer()

        outer:RequestList()
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.clear"), function()
        if ( !outer.selectedID ) then return end

        Derma_Query(marauth.language:Get("storage.admin.clear.body"),
            marauth.language:Get("storage.admin.clear.title"), marauth.language:Get("storage.dialog.yes"), function()
                local payload = { recordID = outer.selectedID, op = "clear" }

                net.Start("marauth.storage.admin.mutate")
                    net.WriteTable(payload)
                net.SendToServer()

                outer:RequestList()
            end, marauth.language:Get("storage.dialog.no"))
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.link"), function()
        if ( !outer.selectedID ) then return end

        Derma_StringRequest(marauth.language:Get("storage.admin.link.title"), marauth.language:Get("storage.admin.link.body"), "0", function(text)
            local otherID = tonumber(text)
            if ( !otherID ) then return end

            local payload = { recordID = outer.selectedID, op = "link", otherID = otherID }

            net.Start("marauth.storage.admin.mutate")
                net.WriteTable(payload)
            net.SendToServer()

            outer:RequestList()
        end)
    end)

    self:AddButton(actions, marauth.language:Get("storage.admin.button.delete"), function()
        if ( !outer.selectedID ) then return end

        Derma_Query(marauth.language:Get("storage.admin.delete.body"),
            marauth.language:Get("storage.admin.delete.title"), marauth.language:Get("storage.dialog.yes"), function()
                local payload = { recordID = outer.selectedID, op = "delete" }

                net.Start("marauth.storage.admin.mutate")
                    net.WriteTable(payload)
                net.SendToServer()

                outer:RequestList()
            end, marauth.language:Get("storage.dialog.no"))
    end)

    self:RequestList()
end

--- Appends a left-docked DButton to the action row and wires its click callback.
---@realm client
---@param parent Panel Container the button is added to.
---@param text string Button label.
---@param callback function DoClick handler invoked when the button is pressed.
---@return Panel button The created DButton.
function PANEL:AddButton(parent, text, callback)
    local btn = parent:Add("DButton")
    btn:Dock(LEFT)
    btn:SetWide(ScreenScale(50))
    btn:SetText(text)
    btn.DoClick = callback

    return btn
end

--- Asks the server for a fresh list of every persisted storage record.
---@realm client
function PANEL:RequestList()
    net.Start("marauth.storage.admin.list")
    net.SendToServer()
end

--- Replaces the list view contents with the supplied record rows.
---@realm client
---@param rows table List of record row tables (id, type, charID, charName, invID, items, entity).
function PANEL:Apply(rows)
    self.list:Clear()
    self.selectedID = nil
    if ( !istable(rows) ) then return end

    for i = 1, #rows do
        local r = rows[i]
        self.list:AddLine(r.id, r.type, r.charID, r.charName or "", r.invID, r.items, r.entity or "")
    end
end

vgui.Register("marauth.storage.admin", PANEL, "DFrame")

-- Singleton receiver: pushes a fresh row set into whichever panel is currently open.
net.Receive("marauth.storage.admin.list", function()
    local bCompressed = net.ReadBool()
    local payload = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payload = util.Decompress(payload)
    end

    payload = sfs.decode(payload)
    if ( !istable(payload) ) then return end
    if ( !IsValid(marauth.ui.storageAdmin) ) then return end

    marauth.ui.storageAdmin:Apply(payload.rows or {})
end)

-- Server fires `storage.admin.toggle` in response to the `/storageadmin` command (registered in `sv_storage_admin.lua`).
net.Receive("marauth.storage.admin.toggle", function()
    if ( IsValid(marauth.ui.storageAdmin) ) then
        marauth.ui.storageAdmin:Remove()
        marauth.ui.storageAdmin = nil
        return
    end

    marauth.ui.storageAdmin = vgui.Create("marauth.storage.admin")
end)
