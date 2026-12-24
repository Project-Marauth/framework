--- Client half of the Bans panel: the request helpers and the dialogs the section raises. The list itself arrives through `ban.sync`, which the service's own `cl_ban.lua` receives.
---@realm client

local ban = marauth.ban
local kit = marauth.kit

--- History rows for one account, keyed by SteamID64, filled on demand when a row is expanded. Cleared on every sync so a lifted ban never lingers in an open detail view.
ban.history = ban.history or {}

net.Receive("marauth.ban.history", function()
    local steamID64 = net.ReadString()
    local bCompressed = net.ReadBool()
    local entries = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        entries = util.Decompress(entries)
    end

    entries = sfs.decode(entries)

    if ( !isstring(steamID64) ) then return end

    ban.history[steamID64] = istable(entries) and entries or {}

    hook.Run("OnBanHistoryUpdated", steamID64)
end)

--- Asks the server for the live ban list.
---@realm client
function ban:RequestAll()
    net.Start("marauth.ban.request")
    net.SendToServer()
end

--- Asks the server for every ban ever recorded against one account, lifted and lapsed included.
---@realm client
---@param steamID64 string
function ban:RequestHistory(steamID64)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    net.Start("marauth.ban.history")
        net.WriteString(steamID64)
    net.SendToServer()
end

--- How many active bans there are, split by kind, for the panel's state line.
---@realm client
---@return table counts
function ban:GetCounts()
    local counts = { total = 0, steamid = 0, device = 0, ip = 0 }

    for i = 1, #self.stored do
        local entry = self.stored[i]

        counts.total = counts.total + 1
        counts[entry.kind] = ( counts[entry.kind] or 0 ) + 1
    end

    return counts
end

--- Raises the dialog that issues a ban.
---@realm client
function ban:OpenAddDialog()
    local modal = kit.Modal(marauth.language:Get("admin.client.ban.add"), ScreenScale(200), ScreenScale(162))

    local kinds = {
        { id = MARAUTH_BAN_KIND_STEAMID, name = marauth.language:Get("admin.client.ban.kind.account"), color = MARAUTH_COLOR_WHITE, description = marauth.language:Get("admin.client.ban.kind.account.description") },
        { id = MARAUTH_BAN_KIND_IP,      name = marauth.language:Get("admin.client.ban.kind.address"), color = MARAUTH_COLOR_INFO,  description = marauth.language:Get("admin.client.ban.kind.address.description") },
    }

    local selected = MARAUTH_BAN_KIND_STEAMID

    kit.Caption(modal, marauth.language:Get("admin.client.ban.field.kind"))

    local chips = kit.ChoiceRow(modal, kinds, {
        getSelected = function() return selected end,
        setSelected = function(id) selected = id end,
    })

    chips:DockMargin(0, ScreenScale(1), 0, ScreenScale(5))

    local target = kit.Field(modal, marauth.language:Get("admin.client.ban.field.target"), "76561198000000000", marauth.language:Get("admin.client.ban.field.target.hint"))
    local duration = kit.Field(modal, marauth.language:Get("admin.client.ban.field.duration"), marauth.language:Get("admin.client.ban.field.duration.placeholder"), marauth.language:Get("admin.client.ban.field.duration.hint"))
    local reason = kit.Field(modal, marauth.language:Get("admin.client.ban.field.reason"), marauth.language:Get("admin.client.ban.field.reason.placeholder"), marauth.language:Get("admin.client.ban.field.reason.hint"))

    local confirm = kit.Action(modal, marauth.language:Get("admin.client.ban.add"), function()
        local payload = {
            kind     = selected,
            target   = target:GetValue(),
            duration = duration:GetValue(),
            reason   = reason:GetValue(),
        }

        net.Start("marauth.ban.add")
            net.WriteTable(payload)
        net.SendToServer()

        modal:Close()
    end, { accent = MARAUTH_COLOR_ERROR, bPrimary = true })

    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    target:RequestFocus()
end

--- Raises the confirmation that lifts one ban.
---@realm client
---@param entry table The ban being lifted.
function ban:ConfirmRemove(entry)
    kit.Confirm(
        marauth.language:Get("admin.client.ban.lift.title"),
        marauth.language:Get("admin.client.ban.lift.body", entry.target),
        marauth.language:Get("admin.client.ban.lift"),
        MARAUTH_COLOR_SUCCESS,
        function()
            net.Start("marauth.ban.remove")
                net.WriteString(entry.kind)
                net.WriteString(entry.target)
            net.SendToServer()
        end
    )
end

--- Raises the confirmation that lifts a whole detection batch. Deliberately worded around what it is for: undoing an automated rule that went wrong, not tidying up individual decisions.
---@realm client
---@param source string The source stamp to lift.
function ban:ConfirmBulk(source)
    local matching = 0
    for i = 1, #self.stored do
        if ( self.stored[i].source == source ) then matching = matching + 1 end
    end

    kit.Confirm(
        marauth.language:Get("admin.client.ban.batch.title"),
        marauth.language:GetPlural("admin.client.ban.batch.body", matching, source),
        marauth.language:Get("admin.client.ban.batch.button", matching),
        MARAUTH_COLOR_WARNING,
        function()
            net.Start("marauth.ban.bulk")
                net.WriteString(source)
                net.WriteString("")
            net.SendToServer()
        end
    )
end
