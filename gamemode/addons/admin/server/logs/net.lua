--- Net handlers behind the Logs page. Every handler re-checks the section's privilege and runs whatever the client sent through `NormalizeFilter` before any of it is used: the panel only ever shows what a staff member may read, but this file is the only thing between a crafted message and the history.
---@realm server

local logs = marauth.admin.logs

--- Whether a player may read the logs.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canView(client)
    return marauth.util:IsValidPlayer(client) and marauth.admin:CanAccessSection(client, "logs")
end

--- Reads a cursor the client sent back: the time and id of the oldest record it already shows.
---@realm server
---@param raw any
---@return table|nil cursor
local function readCursor(raw)
    if ( !istable(raw) ) then return nil end

    local time = tonumber(raw.time)
    local id = tonumber(raw.id)
    if ( !time or !id ) then return nil end

    return { time = math.floor(time), id = math.floor(id) }
end

--- A request token, which only ever travels back so the page can drop answers to requests it has moved on from.
---@realm server
---@param raw any
---@return number token
local function readToken(raw)
    return math.Clamp(math.floor(tonumber(raw) or 0), 0, 2 ^ 31)
end

net.Receive("marauth.logs.query", function(len, client)
    local token = net.ReadUInt(32)
    local rawFilter = net.ReadTable()

    local rawCursor
    if ( net.ReadBool() ) then
        rawCursor = net.ReadTable()
    end

    if ( !canView(client) ) then return end

    token = readToken(token)

    local filter = logs:NormalizeFilter(rawFilter)
    local cursor = readCursor(rawCursor)

    if ( !cursor ) then
        logs:Subscribe(client, filter, token)
    end

    logs:QueryPage(filter, cursor, function(entries, bMore)
        if ( !IsValid(client) ) then return end

        local now = os.time()
        local _, _, bLimited = logs:GetWindow(filter, now)

        local packed = logs:Pack({
            entries = entries or {},
            bMore = bMore == true,
            bFailed = entries == nil,
            bAppend = cursor != nil,
            bLimited = bLimited == true,
            now = now,
        })

        net.Start("marauth.logs.page")
            net.WriteUInt(token, 32)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)
end)

net.Receive("marauth.logs.stats", function(len, client)
    local token = net.ReadUInt(32)

    local person
    if ( net.ReadBool() ) then
        person = net.ReadString()
    end

    if ( !canView(client) ) then return end

    token = readToken(token)
    person = marauth.util:IsSteamID64(person) and person or nil

    logs:QueryStats(person, function(stats)
        if ( !IsValid(client) ) then return end

        stats.online = #player.GetHumans()

        local packed = logs:Pack(stats)

        net.Start("marauth.logs.stats")
            net.WriteUInt(token, 32)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end)
end)

net.Receive("marauth.logs.unsubscribe", function(len, client)
    local token = net.ReadUInt(32)

    logs:Unsubscribe(client, token != nil and readToken(token) or nil)
end)
