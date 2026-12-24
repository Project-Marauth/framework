---@class marauth.reload
--- The file watcher behind development hot loading (`marauth_devload`, see `boot/sh_devload.lua`). The engine's own refresh does not reliably notice a save when the gamemode folders are symlinks, so with the switch on the server walks them itself, one subtree at a time through the native module, and compares each file's write time with the last one it saw. A change is given a moment to settle, then the server runs its own reload and sends every client the files that moved, which they load from their own disks. Without the native module nothing is watched; `marauth_devload_sync` still does the same work on demand.
---@field watch table Watcher state: `stamps` (path to last write time seen), `primed` (subtrees walked at least once), `loose` (changed paths waiting for the next reload), `cursor` (the subtree walked last).
marauth.reload = marauth.reload or {}
marauth.reload.watch = marauth.reload.watch or { stamps = {}, primed = {}, loose = {}, cursor = 0 }

-- Timer that walks the next subtree.
local WATCH_TIMER = "marauth.reload.watch"

-- Seconds between two walks. One walk covers one subtree and costs from a few milliseconds to about 25, so the whole tree is seen every couple of seconds without a visible hitch.
local WATCH_INTERVAL = 0.5

-- Timer that runs the reload once a burst of saves has settled.
local SETTLE_TIMER = "marauth.reload.settle"

-- Seconds a change waits for more to follow. A save that touches several files, or an editor that writes one in two steps, becomes one reload.
local SETTLE_DELAY = 0.6

-- The folders under a gamemode that hold Lua: its own tree and the `entities/` folder the engine loads.
local WATCHED_FOLDERS = { "gamemode", "entities" }

-- The engine-loaded half of a gamemode, whose files no include ever signs.
local ENGINE_TREE = "/entities"

-- Every subtree worth walking: the two folders of the framework and of the running gamemode.
local function GetWatchedTrees()
    local trees = {}
    local roots = { "marauth", engine.ActiveGamemode() }

    for i = 1, #roots do
        if ( i == 1 or roots[i] != roots[1] ) then
            for j = 1, #WATCHED_FOLDERS do
                trees[#trees + 1] = roots[i] .. "/" .. WATCHED_FOLDERS[j]
            end
        end
    end

    return trees
end

-- Whole-second signature for a native write time, in the form the loader records.
local function ToSignature(stamp)
    return "t" .. math.floor(stamp / 1000000)
end

--- Notes that a watched file moved: forgets its recorded signature, so the reload runs it and the client scan reports it even when the save landed in the same second as the last one, and schedules the reload.
---@realm server
---@param path string LUA-relative path.
function marauth.reload:MarkChanged(path)
    local loose = self.watch.loose

    marauth.util:InvalidateFile(path)
    loose[#loose + 1] = path

    timer.Create(SETTLE_TIMER, SETTLE_DELAY, 1, function()
        marauth.reload:FlushWatch()
    end)
end

--- Walks one watched subtree and marks every Lua file in it whose write time moved since the last walk. The first walk of a subtree only records what is there, apart from a file whose recorded signature is already out of date, which is a save the engine missed before the watcher started. A file seen for the first time after that is a new file. Files under an engine-loaded `entities/` folder are registered as client files as they are found, because no include does that for them.
---@realm server
---@param tree string LUA-relative subtree, e.g. `"marauth/gamemode"`.
---@return boolean bChanged True when the walk marked at least one file.
function marauth.reload:WatchTree(tree)
    local watch = self.watch
    local marked = #watch.loose
    local bPrimed = watch.primed[tree] == true
    local bEngineTree = string.EndsWith(tree, ENGINE_TREE)
    local signatures = marauth.util.fileSignatures
    local found = {}

    marauth.native.ScanTree(tree, found)

    for path, stamp in pairs(found) do
        if ( string.EndsWith(path, ".lua") ) then
            local previous = watch.stamps[path]
            watch.stamps[path] = stamp

            if ( previous == nil ) then
                if ( bEngineTree ) then
                    marauth.util:WatchClientFile(path, bPrimed)
                end

                local known = signatures[path]

                if ( bPrimed or ( known != nil and known != ToSignature(stamp) ) ) then
                    self:MarkChanged(path)
                end
            elseif ( previous != stamp ) then
                self:MarkChanged(path)
            end
        end
    end

    watch.primed[tree] = true

    return #watch.loose > marked
end

--- Walks the next watched subtree. When that finds a change the other subtrees are walked at once, so a save that spans the framework and the schema reaches the same reload instead of two.
---@realm server
function marauth.reload:WatchStep()
    if ( !marauth.devload:IsEnabled() ) then return end
    if ( !marauth.native or !isfunction(marauth.native.ScanTree) ) then return end

    local watch = self.watch
    local trees = GetWatchedTrees()

    watch.cursor = watch.cursor % #trees + 1

    if ( !self:WatchTree(trees[watch.cursor]) ) then return end

    for i = 1, #trees do
        if ( i != watch.cursor ) then
            self:WatchTree(trees[i])
        end
    end
end

--- Sends every connected player the client files that moved since they were last told, through the same scan that answers a client's own question.
---@realm server
function marauth.reload:Push()
    for _, client in player.Iterator() do
        if ( !client:IsBot() and self.pending[client] == nil ) then
            self.pending[client] = self.synced[client] or 0
        end
    end

    if ( next(self.pending) != nil ) then
        self:QueueScan(0)
    end
end

--- Runs the reload the watcher scheduled: the server's own pass, with the changed files the walk never reaches run by name, then the push to the clients.
---@realm server
function marauth.reload:FlushWatch()
    local loose = self.watch.loose
    self.watch.loose = {}

    self:Run(nil, loose)
    self:Push()
end

timer.Create(WATCH_TIMER, WATCH_INTERVAL, 0, function()
    marauth.reload:WatchStep()
end)

--- Console command: marauth_devload_sync Runs the server's reload and sends the clients everything that moved, without waiting for the watcher. The way to hot load on a development server without the native module. Needs `marauth_devload 1`; admin-gated when a player runs it.
---@realm server
concommand.Add("marauth_devload_sync", function(client)
    if ( marauth.util:IsValidPlayer(client) and !client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA) ) then return end
    if ( !marauth.devload:IsEnabled() ) then return end

    marauth.reload:FlushWatch()
end)
