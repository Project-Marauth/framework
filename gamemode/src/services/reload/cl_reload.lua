---@class marauth.reload
--- Client half of the reload handshake. Once in game the client learns the server's current client-file revision; after every refresh it asks which files moved since that revision and re-runs only those. Without an answer (no handshake yet, the server opted out, or nobody brought a scan forward in time) it falls back to re-running everything, which is what a refresh cost before the handshake existed.
---@field revision number|nil The server revision this client is synchronised to, or nil before the first answer.
---@field bAwaiting boolean True while a question is out.
---@field bDirty boolean True when another refresh landed while a question was out, so a second one has to follow the answer.
marauth.reload = marauth.reload or {}
marauth.reload.bAwaiting = marauth.reload.bAwaiting or false
marauth.reload.bDirty = marauth.reload.bDirty or false

-- Timer that gives up on an unanswered question.
local TIMEOUT_TIMER = "marauth.reload.timeout"

-- Seconds to wait for the server before re-running everything.
local ANSWER_TIMEOUT = 5

-- A file under a gamemode's own `entities/` folder. The engine loads those itself, from the server's copy, whatever the loader reads from disk.
local ENGINE_TREE = "^[^/]+/entities/"

-- The paths in `paths` that the engine loaded rather than the loader.
local function FilterEngineLoaded(paths)
    local filtered = {}

    for i = 1, #paths do
        local path = paths[i]
        if ( isstring(path) and string.find(path, ENGINE_TREE) ) then
            filtered[#filtered + 1] = path
        end
    end

    return filtered
end

-- Builds the change set the reload pass expects from the list the server sent.
local function BuildChangeSet(paths)
    local changed = {}

    for i = 1, #paths do
        local path = paths[i]
        if ( isstring(path) ) then
            changed[path] = true
        end
    end

    return changed
end

--- Runs the refresh the engine just announced: asks the server what moved when the handshake is up, otherwise re-runs everything. A refresh that lands while a question is already out is folded into a follow-up question once the answer arrives.
---@realm client
function marauth.reload:Request()
    if ( !isnumber(self.revision) ) then
        self:Run()
        return
    end

    if ( self.bAwaiting ) then
        self.bDirty = true
        return
    end

    self.bAwaiting = true
    self.bDirty = false

    net.Start("marauth.reload.query")
        net.WriteInt(self.revision, 32)
    net.SendToServer()

    timer.Create(TIMEOUT_TIMER, ANSWER_TIMEOUT, 1, function()
        marauth.reload:HandleTimeout()
    end)
end

--- Gives up on an unanswered question and re-runs everything.
---@realm client
function marauth.reload:HandleTimeout()
    if ( !self.bAwaiting ) then return end

    self.bAwaiting = false
    self.bDirty = false

    self:Run()
end

--- Runs the changes a development server reported without being asked: the listed files, or everything when it could not list them. An empty list runs nothing.
---@realm client
---@param paths table|nil Changed LUA-relative paths.
function marauth.reload:RunReported(paths)
    if ( !istable(paths) ) then
        self:Run()
    elseif ( paths[1] != nil ) then
        self:Run(BuildChangeSet(paths))
    end
end

--- Handles the server's answer. `paths` is the list of client files that moved since the revision the client asked about, or nil when the server could not say (handshake off, or too many to list), in which case everything runs again. A synchronising answer only records the revision. With development hot loading on (`marauth_devload`), two more answers do work: the synchronising one lists what moved since the server started, which a client runs from disk to catch up (all of it when it booted from the server's stale copy, only the engine-loaded entity files when its own boot already read the disk), and an answer nobody asked for is the server's file watcher reporting a save.
---@realm client
---@param revision number|nil The server's revision after its scan.
---@param paths table|nil Changed LUA-relative paths.
---@param bSync boolean True for the answer to the in-game handshake.
function marauth.reload:HandleAnswer(revision, paths, bSync)
    self.revision = isnumber(revision) and revision or nil

    local bDisk = self.revision != nil and marauth.devload:IsActive()

    if ( bSync ) then
        if ( bDisk and !marauth.devload.bBootedFromDisk ) then
            self:RunReported(paths)
        elseif ( bDisk and istable(paths) ) then
            self:RunReported(FilterEngineLoaded(paths))
        end

        return
    end

    if ( !self.bAwaiting ) then
        if ( bDisk ) then
            self:RunReported(paths)
        end

        return
    end

    timer.Remove(TIMEOUT_TIMER)
    self.bAwaiting = false

    if ( istable(paths) ) then
        self:Run(BuildChangeSet(paths))
    else
        self:Run()
    end

    if ( self.bDirty ) then
        self.bDirty = false
        self:Request()
    end
end

net.Receive("marauth.reload.changes", function()
    local revision
    if ( net.ReadBool() ) then
        revision = net.ReadInt(32)
    end

    local paths
    if ( net.ReadBool() ) then
        paths = {}
        for i = 1, net.ReadUInt(16) do
            paths[i] = net.ReadString()
        end
    end

    local bSync = net.ReadBool()

    marauth.reload:HandleAnswer(revision, paths, bSync == true)
end)

hook.Add("InitPostEntity", "marauth.reload.handshake", function()
    net.Start("marauth.reload.query")
        net.WriteInt(-1, 32)
    net.SendToServer()
end)
