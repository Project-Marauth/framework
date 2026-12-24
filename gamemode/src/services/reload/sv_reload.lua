---@class marauth.reload
--- Server half of the reload handshake. Every file the server hands the clients is recorded with its timestamp (`marauth.util:ScanClientFiles`); a client that has just been refreshed asks which of those moved since it last asked, and the server re-checks them and answers. One scan answers every client waiting at that moment, and a scan only ever answers queries that arrived before it started, so a second save landing between two scans can never be missed.
---@field pending table<Player, number> Clients waiting for an answer, mapped to the revision each one last synchronised to.
---@field lastScan number `SysTime()` of the most recent scan.
---@field synced table<Player, number> The revision each client was last told about, for the changes a development server sends unasked.
marauth.reload = marauth.reload or {}
marauth.reload.pending = marauth.reload.pending or {}
marauth.reload.synced = marauth.reload.synced or {}
marauth.reload.lastScan = marauth.reload.lastScan or 0

-- Who may trigger a scan. A scan re-checks every client file on disk, which is not free, so a player without the reload privilege cannot make the server do one on demand by default.
local assistMode = CreateConVar("marauth_reload_assist", "1", {FCVAR_ARCHIVE}, "Lua refresh handshake: 0 = off (clients re-run everything on a refresh), 1 = scans run for the server's own refreshes and for players with the reload privilege, 2 = also for anyone, rate-limited.")

-- Timer that runs the next scan.
local SCAN_TIMER = "marauth.reload.scan"

-- Seconds between two scans. Every client refreshed by the same save asks within a frame or two of the others, and they all share one scan.
local SCAN_INTERVAL = 0.5

-- Seconds between two scans when the only clients asking hold no reload privilege, at `marauth_reload_assist 2`.
local OPEN_SCAN_INTERVAL = 2

-- Largest list of changed files worth sending. Past it a client is told to re-run everything, which a branch switch would need anyway.
local MAX_REPORTED_CHANGES = 256

--- Scans the client files and answers every client waiting for one.
---@realm server
function marauth.reload:AnswerPending()
    local revision = marauth.util:ScanClientFiles()
    self.lastScan = SysTime()

    local pending = self.pending
    self.pending = {}

    for client, since in pairs(pending) do
        if ( IsValid(client) ) then
            self.synced[client] = revision

            local paths = marauth.util:GetClientChangesSince(since, MAX_REPORTED_CHANGES)

            net.Start("marauth.reload.changes")
                net.WriteBool(revision != nil)
                if ( revision != nil ) then
                    net.WriteInt(revision, 32)
                end
                net.WriteBool(paths != nil)
                if ( paths != nil ) then
                    net.WriteUInt(#paths, 16)
                    for i = 1, #paths do
                        net.WriteString(paths[i])
                    end
                end
                net.WriteBool(false)
            net.Send(client)
        end
    end
end

--- Arranges a scan no later than `delay` seconds from now. A scan already due sooner is left alone.
---@realm server
---@param delay number Seconds until the scan.
function marauth.reload:QueueScan(delay)
    local timeLeft = timer.TimeLeft(SCAN_TIMER)
    if ( timeLeft and timeLeft <= delay ) then return end

    timer.Create(SCAN_TIMER, math.max(0, delay), 1, function()
        marauth.reload:AnswerPending()
    end)
end

--- Seconds until the next scan may run, given the minimum spacing between two scans.
---@realm server
---@param interval number Minimum seconds between scans.
---@return number delay
function marauth.reload:GetScanDelay(interval)
    return math.max(0, self.lastScan + interval - SysTime())
end

--- Handles a client's question. A negative `since` is the handshake a client sends once it is in game: it learns the current revision and nothing runs, except on a development server (`marauth_devload`), which also lists everything that moved since it started so the client can catch up from its own disk. Otherwise the client joins the queue for the next scan, which a privileged player (or the server's own refresh) brings forward; a client nobody brings a scan forward for gives up after a few seconds and re-runs everything, exactly as it would without the handshake.
---@realm server
---@param client Player The asking client.
---@param since number The revision the client last synchronised to, or a negative number to synchronise.
function marauth.reload:HandleQuery(client, since)
    since = tonumber(since)
    if ( !since or since != since ) then return end

    local mode = assistMode:GetInt()
    if ( mode <= 0 ) then
        net.Start("marauth.reload.changes")
            net.WriteBool(false)
            net.WriteBool(false)
            net.WriteBool(since < 0)
        net.Send(client)

        return
    end

    if ( since < 0 ) then
        local revision = marauth.util.clientRevision
        local paths = {}

        if ( marauth.devload:IsEnabled() ) then
            revision = marauth.util:ScanClientFiles()
            paths = marauth.util:GetClientChangesSince(0, MAX_REPORTED_CHANGES)
        end

        self.synced[client] = revision

        net.Start("marauth.reload.changes")
            net.WriteBool(revision != nil)
            if ( revision != nil ) then
                net.WriteInt(revision, 32)
            end
            net.WriteBool(paths != nil)
            if ( paths != nil ) then
                net.WriteUInt(#paths, 16)
                for i = 1, #paths do
                    net.WriteString(paths[i])
                end
            end
            net.WriteBool(true)
        net.Send(client)

        return
    end

    self.pending[client] = math.floor(since)

    if ( client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA) ) then
        self:QueueScan(self:GetScanDelay(SCAN_INTERVAL))
    elseif ( mode >= 2 ) then
        self:QueueScan(self:GetScanDelay(OPEN_SCAN_INTERVAL))
    end
end

--- The server's own refresh: runs the pass, then answers any client already waiting, since the server's edit is exactly what they are waiting to hear about.
---@realm server
function marauth.reload:Request()
    self:Run()

    if ( next(self.pending) != nil ) then
        self:QueueScan(self:GetScanDelay(SCAN_INTERVAL))
    end
end

net.Receive("marauth.reload.query", function(len, client)
    local since = net.ReadInt(32)

    marauth.reload:HandleQuery(client, since)
end)

hook.Add("PlayerDisconnected", "marauth.reload.pending", function(client)
    marauth.reload.pending[client] = nil
    marauth.reload.synced[client] = nil
end)
