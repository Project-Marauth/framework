--- Client half of the logs: the requests the Logs page makes and the answers it listens for. Each request carries a token so the page can drop an answer to a filter it has already moved on from; answers arrive as hooks the open page listens for, `OnLogsPage(token, page)`, `OnLogsStats(token, stats)` and `OnLogsLive(batch)`.
---@realm client

local logs = marauth.admin.logs

logs.token = logs.token or 0

-- What the page last showed, kept for the session so reopening the menu brings back the same view, filters and all.
logs.memory = logs.memory or { view = "feed", filter = {} }

--- The next request token.
---@realm client
---@return number token
function logs:NextToken()
    self.token = self.token + 1

    return self.token
end

--- Asks for one page of history. Without a cursor it is the first page of a filter, which also points the live feed at that filter.
---@realm client
---@param filter table A normalized filter.
---@param cursor? table `{ time, id }` of the oldest record already shown.
---@return number token
function logs:RequestPage(filter, cursor)
    local token = self:NextToken()

    net.Start("marauth.logs.query")
        net.WriteUInt(token, 32)
        net.WriteTable(filter)
        net.WriteBool(cursor != nil)
        if ( cursor != nil ) then
            net.WriteTable(cursor)
        end
    net.SendToServer()

    return token
end

--- Asks for the overview's totals, for everyone or for one person.
---@realm client
---@param person? string SteamID64.
---@return number token
function logs:RequestStats(person)
    local token = self:NextToken()

    net.Start("marauth.logs.stats")
        net.WriteUInt(token, 32)
        net.WriteBool(person != nil)
        if ( person != nil ) then
            net.WriteString(person)
        end
    net.SendToServer()

    return token
end

--- Stops the live feed, for when the page closes. The token is the request that subscribed it, so a page closing after a newer one opened leaves the newer page's feed alone.
---@realm client
---@param token number
function logs:Unsubscribe(token)
    net.Start("marauth.logs.unsubscribe")
        net.WriteUInt(token, 32)
    net.SendToServer()
end

--- Puts text on the clipboard and says so.
---@realm client
---@param text string
---@param label string What was copied, for the notification.
function logs:Copy(text, label)
    SetClipboardText(tostring(text))
    marauth.notifications:Add(marauth.language:Get("admin.client.logs.copied", label), 4, MARAUTH_TYPE_SUCCESS)
end

--- A record's time of day in the viewer's clock.
---@realm client
---@param time number
---@return string clock
function logs:FormatClock(time)
    return os.date("%H:%M:%S", time)
end

--- The heading a day of records sits under, such as "Tuesday 4 November 2026".
---@realm client
---@param time number
---@return string day
function logs:FormatDay(time)
    return os.date("%A ", time) .. tonumber(os.date("%d", time)) .. os.date(" %B %Y", time)
end

--- A key that is the same for every record on one calendar day in the viewer's clock.
---@realm client
---@param time number
---@return string key
function logs:DayKey(time)
    return os.date("%Y-%m-%d", time)
end

--- A whole number with thousands separated, as the platform writes its counts.
---@realm client
---@param value number
---@return string text
function logs:FormatCount(value)
    local text = tostring(math.floor(tonumber(value) or 0))
    local formatted = string.reverse(string.gsub(string.reverse(text), "(%d%d%d)", "%1,"))

    return ( string.gsub(formatted, "^(-?),", "%1") )
end

net.Receive("marauth.logs.page", function()
    local token = net.ReadUInt(32)
    local packed = net.ReadData(net.ReadUInt(16))

    local page = logs:Unpack(packed)
    if ( !page ) then return end

    hook.Run("OnLogsPage", tonumber(token) or 0, page)
end)

net.Receive("marauth.logs.stats", function()
    local token = net.ReadUInt(32)
    local packed = net.ReadData(net.ReadUInt(16))

    local stats = logs:Unpack(packed)
    if ( !stats ) then return end

    hook.Run("OnLogsStats", tonumber(token) or 0, stats)
end)

net.Receive("marauth.logs.live", function()
    local packed = net.ReadData(net.ReadUInt(16))

    local batch = logs:Unpack(packed)
    if ( !batch or !istable(batch.entries) ) then return end

    hook.Run("OnLogsLive", batch)
end)
