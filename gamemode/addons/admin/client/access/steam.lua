--- Steam name resolution for the roster. The gate is a list of accounts, not of players: an account invited before it ever joined has no name stored against it at all, and one added two years ago carries whoever they were then. Steam knows the current name for any id, so the panel asks it, renders that, and feeds the answer back to the server so the stored row, the console list and every other admin's panel stop showing a bare seventeen-digit number.
---@realm client

local access = marauth.admin.access

-- steamID64 -> resolved persona name.
access.names = access.names or {}

-- What Steam hands back for an id it knows nothing about, which is not a name and must not be cached as one.
local UNRESOLVED = "[unknown]"

-- Steam answers a lookup it has no cached profile for by silently doing nothing, so a request is retried on the next rebuild - but only twice, or a roster of dead accounts would fire a fresh sweep on every keystroke in the search field.
local MAX_ATTEMPTS = 2

-- Seconds of quiet before resolved names are pushed back to the server, so opening the panel on a large roster sends one message rather than one per row.
local PUSH_DELAY = 2

local attempts = {}
local pending = {}
local dirty = {}

--- Sends every resolved name that disagrees with what the server has stored, then reschedules itself while more remain. Names the server already agrees with are dropped here rather than at resolve time, because the roster the comparison needs only arrives with the sync.
---@realm client
local function pushNames()
    local payload = {}
    local queued, remaining = 0, 0

    for steamID64, name in pairs(dirty) do
        if ( queued >= MARAUTH_ACCESS_NAME_BATCH ) then
            remaining = remaining + 1
            continue
        end

        dirty[steamID64] = nil
        payload[steamID64] = name
        queued = queued + 1
    end

    if ( queued > 0 ) then
        net.Start("marauth.access.names")
            net.WriteTable(payload)
        net.SendToServer()
    end

    if ( remaining == 0 ) then return end

    timer.Create("marauth.admin.access.names", PUSH_DELAY, 1, pushNames)
end

--- Queues a resolved name for the server, unless the roster already carries it or the account is not on the roster at all.
---@realm client
---@param steamID64 string
---@param name string
local function queueName(steamID64, name)
    local entry = access.byID[steamID64]
    if ( !istable(entry) or entry.name == name ) then return end

    dirty[steamID64] = name
    timer.Create("marauth.admin.access.names", PUSH_DELAY, 1, pushNames)
end

--- The Steam name held for an account, if one has been resolved this session.
---@realm client
---@param steamID64 string
---@return string|nil name
function access:GetSteamName(steamID64)
    return self.names[steamID64]
end

--- Resolves an account's current Steam name, answering from cache when it can. The callback fires once, either immediately or when Steam replies; it never fires for an id Steam does not know.
---@realm client
---@param steamID64 string
---@param callback? fun(name: string) Runs with the resolved name.
function access:ResolveName(steamID64, callback)
    if ( !self:IsSteamID64(steamID64) ) then return end

    local cached = self.names[steamID64]
    if ( cached ) then
        queueName(steamID64, cached)

        if ( isfunction(callback) ) then callback(cached) end

        return
    end

    if ( pending[steamID64] ) then
        local waiting = pending[steamID64]
        waiting[#waiting + 1] = callback

        return
    end

    if ( ( attempts[steamID64] or 0 ) >= MAX_ATTEMPTS ) then return end

    attempts[steamID64] = ( attempts[steamID64] or 0 ) + 1
    pending[steamID64] = { callback }

    steamworks.RequestPlayerInfo(steamID64, function(name)
        local waiting = pending[steamID64] or {}
        pending[steamID64] = nil

        if ( !isstring(name) or name == "" or name == UNRESOLVED ) then return end

        access.names[steamID64] = name
        queueName(steamID64, name)

        for i = 1, #waiting do
            if ( isfunction(waiting[i]) ) then waiting[i](name) end
        end
    end)
end

--- The best name available for an entry right now: the resolved Steam name, the name stored on the row, or the bare id.
---@realm client
---@param entry table
---@return string label
function access:GetDisplayName(entry)
    local resolved = self.names[entry.steamID64]
    if ( isstring(resolved) and resolved != "" ) then return resolved end

    if ( isstring(entry.name) and entry.name != "" ) then return entry.name end

    return entry.steamID64
end
