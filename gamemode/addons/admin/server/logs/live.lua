--- The live feed: who has the Logs page open and with which filter, and the push that sends them each new record that matches. A record is pushed once it has been written and has its id, so the page can tell a live record it already holds from a new one.
---@realm server

local logs = marauth.admin.logs

-- Open Logs pages: Player -> { filter, token }. A page subscribes with its first history request and leaves when it closes or the player disconnects.
logs.subscribers = logs.subscribers or {}

local LIVE_CHUNK = 40
local LIVE_LIMIT = 200

--- Starts or retargets one player's live feed.
---@realm server
---@param client Player
---@param filter table A normalized filter.
---@param token? number The request that subscribed, so a page closing late cannot end the feed of the page that replaced it.
function logs:Subscribe(client, filter, token)
    self.subscribers[client] = { filter = filter, token = token }
end

--- Ends one player's live feed. With a token, only the subscription that request made is ended; a newer page keeps its feed.
---@realm server
---@param client Player
---@param token? number
function logs:Unsubscribe(client, token)
    local subscription = self.subscribers[client]
    if ( !subscription ) then return end
    if ( token != nil and subscription.token != nil and subscription.token > token ) then return end

    self.subscribers[client] = nil
end

--- A record as it goes on the wire, without the server's write bookkeeping.
---@realm server
---@param entry table
---@return table wire
function logs:ToWire(entry)
    return {
        id = entry.id,
        time = entry.time,
        type = entry.type,
        category = entry.category,
        actorID = entry.actorID,
        actorName = entry.actorName,
        targetID = entry.targetID,
        targetName = entry.targetName,
        summary = entry.summary,
        data = entry.data,
    }
end

--- Sends one viewer the records that match their filter, in chunks small enough for one message each. A flood beyond what a page could show keeps the newest and tells the page some were skipped, so it can offer to reload.
---@realm server
---@param client Player
---@param matched table Wire records, oldest first.
function logs:SendLive(client, matched)
    local bSkipped = #matched > LIVE_LIMIT

    if ( bSkipped ) then
        local kept = {}

        for i = #matched - LIVE_LIMIT + 1, #matched do
            kept[#kept + 1] = matched[i]
        end

        matched = kept
    end

    for start = 1, #matched, LIVE_CHUNK do
        local chunk = {}

        for i = start, math.min(start + LIVE_CHUNK - 1, #matched) do
            chunk[#chunk + 1] = matched[i]
        end

        local packed = self:Pack({ entries = chunk, bSkipped = bSkipped and start == 1 })

        net.Start("marauth.logs.live")
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end
end

--- Announces freshly written records to the rest of the server through `OnLogRecorded(entry)`, then pushes each open Logs page the ones its filter lets through. A viewer who has lost access since opening the page is dropped from the feed.
---@realm server
---@param entries table Written records, oldest first.
function logs:Dispatch(entries)
    for i = 1, #entries do
        ProtectedCall(hook.Run, "OnLogRecorded", entries[i])
    end

    if ( next(self.subscribers) == nil ) then return end

    local now = os.time()
    local wire = {}

    for i = 1, #entries do
        wire[i] = self:ToWire(entries[i])
    end

    for client, subscription in pairs(self.subscribers) do
        if ( !IsValid(client) or !marauth.admin:CanAccessSection(client, "logs") ) then
            self.subscribers[client] = nil
            continue
        end

        local matched = {}

        for i = 1, #wire do
            if ( self:Matches(wire[i], subscription.filter, now) ) then
                matched[#matched + 1] = wire[i]
            end
        end

        if ( #matched > 0 ) then
            self:SendLive(client, matched)
        end
    end
end

hook.Add("PlayerDisconnected", "marauth.admin.logs.unsubscribe", function(client)
    logs:Unsubscribe(client)
end)
