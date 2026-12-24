--- The Live players view of the Logs page, after the platform's: everyone connected right now, with their character, account, rank and ping, and the ways to follow one of them up. It reads the scoreboard the client already has, so it needs nothing from the server and keeps itself current.
---@realm client

local logs = marauth.admin.logs
local kit = marauth.kit

--- Seconds between refreshes of the lines under each name.
local REFRESH_INTERVAL = 1

---@class marauth.admin.logs.players : EditablePanel
--- One row per connected player, rebuilt when someone joins or leaves and rewritten in place otherwise. Actions call back into the Logs section.
local PLAYERS = {}

function PLAYERS:Init()
    kit.KeepDockOrder(self)

    self.rows = {}
    self.signature = nil
    self.nextRefresh = 0
end

--- Binds the Logs section the actions answer to.
---@realm client
---@param section Panel
function PLAYERS:SetSection(section)
    self.section = section
end

--- Everyone connected, sorted by the name they go by.
---@realm client
---@return table players
function PLAYERS:GetPlayers()
    local found = {}

    for _, client in player.Iterator() do
        if ( IsValid(client) and !client:IsBot() ) then
            found[#found + 1] = client
        end
    end

    table.sort(found, function(a, b)
        return string.lower(a:Nick()) < string.lower(b:Nick())
    end)

    return found
end

--- The line under a player's name.
---@realm client
---@param client Player
---@return string line
function PLAYERS:DescribePlayer(client)
    local parts = {}
    local steamName = client:SteamName()

    if ( steamName != client:Nick() ) then
        parts[#parts + 1] = steamName
    end

    parts[#parts + 1] = client:GetUserGroup()
    parts[#parts + 1] = marauth.language:Get("admin.panel.logs.players.ping", client:Ping())

    return table.concat(parts, "  ·  ")
end

--- Adds a text action to a row's right end.
---@realm client
---@param row Panel
---@param text string
---@param callback fun()
---@param tip string
---@param accent? Color
local function addInline(row, text, callback, tip, accent)
    local action = vgui.Create("marauth.kit.inline")
    action:SetAction(text, accent)
    action:SetCallback(callback)
    kit.Tip(action, text, tip)
    row:AddTrailing(action)
end

--- Builds one player's row with its actions.
---@realm client
---@param client Player
---@return Panel row
function PLAYERS:BuildRow(client)
    local steamID64 = client:SteamID64()
    local name = client:Nick()
    local section = self.section

    local row = self:Add("marauth.admin.record")
    row:Dock(TOP)
    row:SetInfo(name, self:DescribePlayer(client))
    row:SetAvatar(steamID64)
    row.logsPlayer = client
    kit.Stamp(self, row)

    if ( marauth.command.registry and marauth.command.registry["bring"] and client != LocalPlayer() ) then
        addInline(row, marauth.language:Get("admin.panel.moderation.tool.bring"), function()
            marauth.command:Send("/bring " .. steamID64)
        end, marauth.language:Get("admin.panel.moderation.tool.bring.body"))
    end

    if ( marauth.command.registry and marauth.command.registry["goto"] and client != LocalPlayer() ) then
        addInline(row, marauth.language:Get("admin.panel.logs.players.goto"), function()
            marauth.command:Send("/goto " .. steamID64)
        end, marauth.language:Get("admin.panel.moderation.tool.goto.body"))
    end

    addInline(row, marauth.language:Get("admin.panel.logs.players.copy"), function()
        logs:Copy(steamID64, marauth.language:Get("admin.panel.logs.players.copy.label", name))
    end, marauth.language:Get("admin.panel.moderation.action.copy.body"))

    addInline(row, marauth.language:Get("admin.panel.logs.players.logs"), function()
        if ( IsValid(section) ) then
            section:ShowPerson(steamID64, name)
        end
    end, marauth.language:Get("admin.panel.logs.players.logs.tip"), MARAUTH_COLOR_INFO)

    return row
end

--- Rebuilds the rows when the set of players changed, otherwise rewrites their lines.
---@realm client
---@param bForce? boolean Rebuild even when nobody joined or left.
function PLAYERS:Refresh(bForce)
    local players = self:GetPlayers()
    local ids = {}

    for i = 1, #players do
        ids[i] = players[i]:SteamID64()
    end

    local signature = table.concat(ids, ",")

    if ( !bForce and signature == self.signature ) then
        for i = 1, #self.rows do
            local row = self.rows[i]
            if ( IsValid(row) and IsValid(row.logsPlayer) ) then
                row:SetInfo(row.logsPlayer:Nick(), self:DescribePlayer(row.logsPlayer))
            end
        end

        return
    end

    self.signature = signature
    self:Clear()
    self.rows = {}
    self.kitRevealCount = 0

    if ( #players == 0 ) then
        kit.Empty(self, marauth.language:Get("admin.panel.logs.players.empty.title"), marauth.language:Get("admin.panel.logs.players.empty.body"))
    end

    for i = 1, #players do
        self.rows[i] = self:BuildRow(players[i])
    end

    self:InvalidateLayout()
end

--- How many players the view lists.
---@realm client
---@return number count
function PLAYERS:GetCount()
    return #self.rows
end

function PLAYERS:Think()
    if ( RealTime() >= self.nextRefresh ) then
        self.nextRefresh = RealTime() + REFRESH_INTERVAL
        self:Refresh()
    end

    local tall = 0
    for _, child in ipairs(self:GetChildren()) do
        if ( child:IsVisible() ) then
            tall = tall + child:GetTall()
        end
    end

    if ( tall != self:GetTall() ) then
        self:SetTall(tall)
        self:InvalidateParent()
    end
end

vgui.Register("marauth.admin.logs.players", PLAYERS, "EditablePanel")
