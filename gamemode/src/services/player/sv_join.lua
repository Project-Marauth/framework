---@class marauth.player.join
--- Join timeline. Follows every connecting player from the moment the engine accepts them, through each sign-on state, their initial spawn and the framework's `PlayerReady`, to the first frame their client draws, and prints one line per join to the server console. A join that ends before the player is ready prints where it stopped instead, which is the only view the server has of a client that froze or crashed while loading and was later dropped for timing out. Once the client's own boot report arrives (`ClientBootReported`, see `boot/sh_profile.lua`), its Lua timeline is placed on the same clock.
---@field entries table<number, table> Joins in progress, keyed by user ID.
marauth.player = marauth.player or {}
marauth.player.join = marauth.player.join or {}

local JOIN = marauth.player.join

JOIN.entries = JOIN.entries or {}

-- Names of the engine's sign-on states, indexed by the `SIGNONSTATE_*` value.
local SIGNON_NAMES = {
    [0] = "none",
    [1] = "challenge",
    [2] = "connected",
    [3] = "new",
    [4] = "prespawn",
    [5] = "spawn",
    [6] = "full",
    [7] = "changelevel",
}

-- Seconds a join entry may live without a disconnect or a report before it is dropped as stale.
local ENTRY_LIFETIME = 3600

-- Client boot stages listed by name in the timing line, slowest first.
local SLOWEST_STAGES = 5

-- Forgets joins that never finished nor disconnected, such as those cut off by a map change.
local function PruneEntries(now)
    for userID, entry in pairs(JOIN.entries) do
        if ( now - entry.startedAt > ENTRY_LIFETIME ) then
            JOIN.entries[userID] = nil
        end
    end
end

-- Formats a step list as `label +12.3 s`, in time order, relative to the join's start.
local function FormatSteps(entry, steps)
    table.sort(steps, function(a, b) return a[2] < b[2] end)

    local parts = {}
    for i = 1, #steps do
        parts[i] = string.format("%s +%.1f s", steps[i][1], steps[i][2] - entry.startedAt)
    end

    return table.concat(parts, ", ")
end

--- Opens the timeline of a connecting player. Bots are not followed.
---@realm server
---@param data table The `player_connect` game event.
function JOIN:OnConnect(data)
    if ( !istable(data) or !isnumber(data.userid) or tobool(data.bot) ) then return end

    local now = SysTime()
    PruneEntries(now)

    self.entries[data.userid] = {
        name = tostring(data.name or "?"),
        steamID = tostring(data.networkid or "?"),
        startedAt = now,
        steps = { { "connected", now } },
    }
end

--- Records a step on a join in progress.
---@realm server
---@param userID number The player's user ID.
---@param label string Name of the step reached.
function JOIN:Step(userID, label)
    local entry = self.entries[userID]
    if ( !entry ) then return end

    entry.steps[#entry.steps + 1] = { label, SysTime() }
end

--- Records a sign-on state change. The engine reports it by user ID only, before a player entity exists.
---@realm server
---@param userID number The player's user ID.
---@param newState number The `SIGNONSTATE_*` reached.
function JOIN:OnSignOnState(userID, newState)
    local entry = self.entries[userID]
    if ( !entry ) then return end

    local name = SIGNON_NAMES[newState] or tostring(newState)
    if ( name == "connected" ) then return end

    self:Step(userID, "signon " .. name)
end

--- Records that the framework finished restoring the player and fired `PlayerReady`.
---@realm server
---@param client Player The ready player.
function JOIN:OnReady(client)
    local entry = self.entries[client:UserID()]
    if ( !entry ) then return end

    entry.bReady = true
    self:Step(client:UserID(), "ready")
end

--- Prints the full timeline of a join once the client's boot report places its Lua timeline on the server's clock, and the slowest code the client ran between `GM:Initialize` and its first frame when it timed that, then closes the join.
---@realm server
---@param client Player The reporting player.
---@param report table `{ marks = { { label, offset, gcTime } }, startedAt = number, costs?, frames?, longestFrame? }`, as validated by the boot profiler.
function JOIN:OnBootReported(client, report)
    local userID = client:UserID()
    local entry = self.entries[userID]
    if ( !entry ) then return end

    self.entries[userID] = nil

    local steps = table.Copy(entry.steps)
    steps[#steps + 1] = { "Lua started", report.startedAt }

    local stages = {}
    local collecting = 0
    local previousEnd = 0
    local marks = report.marks
    for i = 1, #marks do
        local label, offset, gcTime = marks[i][1], marks[i][2], marks[i][3]

        if ( string.StartsWith(label, "client.") ) then
            steps[#steps + 1] = { string.sub(label, 8), report.startedAt + offset }
        end

        stages[#stages + 1] = { label, math.max(0, offset - previousEnd) }
        collecting = collecting + gcTime
        previousEnd = offset + gcTime
    end

    table.sort(stages, function(a, b) return a[2] > b[2] end)

    local slowest = {}
    for i = 1, math.min(SLOWEST_STAGES, #stages) do
        slowest[i] = string.format("%s %.1f s", stages[i][1], stages[i][2])
    end

    marauth.util:Print(string.format("Join: %s (%s) %s.", entry.name, entry.steamID, FormatSteps(entry, steps)))
    marauth.util:Print(string.format(
        "Join: %s (%s) ran its Lua for %.1f s up to the first frame. Slowest stages: %s. Collections at the marks: %.1f s.",
        entry.name, entry.steamID, previousEnd, table.concat(slowest, ", "), collecting
    ))

    local costs = report.costs
    if ( !costs or #costs == 0 ) then return end

    local slowestCode = {}
    for i = 1, #costs do
        slowestCode[i] = string.format("%s %.2f s (%dx)", costs[i][1], costs[i][2], costs[i][3])
    end

    marauth.util:Print(string.format(
        "Join: %s (%s) drew %s frames from Initialize to its first frame, the longest %.1f s, which grew the Lua heap by %.0f MB. Slowest code: %s.",
        entry.name, entry.steamID, tostring(report.frames or "?"), report.longestFrame or 0, report.longestFrameHeap or 0, table.concat(slowestCode, ", ")
    ))

    if ( !report.sampleTotal ) then return end

    local sampled = {}
    for i = 1, #( report.samples or {} ) do
        sampled[i] = string.format("%s %d", report.samples[i][1], report.samples[i][2])
    end

    marauth.util:Print(string.format(
        "Join: %s (%s) took %d samples of running Lua inside frames over 1 s, one per million instructions (none means the engine, not Lua, held those frames). Most sampled: %s.",
        entry.name, entry.steamID, report.sampleTotal, #sampled > 0 and table.concat(sampled, ", ") or "none"
    ))
end

--- Closes a join when the player leaves before their client's boot report arrived, which it sends a minute after its first frame, and prints how far the join got and how long the server waited. A join that reached `PlayerReady` is reported as unfinished rather than failed, since the client may have frozen between being ready and drawing its first frame, or simply left within that minute.
---@realm server
---@param data table The `player_disconnect` game event.
function JOIN:OnDisconnect(data)
    if ( !istable(data) or !isnumber(data.userid) ) then return end

    local entry = self.entries[data.userid]
    if ( !entry ) then return end

    self.entries[data.userid] = nil

    local now = SysTime()
    local last = entry.steps[#entry.steps]

    marauth.util:PrintWarning(string.format(
        "%s: %s (%s) left after %.1f s (%s). Last step: %s at +%.1f s. Steps: %s.",
        entry.bReady and "Join unfinished, no boot report" or "Join failed", entry.name, entry.steamID, now - entry.startedAt, tostring(data.reason or "?"), last[1], last[2] - entry.startedAt, FormatSteps(entry, entry.steps)
    ))
end

gameevent.Listen("player_connect")
gameevent.Listen("player_disconnect")

hook.Add("player_connect", "marauth.join.connect", function(data)
    JOIN:OnConnect(data)
end)

hook.Add("player_disconnect", "marauth.join.disconnect", function(data)
    JOIN:OnDisconnect(data)
end)

hook.Add("ClientSignOnStateChanged", "marauth.join.signon", function(userID, _, newState)
    JOIN:OnSignOnState(userID, newState)
end)

hook.Add("PlayerInitialSpawn", "marauth.join.initialSpawn", function(client)
    JOIN:Step(client:UserID(), "initial spawn")
end)

hook.Add("PlayerReady", "marauth.join.ready", function(client)
    JOIN:OnReady(client)
end)

hook.Add("ClientBootReported", "marauth.join.bootReported", function(client, report)
    JOIN:OnBootReported(client, report)
end)
