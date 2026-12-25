---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

-- Filename-prefix lookup used by realm detection. Anything not in the table is treated as shared, including the explicit `sh_` prefix and unprefixed files.
local REALM_BY_PREFIX = {
    ["cl_"] = "client",
    ["sv_"] = "server",
    ["sh_"] = "shared",
}

-- Extensions we are willing to route through Include().
local LUA_EXTENSION = ".lua"

-- Profiler handle. Captured once because `marauth.util.profile` keeps its table identity across an autorefresh; the live stats table is read through it per call, because that one is swapped whenever a pass opens.
local PROFILE = marauth.util.profile

-- Per-include cost accumulators. The realm dispatchers call `SafeAddCS` and `SafeInclude` themselves, so this is how the two costs come back out separately without threading a return value through every branch. A file included from inside another file (an entity's `init.lua` pulling in its `shared.lua`) nests, so these figures are inclusive of children; the pass totals accumulate inside the two helpers instead, where every engine call is counted exactly once.
local lastAddcsTime = 0
local lastRunTime = 0

--- Determines the intended realm of a Lua file from its filename prefix. Inspects only the filename component (not the directory path). The check is case-insensitive. Recognised prefixes: `cl_` -> "client", `sv_` -> "server", `sh_` or anything else -> "shared" (default). Used internally by `Include` and `IncludeDirectory` to route files to the correct side automatically when no explicit realm is provided.
---@realm shared
---@param path string A filename or path. Only the final filename segment is examined (e.g. `"src/cl_init.lua"` inspects `"cl_init.lua"`).
---@return string realm `"client"`, `"server"`, or `"shared"`.
function marauth.util:DetectFileRealm(path)
    local fileName = string.GetFileFromFilename(path)
    if ( !isstring(fileName) or fileName == "" ) then
        return "shared"
    end

    local lower = ( utf8 and utf8.lower ) and utf8.lower(fileName) or string.lower(fileName)

    return REALM_BY_PREFIX[string.sub(lower, 1, 3)] or "shared"
end

-- Runs a file: from this machine's own disk when development hot loading is on (see `boot/sh_devload.lua`), otherwise through the engine.
local function RunFile(path)
    local devload = marauth.devload
    if ( CLIENT and devload and devload:IsActive() ) then
        return devload:Include(path)
    end

    return include(path)
end

-- Protected include: a single malformed file should never take the boot down. A language file this realm does not read is not run at all (see `marauth.language:SkipsFile`).
local function SafeInclude(path)
    local language = marauth.language
    if ( language and language.SkipsFile and language:SkipsFile(path) ) then return nil end

    local startTime = SysTime()
    local ok, result = pcall(RunFile, path)
    local elapsed = SysTime() - startTime

    local stats = PROFILE.current
    stats.includeTime = stats.includeTime + elapsed
    lastRunTime = lastRunTime + elapsed

    if ( !ok ) then
        marauth.util:PrintWarning("Failed to include file: " .. path .. " - Error: " .. tostring(result))
        return nil
    end

    return result
end

-- Protected AddCSLuaFile: same rationale as SafeInclude.
local function SafeAddCS(path)
    local startTime = SysTime()
    local ok, err = pcall(AddCSLuaFile, path)
    local elapsed = SysTime() - startTime

    local stats = PROFILE.current
    stats.addcsTime = stats.addcsTime + elapsed
    lastAddcsTime = lastAddcsTime + elapsed

    if ( !ok ) then
        marauth.util:PrintWarning("Failed to AddCSLuaFile for: " .. path .. " - Error: " .. tostring(err))
    end
end

-- Strip leading slashes and normalise backslashes to forward slashes.
local function NormalizePath(path)
    path = string.gsub(path, "\\", "/")
    path = string.gsub(path, "^/+", "")

    return path
end

-- Incremental-reload bookkeeping. `fileSignatures` maps a normalised LUA-relative path to the change signature the file carried when it was last included; `fileResults` remembers what that include returned, so a file skipped as unchanged still hands its caller the same answer (addon and schema boot files signal "do not load me" by returning false). Both hang off `marauth.util` so an autorefresh of this very file cannot wipe the baseline.
marauth.util.fileSignatures = marauth.util.fileSignatures or {}
marauth.util.fileResults = marauth.util.fileResults or {}

-- Server-side record of every file the clients were handed through `AddCSLuaFile`, for the reload handshake in `services/reload/`. `clientFiles` maps a path to the signature it had the last time the clients were told about it, `clientChanges` maps a path to the revision at which it last changed, and `clientRevision` is the counter those revisions come from. Kept apart from `fileSignatures` on purpose: that baseline moves whenever the server re-runs a file, and a shared file the server has already reloaded still has to be reported to the clients.
marauth.util.clientFiles = marauth.util.clientFiles or {}
marauth.util.clientChanges = marauth.util.clientChanges or {}
marauth.util.clientRevision = marauth.util.clientRevision or 0

-- True only while an incremental reload pass is open. Outside a pass (cold boot, or any loader call made during normal play) every file is included unconditionally, so change detection can never affect the initial load order.
local bReloadPass = false

-- Nesting depth of the forced-include scopes opened by PushForcedIncludes. Non-zero means change detection is suspended for everything running underneath.
local forceDepth = 0

-- The open pass's change oracle, or nil. A set of every LUA-relative path known to have changed, supplied by whoever opened the pass; while it is present it answers every change question outright and no file is stat'ed at all. Clients use it, because the files the server hands them carry no timestamp and cannot be read back, so the server tells them what changed instead.
local passChanged = nil

-- Nesting depth of the listing scopes opened by `BeginListingCache`. Directory listings are memoized while it is non-zero or a pass is open.
local listingDepth = 0

-- The directory listing memo, keyed by `file.Find` pattern. Nothing on disk changes during one boot sweep or one reload pass, so a directory is listed at most once per scope however many loaders ask about it. Nil whenever no scope is open, so a call made during normal play always sees the filesystem as it is.
local listingMemo = nil

-- Gamemode folders whose Lua the server can stat straight off disk, memoized per folder. See `ResolveDiskRoot`.
local diskRoots = {}

-- True when files under the gamemode folder `root` can be looked up through the `MOD` path as `gamemodes/<root>/...` rather than through `LUA`. The answers are identical, but a `LUA` lookup probes every addon mounted on the server before it reaches the gamemodes folder, which made each `file.Time`, `file.Find` and `file.Exists` the loader issued cost the better part of a millisecond. Only trusted when the gamemode's own `init.lua` resolves to the same file both ways, so a gamemode shipped inside a Workshop addon keeps using `LUA`. Server only; a client's gamemode Lua does not live on its disk.
local function ResolveDiskRoot(root)
    local cached = diskRoots[root]
    if ( cached != nil ) then return cached end

    local bOnDisk = false

    if ( SERVER ) then
        local probe = root .. "/gamemode/init.lua"
        local stamp = file.Time(probe, "LUA")
        bOnDisk = stamp > 1 and stamp == file.Time("gamemodes/" .. probe, "MOD")
    end

    diskRoots[root] = bOnDisk

    return bOnDisk
end

-- Timestamps from the native module's directory scans, or nil when the module is absent or no scope is open. Maps a LUA-relative path to its last-write time in microseconds; filled one gamemode subtree (`<gamemode>/gamemode`, `<gamemode>/entities`) at a time, the first time a file under it is asked about, and dropped with the listing memo. One native walk of a subtree costs about what a few hundred `file.Time` calls do and answers for every file in it.
local nativeStamps = nil

-- Subtrees `nativeStamps` already holds, so each is walked once per scope.
local nativeScanned = nil

-- Starts native timestamp memoization for a new scope, when the native module can provide it.
local function BeginNativeStamps()
    if ( !SERVER or nativeStamps ) then return end
    if ( !marauth.native or !isfunction(marauth.native.ScanTree) ) then return end

    nativeStamps = {}
    nativeScanned = {}
end

-- Ends native timestamp memoization; the next scope walks again.
local function EndNativeStamps()
    nativeStamps = nil
    nativeScanned = nil
end

-- The native last-write time of `path`, or nil when there is no scan to answer from or the file is not on disk under a scanned gamemode subtree.
local function GetNativeStamp(path)
    if ( !nativeStamps ) then return nil end

    local subtree, folder = string.match(path, "^(([^/]+)/[^/]+)/")
    if ( !subtree or !ResolveDiskRoot(folder) ) then return nil end

    if ( !nativeScanned[subtree] ) then
        nativeScanned[subtree] = true
        marauth.native.ScanTree(subtree, nativeStamps)
    end

    return nativeStamps[path]
end

-- Translates a LUA-relative path into the path and search path that answer metadata questions about it fastest. See `ResolveDiskRoot`.
local function ResolveSearch(path)
    local root = string.match(path, "^([^/]+)/")
    if ( root and ResolveDiskRoot(root) ) then
        return "gamemodes/" .. path, "MOD"
    end

    return path, "LUA"
end

-- Shallow copy of an array, so a cached listing handed to a caller that sorts it cannot reorder what the next caller sees.
local function CopyArray(source)
    local copy = {}
    for i = 1, #source do
        copy[i] = source[i]
    end

    return copy
end

-- Lower-cased set view of a name array, for existence checks answered from a listing.
local function BuildNameSet(names)
    local set = {}
    for i = 1, #names do
        set[string.lower(names[i])] = true
    end

    return set
end

-- An empty listing, shared by every directory known not to exist.
local EMPTY_LISTING = { {}, {}, {}, {} }

-- Splits a `<directory>/*` pattern into the parent directory pattern and the directory's own name, or returns nil for any other shape of pattern.
local function SplitListingPattern(pattern)
    local parent, name = string.match(pattern, "^(.*/)([^/]+)/%*$")
    if ( !parent ) then
        parent = ""
        name = string.match(pattern, "^([^/]+)/%*$")
    end

    if ( !name or string.find(name, "*", 1, true) ) then return nil end

    return parent .. "*", name
end

-- Returns the memoized listing for `pattern`: `{ files, directories, fileSet, directorySet }`. When the parent directory has already been listed and has no subdirectory by that name, the empty answer comes from the memo with no filesystem call; loaders probe a fixed set of optional subdirectories (`factions/`, `items/`, `entities/weapons/`, ...) in every addon, and most of them do not exist.
local function GetListing(pattern)
    local cached = listingMemo[pattern]
    if ( cached ) then return cached end

    local parentPattern, name = SplitListingPattern(pattern)
    local parent = parentPattern and listingMemo[parentPattern]
    if ( parent and !parent[4][string.lower(name)] ) then
        listingMemo[pattern] = EMPTY_LISTING
        return EMPTY_LISTING
    end

    local resolved, gamePath = ResolveSearch(pattern)
    local files, directories = file.Find(resolved, gamePath)
    files = files or {}
    directories = directories or {}

    cached = { files, directories, BuildNameSet(files), BuildNameSet(directories) }
    listingMemo[pattern] = cached

    return cached
end

--- Lists a directory through `file.Find`, reusing the result for the rest of an open listing scope or reload pass. Always returns two arrays, empty rather than nil when the directory does not exist, and fresh copies each call so a caller that sorts or trims them cannot corrupt the memo. On the server, gamemode directories are listed through the `MOD` path (see `ResolveDiskRoot`).
---@realm shared
---@param pattern string A `file.Find` pattern, e.g. `"marauth/gamemode/addons/*"`.
---@return table files Matching file names.
---@return table directories Matching directory names.
function marauth.util:FindCached(pattern)
    if ( !listingMemo ) then
        local resolved, gamePath = ResolveSearch(pattern)
        local files, directories = file.Find(resolved, gamePath)
        return files or {}, directories or {}
    end

    local cached = GetListing(pattern)

    return CopyArray(cached[1]), CopyArray(cached[2])
end

-- Drops every listing scope still open. Scopes are opened and closed within one synchronous sweep, so one surviving into the next tick can only have been left open by an error, and a memo that outlived its sweep would answer from a stale tree forever.
local function CloseLeakedListingScopes()
    if ( listingDepth == 0 ) then return end

    listingDepth = 0

    if ( !bReloadPass ) then
        listingMemo = nil
        EndNativeStamps()
    end
end

--- Opens a listing scope: until the matching `EndListingCache`, every directory listed through `FindCached`, `FileExists` or `IsDirectory` is listed once and answered from memory afterwards. For sweeps that walk a tree which cannot change underneath them, such as the boot sequence. Scopes nest and must be closed within the same tick; always pair the calls.
---@realm shared
function marauth.util:BeginListingCache()
    if ( listingDepth == 0 ) then
        timer.Simple(0, CloseLeakedListingScopes)
    end

    listingDepth = listingDepth + 1
    listingMemo = listingMemo or {}
    BeginNativeStamps()
end

--- Closes the innermost listing scope. The memo is dropped once no scope and no reload pass remains open.
---@realm shared
function marauth.util:EndListingCache()
    listingDepth = math.max(0, listingDepth - 1)

    if ( listingDepth == 0 and !bReloadPass ) then
        listingMemo = nil
        EndNativeStamps()
    end
end

--- True when a Lua file exists at `path`. Inside a listing scope or reload pass the answer comes from the parent directory's listing, which the loaders need anyway; outside one it is a single lookup, through the `MOD` path on the server where that is safe.
---@realm shared
---@param path string LUA-relative file path.
---@return boolean bExists
function marauth.util:FileExists(path)
    if ( !isstring(path) or path == "" ) then return false end

    path = NormalizePath(path)

    if ( !listingMemo ) then
        local resolved, gamePath = ResolveSearch(path)
        return file.Exists(resolved, gamePath)
    end

    local directory = string.GetPathFromFilename(path)
    local listing = GetListing(directory .. "*")

    return listing[3][string.lower(string.GetFileFromFilename(path))] == true
end

--- True when a directory exists at `path`. Answered from the parent's listing inside a listing scope or reload pass, like `FileExists`.
---@realm shared
---@param path string LUA-relative directory path. A trailing slash is optional.
---@return boolean bExists
function marauth.util:IsDirectory(path)
    if ( !isstring(path) or path == "" ) then return false end

    path = string.gsub(NormalizePath(path), "/+$", "")

    if ( !listingMemo ) then
        local resolved, gamePath = ResolveSearch(path)
        return file.IsDir(resolved, gamePath)
    end

    local parent = string.GetPathFromFilename(path)
    local listing = GetListing(parent .. "*")

    return listing[4][string.lower(string.GetFileFromFilename(path))] == true
end

-- The pass-scoped signature memo. Nothing on disk changes mid-pass, so a file is inspected at most once even though a loader asks about it, `Include` asks again, and `Include` asks a third time to record the new baseline. The memo only exists while a pass is open: between passes a file may legitimately have changed. The counters and timings that used to live beside it now hang off the profiler's live pass (`marauth.util.profile.current`), so the boot sweep is recorded the same way a reload is and neither can clobber the other's numbers.
local passSignatures = nil

-- Change signature for a LUA-relative file, or nil when the file yields no usable signal. The signature is the file's modification time in whole seconds, from the native scan when one is open and otherwise from `file.Time` looked up through `ResolveSearch`, so a gamemode file costs one stat rather than a probe of every mounted addon. Both sources are reduced to the same `t<seconds>` form on purpose: a file signed outside a scope (the engine's own entity sweep runs between two) and checked inside one must compare equal, or every such file would be reported as changed. Clients never have one: the gamemode Lua a server hands them carries no timestamp and `file.Read` refuses to return it, so a client learns what changed from the server instead (see `BeginReloadPass`).
local function GetFileSignature(path)
    if ( CLIENT ) then return nil end

    local cached = passSignatures and passSignatures[path]
    if ( cached != nil ) then
        return cached or nil
    end

    local stats = PROFILE.current
    local startTime = SysTime()
    stats.signatureCount = stats.signatureCount + 1

    local stamp = GetNativeStamp(path)

    if ( stamp ) then
        stamp = math.floor(stamp / 1000000)
    else
        local resolved, gamePath = ResolveSearch(path)
        stamp = file.Time(resolved, gamePath)
    end

    local signature = ( isnumber(stamp) and stamp > 0 ) and ( "t" .. stamp ) or nil

    if ( passSignatures ) then
        passSignatures[path] = signature or false
    end

    stats.signatureTime = stats.signatureTime + ( SysTime() - startTime )

    return signature
end

-- Records the outcome of an include so the next reload pass can decide whether the file has to run again, and returns the signature it recorded. Signing on cold boot too is what gives the first reload a baseline to compare against.
local function SignFile(path, result)
    local signature = GetFileSignature(path)

    marauth.util.fileSignatures[path] = signature
    marauth.util.fileResults[path] = result

    return signature
end

-- Notes that the clients were handed `path`, for the reload handshake. A path seen for the first time during a reload pass is a file the clients have never run, so it is reported as changed; one seen on the initial load is just the baseline.
local function TrackClientFile(path, signature)
    local tracker = marauth.util
    if ( tracker.clientFiles[path] != nil ) then return end

    tracker.clientFiles[path] = signature or false

    if ( !bReloadPass ) then return end

    tracker.clientRevision = tracker.clientRevision + 1
    tracker.clientChanges[path] = tracker.clientRevision
end

--- Re-checks every file the clients were handed and records a new revision for each one whose signature moved since they were last told about it. Returns the current revision. Server only; the reload handshake in `services/reload/sv_reload.lua` runs it just before answering a client, so the answer covers edits the server itself never reloaded (a `cl_` file never triggers a server-side refresh).
---@realm server
---@return number revision The client revision after the scan.
function marauth.util:ScanClientFiles()
    self:BeginListingCache()

    for path, known in pairs(self.clientFiles) do
        local signature = GetFileSignature(path) or false

        if ( signature != known ) then
            self.clientFiles[path] = signature
            self.clientRevision = self.clientRevision + 1
            self.clientChanges[path] = self.clientRevision
        end
    end

    self:EndListingCache()

    return self.clientRevision
end

--- Records a file the clients run that never passes through `Include`, such as one under a gamemode's engine-loaded `entities/` folder, so the reload handshake reports it like any other. Does nothing for a path already known.
---@realm server
---@param path string LUA-relative path.
---@param bChanged? boolean True when the clients have never run the file as it now is, which reports it as changed at once.
function marauth.util:WatchClientFile(path, bChanged)
    path = NormalizePath(path)

    if ( self.clientFiles[path] != nil ) then return end

    self.clientFiles[path] = GetFileSignature(path) or false

    if ( !bChanged ) then return end

    self.clientRevision = self.clientRevision + 1
    self.clientChanges[path] = self.clientRevision
end

--- Forgets what is known about a file, so the next reload pass runs it again and the next client scan reports it. For a caller that knows the file moved by a finer measure than the whole-second signatures can show.
---@realm server
---@param path string LUA-relative path.
function marauth.util:InvalidateFile(path)
    path = NormalizePath(path)

    self.fileSignatures[path] = nil

    if ( self.clientFiles[path] != nil ) then
        self.clientFiles[path] = false
    end
end

--- Returns every client file that changed after `revision`, or nil when more than `limit` did, which tells the caller to fall back to a full reload rather than ship an enormous list.
---@realm server
---@param revision number The revision the asking client last synchronised to.
---@param limit number Largest list worth sending.
---@return table|nil paths Changed LUA-relative paths, or nil past the limit.
function marauth.util:GetClientChangesSince(revision, limit)
    local paths = {}

    for path, changedAt in pairs(self.clientChanges) do
        if ( changedAt > revision ) then
            paths[#paths + 1] = path

            if ( #paths > limit ) then return nil end
        end
    end

    return paths
end

--- Opens an incremental reload pass. While a pass is open, `Include` skips any file whose change signature matches the one recorded on its last include, and loaders that prime a global before running a file (items, factions, classes, entities) skip the whole prime/register cycle for unchanged units. `changed`, when given, is the authoritative set of paths that changed (`{ [path] = true }`); it replaces the signature checks entirely, which is how a client reloads only what the server says moved. Always pair with `EndReloadPass`, including on the error path: a pass left open would keep suppressing includes outside a reload.
---@realm shared
---@param changed? table<string, boolean> Set of LUA-relative paths known to have changed.
function marauth.util:BeginReloadPass(changed)
    bReloadPass = true
    passSignatures = {}
    passChanged = istable(changed) and changed or nil
    listingMemo = {}
    forceDepth = 0

    EndNativeStamps()
    BeginNativeStamps()

    PROFILE.reloadIndex = ( PROFILE.reloadIndex or 0 ) + 1

    self:BeginPass("reload#" .. PROFILE.reloadIndex)
end

--- Closes the incremental reload pass opened by `BeginReloadPass` and reports what it did. `included`/`skipped` count files; `includeTime` is the time spent actually running them and `signatureTime` the time spent deciding, both in seconds. Whatever a caller's own clock shows on top of those two is directory walking and loader bookkeeping. The returned table is the sealed profiler pass, so it also carries `addcsTime`, the per-subsystem rollup and (at `marauth_profile 1`) a record per file: the five original keys keep their names and meaning.
---@realm shared
---@return table stats `{ included, skipped, includeTime, signatureTime, signatureCount, ... }`.
function marauth.util:EndReloadPass()
    bReloadPass = false
    passSignatures = nil
    passChanged = nil

    if ( listingDepth == 0 ) then
        listingMemo = nil
        EndNativeStamps()
    end

    return self:EndPass()
end

--- True while an incremental reload pass is open.
---@realm shared
---@return boolean bReloading
function marauth.util:IsReloadPass()
    return bReloadPass
end

--- Opens a scope in which change detection is suspended: every `Include` inside it runs its file for real. Loaders that prime a global (`ITEM`, `FACTION`, `ENT`, `SWEP`, ...) and then run a file must open one around the whole prime/run/register cycle, because the global starts blank and only the files that run can fill it back in. A scope rather than a per-call flag, because the file being run may pull in further files of its own, the toolgun's `init.lua` includes its `shared.lua` and `cl_viewscreen.lua`, and those are invisible to the loader that started the cycle. Always pair with `PopForcedIncludes`.
---@realm shared
function marauth.util:PushForcedIncludes()
    forceDepth = forceDepth + 1
end

--- Closes the innermost scope opened by `PushForcedIncludes`.
---@realm shared
function marauth.util:PopForcedIncludes()
    forceDepth = math.max(0, forceDepth - 1)
end

--- True when a reload pass is open and `path` has not changed since it was last included. Always false outside a pass, and false whenever the file yields no change signature at all, so callers degrade to a full reload rather than to a stale one. A pass opened with a change set answers from the set instead. Loaders that build a definition by priming a global and running a file must consult this BEFORE priming: re-running the unit from a blank template and registering the result would discard everything the skipped file had set.
---@realm shared
---@param path string Path to the Lua file, relative to the `LUA` mount point.
---@return boolean bUnchanged
function marauth.util:IsFileUnchanged(path)
    if ( !bReloadPass or forceDepth > 0 ) then return false end
    if ( !isstring(path) or path == "" ) then return false end

    path = NormalizePath(path)

    if ( passChanged ) then
        return passChanged[path] != true
    end

    local signature = GetFileSignature(path)
    if ( !signature ) then return false end

    return self.fileSignatures[path] == signature
end

--- True when a reload pass is open and no `.lua` file anywhere under `directory` has changed since it was last included. Recurses into subdirectories and stops at the first change it finds; a pass opened with a change set only has to look for a changed path under the directory, without listing it at all. Loaders use this to drop an entire unit (an addon, an entity folder) in one test, skipping not just its includes but the whole machinery around them (framework subdir walks, registry sweeps, entity scans, `OnLoaded`, hook re-attachment).
---@realm shared
---@param directory string LUA-relative directory. A trailing slash is optional.
---@return boolean bUnchanged
function marauth.util:IsDirectoryUnchanged(directory)
    if ( !bReloadPass or forceDepth > 0 ) then return false end
    if ( !isstring(directory) or directory == "" ) then return false end

    directory = NormalizePath(directory)
    if ( !string.EndsWith(directory, "/") ) then
        directory = directory .. "/"
    end

    if ( passChanged ) then
        local prefixLength = #directory

        for path in pairs(passChanged) do
            if ( string.sub(path, 1, prefixLength) == directory ) then
                return false
            end
        end

        return true
    end

    local listing = GetListing(directory .. "*")
    local files = listing[1]
    local directories = listing[2]

    for i = 1, #files do
        local fileName = files[i]
        if ( string.EndsWith(fileName, LUA_EXTENSION) and !self:IsFileUnchanged(directory .. fileName) ) then
            return false
        end
    end

    for i = 1, #directories do
        if ( !self:IsDirectoryUnchanged(directory .. directories[i]) ) then
            return false
        end
    end

    return true
end

--- Records a change baseline for every `.lua` file under `directory` that does not have one yet. Loaders call it once a unit has loaded, because a unit's own files can pull in siblings with a plain `include` (an entity's `init.lua` and its `shared.lua`) and a map config folder holds files for maps other than the current one; neither is ever signed by `Include`, and an unsigned file reads as changed on every pass, which made those units reload on every refresh whether or not anything in them moved. Server only, like every signature.
---@realm shared
---@param directory string LUA-relative directory. A trailing slash is optional.
function marauth.util:SignDirectory(directory)
    if ( CLIENT ) then return end
    if ( !isstring(directory) or directory == "" ) then return end

    directory = NormalizePath(directory)
    if ( !string.EndsWith(directory, "/") ) then
        directory = directory .. "/"
    end

    local files, directories = self:FindCached(directory .. "*")

    for i = 1, #files do
        local path = directory .. files[i]

        if ( string.EndsWith(path, LUA_EXTENSION) and self.fileSignatures[path] == nil ) then
            self.fileSignatures[path] = GetFileSignature(path)
        end
    end

    for i = 1, #directories do
        self:SignDirectory(directory .. directories[i])
    end
end

--- Drops every recorded change signature, so the next reload pass re-includes the entire tree. Use when a partial reload has left the realm in a state a full pass would fix.
---@realm shared
function marauth.util:ResetFileTracking()
    self.fileSignatures = {}
    self.fileResults = {}
end

-- Per-realm dispatch. Each branch returns whatever Include() should return when its realm is chosen.
local REALM_DISPATCH = {
    client = function(path)
        if ( SERVER ) then
            SafeAddCS(path)
            return true
        end

        return SafeInclude(path)
    end,

    server = function(path)
        if ( SERVER ) then
            return SafeInclude(path)
        end

        return false
    end,

    shared = function(path)
        if ( SERVER ) then
            SafeAddCS(path)
        end

        return SafeInclude(path)
    end,
}

--- Includes a Lua file with automatic realm-based routing. Normalises path separators and strips leading slashes, then detects the realm via `DetectFileRealm` if no hint is provided. Routing: "client" calls `AddCSLuaFile` only on the server and `include` on the client; "server" calls `include` on the server only and is a no-op on the client; "shared" calls both `AddCSLuaFile` and `include` on the server and `include` on the client. Both `AddCSLuaFile` and `include` are wrapped with `pcall` so one bad file cannot halt the boot sequence, and a warning is printed on failure. Returns false for invalid or non-`.lua` paths. During an incremental reload pass (see `BeginReloadPass`) a file whose change signature still matches the one recorded on its last include is not run again; the value that include returned is replayed instead.
---@realm shared
---@param path string Path to the Lua file, relative to the `LUA` mount point.
---@param realm? string Realm override: `"client"`, `"server"`, or `"shared"`. Detected automatically from the filename prefix when omitted.
---@param bForce? boolean Run the file even if a reload pass would otherwise skip it as unchanged. Required when the file is one part of a multi-file unit whose sibling changed, because the unit's global has already been re-primed from a blank template.
---@return boolean attempted True if an include or AddCSLuaFile was attempted, false on invalid input.
function marauth.util:Include(path, realm, bForce)
    if ( !isstring(path) or path == "" ) then
        marauth.util:PrintError("Include: Invalid path parameter provided")
        return false
    end

    if ( !string.EndsWith(path, LUA_EXTENSION) ) then
        marauth.util:PrintWarning("Include: Path does not end with .lua: " .. path)
        return false
    end

    path = NormalizePath(path)

    if ( !bForce and forceDepth == 0 and self:IsFileUnchanged(path) ) then
        local stats = PROFILE.current
        stats.skipped = stats.skipped + 1
        self:RecordSkip(path)

        return self.fileResults[path]
    end

    if ( !isstring(realm) or realm == "" ) then
        realm = self:DetectFileRealm(path)
    end

    local dispatch = REALM_DISPATCH[realm] or REALM_DISPATCH.shared

    local outerAddcsTime = lastAddcsTime
    local outerRunTime = lastRunTime
    lastAddcsTime = 0
    lastRunTime = 0

    local result = dispatch(path)

    local addcsTime = lastAddcsTime
    local runTime = lastRunTime
    lastAddcsTime = outerAddcsTime + addcsTime
    lastRunTime = outerRunTime + runTime

    PROFILE.current.included = PROFILE.current.included + 1
    self:RecordFile(path, realm, addcsTime, runTime)

    local signature = SignFile(path, result)

    if ( SERVER and realm != "server" ) then
        TrackClientFile(path, signature)
    end

    return result
end

-- Resolve the directory of whatever file called into IncludeDirectory. Used to turn "addons/foo" into an absolute LUA-relative path transparently. Callers sit at stack level 3: this helper (1), IncludeDirectory (2), caller (3).
local function ResolveCallerDirectory()
    local source = debug.getinfo(3).source
    local trimmed = string.sub(source, 2, string.find(source, "/[^/]*$"))

    return ( string.gsub(trimmed, "gamemodes/", "") )
end

local function ShouldSkip(toSkip, name)
    return toSkip != nil and toSkip[name] == true
end

-- Within a subsystem folder a `cl_*.lua` file may reference a `marauth.<x>` namespace defined in a sibling `sh_*.lua`. file.Find returns names alphabetically, so without this sort `cl_net.lua` would load before `sh_<system>.lua`. We give shared files priority, then client, then server, falling back to the engine's alphabetical order within a priority bucket.
local REALM_PRIORITY = { sh_ = 1, cl_ = 2, sv_ = 3 }

local function GetRealmPriority(name)
    return REALM_PRIORITY[string.sub(string.lower(name), 1, 3)] or 4
end

local function SortByRealmPriority(a, b)
    local pa = GetRealmPriority(a)
    local pb = GetRealmPriority(b)
    if ( pa != pb ) then return pa < pb end

    return a < b
end

--- Recursively includes all `.lua` files found under a directory. On the first call (not from recursion), the calling file's directory is detected via `debug.getinfo` and prepended to `directory` to resolve relative paths correctly. Subsequent recursive calls pass `fromLua = true` to skip that detection step. Each `.lua` file is passed to `Include`, which handles realm detection and `AddCSLuaFile`/`include` routing. Subdirectories are processed depth-first. Files and directories listed in `toSkip` (as keys, e.g. `{ ["boot.lua"] = true }`) are silently skipped, and so is any file that is not `.lua` (a README or a licence kept beside the code). During a reload pass a directory with nothing changed anywhere beneath it is dropped in one test, since every include inside it would have been skipped anyway.
---@realm shared
---@param directory string Path to the directory to scan, relative to the LUA mount or the calling file's directory.
---@param fromLua? boolean Internal recursion flag. Pass nil or false on the first call; true is set automatically during recursion.
---@param toSkip? table Table of filenames/directory names to skip, keyed by name (e.g. `{ ["ignore_me.lua"] = true }`).
---@return boolean processed True after the directory has been processed, false on invalid input.
function marauth.util:IncludeDirectory(directory, fromLua, toSkip)
    if ( !isstring(directory) or directory == "" ) then
        marauth.util:PrintError("IncludeDirectory: Invalid directory parameter provided")
        return false
    end

    directory = NormalizePath(directory)

    if ( !fromLua ) then
        directory = ResolveCallerDirectory() .. directory
    end

    if ( !string.EndsWith(directory, "/") ) then
        directory = directory .. "/"
    end

    if ( self:IsDirectoryUnchanged(directory) ) then return true end

    local files, directories = self:FindCached(directory .. "*")

    table.sort(files, SortByRealmPriority)

    for i = 1, #files do
        local fileName = files[i]
        if ( string.EndsWith(fileName, LUA_EXTENSION) and !ShouldSkip(toSkip, fileName) ) then
            self:Include(directory .. fileName)
        end
    end

    for i = 1, #directories do
        local dirName = directories[i]
        if ( !ShouldSkip(toSkip, dirName) ) then
            self:IncludeDirectory(directory .. dirName .. "/", true, toSkip)
        end
    end

    return true
end

-- The subsystem manifest file name. Each immediate subdir of a directory passed to `GroupSystemsByTier` may contain one of these; it runs once with a fresh `SYSTEM` global so it can declare metadata (currently just `tier`). Skipping this filename in the regular include sweep is the caller's job (pass `{ ["boot.lua"] = true }` to `IncludeDirectory`).
local MANIFEST_FILE = "boot.lua"

--- Walks the immediate subdirectories of `directory`, runs each one's manifest file (if present), and buckets the subdir names by the `tier` each manifest declares on the `SYSTEM` global. Subsystems without a manifest, or whose manifest leaves `tier` unchanged, fall into `defaults.tier`. The return shape is `{ [tier] = { dir1, dir2, ... }, ... }` with one entry per tier in `defaults.tiers`. Tier names are arbitrary strings: the caller picks the vocabulary and the order; this helper only enforces that whatever the manifest sets matches one of the declared tier names (an unknown tier logs a warning and is coerced to `defaults.tier`).
---@realm shared
---@param directory string Subdir to walk, relative to the calling file's directory.
---@param defaults table { tiers = {"highest","high","low","lowest"}, tier = "low" }: the ordered tier vocabulary and the fallback tier.
---@return table byTier Map of tier name to the array of subsystem dir names that landed there.
function marauth.util:GroupSystemsByTier(directory, defaults)
    if ( !isstring(directory) or directory == "" ) then
        self:PrintError("GroupSystemsByTier: Invalid directory parameter provided")
        return {}
    end

    if ( !istable(defaults) or !istable(defaults.tiers) or !isstring(defaults.tier) ) then
        self:PrintError("GroupSystemsByTier: defaults must be { tiers = {...}, tier = '...' }")
        return {}
    end

    directory = NormalizePath(directory)
    directory = ResolveCallerDirectory() .. directory

    if ( !string.EndsWith(directory, "/") ) then
        directory = directory .. "/"
    end

    local validTier = {}
    local byTier = {}
    for i = 1, #defaults.tiers do
        local t = defaults.tiers[i]
        validTier[t] = true
        byTier[t] = {}
    end

    local _, subdirs = self:FindCached(directory .. "*")

    for i = 1, #subdirs do
        local subdir = subdirs[i]
        local manifestPath = directory .. subdir .. "/" .. MANIFEST_FILE
        local tier = defaults.tier

        if ( self:FileExists(manifestPath) ) then
            local previous = _G.SYSTEM
            _G.SYSTEM = { name = subdir, tier = defaults.tier }
            self:Include(manifestPath, nil, true)
            tier = _G.SYSTEM.tier
            _G.SYSTEM = previous
        end

        if ( !validTier[tier] ) then
            self:PrintWarning("GroupSystemsByTier: system '" .. subdir .. "' declared unknown tier '" .. tostring(tier) .. "'; falling back to '" .. defaults.tier .. "'")
            tier = defaults.tier
        end

        byTier[tier][#byTier[tier] + 1] = subdir
    end

    return byTier
end

-- Standard subdirectory contract a schema's `gamemode/src/` mounts, in evaluation order. Addons do not use it: they are laid out in realm folders and loaded by `marauth.addon` (see `services/addon/sh_addon.lua`), and the engine's own folders under `gamemode/src/` follow a layout of their own.
local FRAMEWORK_SUBDIRS = {
    "libraries",
    "meta",
    "core",
    "hooks",
    "networking",
    "interface",
}

--- Recursively includes the standard framework subdirectories under `basePath`. Iterates `libraries`, `meta`, `core`, `hooks`, `networking`, `interface` in order, calling `IncludeDirectory(basePath .. "/" .. sub, true)` for each. Subdirectories that do not exist are silently skipped (the loader is tolerant). Used by `marauth.schema:Initialize` to mount the schema's source folder.
---@realm shared
---@param basePath string Absolute LUA-relative directory under which the standard subdirectories live.
---@return table subdirs The ordered list of subdirectory names that were attempted, for the caller's logging.
function marauth.util:IncludeFrameworkSubdirs(basePath)
    if ( !isstring(basePath) or basePath == "" ) then return FRAMEWORK_SUBDIRS end

    for i = 1, #FRAMEWORK_SUBDIRS do
        self:IncludeDirectory(basePath .. "/" .. FRAMEWORK_SUBDIRS[i], true, nil)
    end

    return FRAMEWORK_SUBDIRS
end

-- True when a DATA-relative path contains a `..` segment, which the JSON and text helpers refuse so a caller cannot write or read outside `data/`.
local function HasParentSegment(path)
    return string.find(path, "..", 1, true) != nil
end

--- Reads and parses a JSON file from the `DATA` directory. Reads the file with `file.Read(path, "DATA")`, then deserialises it with `util.JSONToTable` (wrapped in `pcall`). Returns nil without throwing on any failure: missing file, empty file, or malformed JSON. Safe to call speculatively: a missing config file is not an error condition.
---@realm shared
---@param path string Path relative to the `DATA` directory (e.g. `"marauth/config.json"`).
---@param bIgnoreLimits? boolean Lift `util.JSONToTable`'s 15,000-key ceiling. Pass true for files that legitimately grow past it (large generated datasets); without it such a file parses to nil and is indistinguishable from a missing one.
---@return table|nil data The parsed Lua table, or nil on any failure.
function marauth.util:ReadJSON(path, bIgnoreLimits)
    if ( !isstring(path) or HasParentSegment(path) ) then return nil end

    local content = file.Read(path, "DATA")
    if ( !content ) then return nil end

    local ok, data = pcall(util.JSONToTable, content, bIgnoreLimits == true)
    if ( ok and istable(data) ) then
        return data
    end

    return nil
end

--- Serialises a table to JSON and writes it to a file in the `DATA` directory. Creates any missing parent directories automatically before writing. All failure cases (serialisation error, directory creation error, write error) print a warning and return false without throwing. Serialisation uses `util.TableToJSON` wrapped in `pcall`.
---@realm shared
---@param path string Path relative to the `DATA` directory where the file will be written (e.g. `"marauth/config.json"`).
---@param tbl table The table to serialise and write.
---@return boolean success True on success, false on any failure.
function marauth.util:WriteJSON(path, tbl)
    if ( !isstring(path) or !istable(tbl) or HasParentSegment(path) ) then return false end

    local okEncode, json = pcall(util.TableToJSON, tbl)
    if ( !okEncode or !isstring(json) or json == "" ) then
        marauth.util:PrintWarning("WriteJSON: failed to encode table for path '" .. tostring(path) .. "'")
        return false
    end

    local dir = string.GetPathFromFilename(path)
    if ( dir and dir != "" ) then
        local okDir, errDir = pcall(file.CreateDir, dir)
        if ( !okDir ) then
            marauth.util:PrintWarning("WriteJSON: failed to create directory '" .. tostring(dir) .. "' for path '" .. tostring(path) .. "': " .. tostring(errDir))
            return false
        end
    end

    local okWrite, errWrite = pcall(file.Write, path, json)
    if ( !okWrite ) then
        marauth.util:PrintWarning("WriteJSON: failed to write path '" .. tostring(path) .. "': " .. tostring(errWrite))
        return false
    end

    return true
end

--- Writes a plain-text file to the `DATA` directory, creating any missing parent directories first. The text counterpart of `WriteJSON` for generated source or human-readable output (e.g. the world builder's exported map configs); all failure cases print a warning and return false without throwing.
---@realm shared
---@param path string Path relative to the `DATA` directory where the file will be written (e.g. `"marauth/marauth-hl2rp/maps/rp_c24/export/loot.lua"`).
---@param text string The contents to write.
---@return boolean success True on success, false on any failure.
function marauth.util:WriteText(path, text)
    if ( !isstring(path) or !isstring(text) or HasParentSegment(path) ) then return false end

    local dir = string.GetPathFromFilename(path)
    if ( dir and dir != "" ) then
        local okDir, errDir = pcall(file.CreateDir, dir)
        if ( !okDir ) then
            marauth.util:PrintWarning("WriteText: failed to create directory '" .. tostring(dir) .. "' for path '" .. tostring(path) .. "': " .. tostring(errDir))
            return false
        end
    end

    local okWrite, errWrite = pcall(file.Write, path, text)
    if ( !okWrite ) then
        marauth.util:PrintWarning("WriteText: failed to write path '" .. tostring(path) .. "': " .. tostring(errWrite))
        return false
    end

    return true
end

-- Per-scope DATA-path builders. Each entry receives the owning util table, the sanitised key, and the extension, and returns the final path.
local DATA_PATH_BUILDERS = {
    global = function(self, name, ext)
        return "marauth/global/" .. name .. ext
    end,

    map = function(self, name, ext)
        local mapname = ( game and game.GetMap and game.GetMap() ) or "nomap"
        return "marauth/" .. self:GetProjectName() .. "/maps/" .. mapname .. "/" .. name .. ext
    end,

    project = function(self, name, ext)
        return "marauth/" .. self:GetProjectName() .. "/" .. name .. ext
    end,
}

--- Sanitises a key for use as a filename segment. Replaces any character outside the safe set (`[A-Za-z0-9_-]`) with an underscore, collapses runs of underscores, and trims leading/trailing underscores. Returns `"unknown"` for non-string or empty input, so callers can assume a non-empty result. Used by `BuildDataPath` to guarantee paths cannot escape the intended scope (e.g. via `../`).
---@realm shared
---@param key string The raw key to sanitise.
---@return string slug A filesystem-safe slug.
function marauth.util:SanitizeKey(key)
    if ( !isstring(key) or key == "" ) then
        return "unknown"
    end

    key = string.gsub(key, "[^%w_%-]", "_")
    key = string.gsub(key, "_+", "_")
    key = string.gsub(key, "^_+", "")
    key = string.gsub(key, "_+$", "")

    if ( key == "" ) then
        return "unknown"
    end

    return key
end

--- Returns the active gamemode folder, sanitised for use as a `DATA` path segment. Resolves to `engine.ActiveGamemode()` so downstream schemas (e.g. `marauth-hl2rp`) partition their data separately from the base framework. The result is passed through `SanitizeKey`, and falls back to `"marauth"` if the engine call returns something unusable.
---@realm shared
---@return string project The sanitised project name used as the top-level folder for project-scoped data.
function marauth.util:GetProjectName()
    local active = engine and engine.ActiveGamemode and engine.ActiveGamemode()
    if ( !isstring(active) or active == "" ) then
        return "marauth"
    end

    return self:SanitizeKey(active)
end

--- Builds a `DATA`-relative JSON file path for a given key and scope. `key` is sanitised via `SanitizeKey` to remove filesystem-unsafe characters. Three scope modes are supported via `options.scope`: "global" -> `global/<key>.json` shared across all gamemodes on the server; "map" -> `<project>/maps/<mapname>/<key>.json` per-map within the active gamemode (uses `game.GetMap()` for the map name); "project" (default) -> `<project>/<key>.json` per-gamemode storage.
---@realm shared
---@param key string The data identifier. Will be sanitised.
---@param options? table Optional settings. `scope` (string): `"global"`, `"project"`, or `"map"` (default `"project"`).
---@return string path The constructed path relative to the `DATA` directory.
function marauth.util:BuildDataPath(key, options)
    options = options or {}

    local scope = options.scope or "project"
    local builder = DATA_PATH_BUILDERS[scope] or DATA_PATH_BUILDERS.project

    return builder(self, self:SanitizeKey(key), ".json")
end

--- Creates all directories in a `DATA`-relative path that do not yet exist. Splits `path` into segments by `/` and walks them cumulatively, calling `file.CreateDir` for each segment that is not already a directory. Idempotent: safe to call repeatedly even if the directories already exist. Typically called before writing a file to guarantee its parent directories are present.
---@realm shared
---@param path string A `DATA`-relative path containing the directories to create (e.g. `"marauth/maps/gm_construct/"`). The trailing slash is important: any final segment without a slash is treated as a filename and will not be created as a directory.
function marauth.util:EnsureDataDir(path)
    local cur = ""
    for segment in string.gmatch(path, "([^/]+/)") do
        cur = cur .. segment
        if ( !file.IsDir(cur, "DATA") ) then
            file.CreateDir(cur)
        end
    end
end

-- Adapted from NutScript, with the tool inclusion from Helix (both MIT, see THIRD_PARTY_NOTICES.md). https://github.com/NutScript/NutScript/blob/1.2-stable/gamemode/core/libs/sh_plugin.lua#L112 https://github.com/NebulousCloud/helix/blob/master/gamemode/core/libs/sh_plugin.lua#L192

-- Entity realm prefixes (sh_/cl_/sv_) stripped from folder or file names before they become the registered class name.
local ENTITY_REALM_PREFIXES = { "sh_", "cl_", "sv_" }

local function StripEntityPrefix(name)
    for i = 1, #ENTITY_REALM_PREFIXES do
        if ( string.StartsWith(name, ENTITY_REALM_PREFIXES[i]) ) then
            return string.sub(name, 4)
        end
    end

    return name
end

-- Include the per-realm Lua files inside a single entity folder. Mirrors the classic init.lua / cl_init.lua / shared.lua convention. Runs inside the caller's forced-include scope, so these and anything they pull in are executed even during an incremental reload.
local function IncludeEntityScripts(folderPath, bClientOnly)
    if ( SERVER and !bClientOnly ) then
        if ( marauth.util:FileExists(folderPath .. "init.lua") ) then
            marauth.util:Include(folderPath .. "init.lua", "server")
        elseif ( marauth.util:FileExists(folderPath .. "shared.lua") ) then
            marauth.util:Include(folderPath .. "shared.lua")
        end

        if ( marauth.util:FileExists(folderPath .. "cl_init.lua") ) then
            marauth.util:Include(folderPath .. "cl_init.lua", "client")
        end

        return
    end

    if ( marauth.util:FileExists(folderPath .. "cl_init.lua") ) then
        marauth.util:Include(folderPath .. "cl_init.lua", "client")
    elseif ( marauth.util:FileExists(folderPath .. "shared.lua") ) then
        marauth.util:Include(folderPath .. "shared.lua")
    end
end

-- Assigns the default table into _G[variable] and either delegates naming to `create` or sets ClassName directly. The _G side-effect matches the classic SENT/SWEP/TOOL/EFFECT registration pattern.
local function PrimeEntityGlobal(variable, default, className, create)
    _G[variable] = table.Copy(default)

    if ( isfunction(create) ) then
        create(className)
    else
        _G[variable].ClassName = className
    end
end

local function RegisterEntity(register, variable, className, bClientOnly)
    if ( bClientOnly and !CLIENT ) then return end

    register(_G[variable], className)
end

--- Loads scripted entities, weapons, tools, and effects from a directory. Scans four subdirectories under `basePath`: `entities/`, `weapons/`, `tools/`, and `effects/`. Both folder-based (a subdirectory per entity containing `init.lua` server, `cl_init.lua` client, and/or `shared.lua` both) and single-file (one `.lua` file per entity, included as shared) layouts are supported. Entities and weapons are registered with `scripted_ents.Register` and `weapons.Register` respectively, tools are injected into `gmod_tool`'s Tool table, and effects are registered client-side only via `effects.Register`.
---@realm shared
---@param basePath string The base directory path (LUA-relative) to scan.
function marauth.util:LoadEntities(basePath)
    if ( self:IsDirectoryUnchanged(basePath) ) then return end
    if ( !self:IsDirectory(basePath) ) then return end

    self:BeginListingCache()
    self:PushForcedIncludes()

    local bLoadedTools = false

    local function ProcessGroup(folder, variable, register, default, bClientOnly, create, complete)
        default = default or {}
        local groupRoot = basePath .. "/" .. folder .. "/"
        local files, folders = self:FindCached(groupRoot .. "*")

        for i = 1, #folders do
            local folderName = folders[i]
            local className = StripEntityPrefix(string.lower(folderName))

            PrimeEntityGlobal(variable, default, className, create)
            IncludeEntityScripts(groupRoot .. folderName .. "/", bClientOnly)
            RegisterEntity(register, variable, className, bClientOnly)

            if ( isfunction(complete) ) then
                complete(_G[variable])
            end

            _G[variable] = nil
        end

        for i = 1, #files do
            local fileName = files[i]
            local niceName = StripEntityPrefix(string.StripExtension(fileName))

            PrimeEntityGlobal(variable, default, niceName, create)
            self:Include(groupRoot .. fileName, bClientOnly and "client" or "shared")
            RegisterEntity(register, variable, niceName, bClientOnly)

            if ( isfunction(complete) ) then
                complete(_G[variable])
            end

            _G[variable] = nil
        end
    end

    local function RegisterTool(tool, className)
        if ( string.StartsWith(className, "sh_") ) then
            className = string.sub(className, 4)
        end

        marauth.tool.stored = marauth.tool.stored or {}
        marauth.tool.stored[className] = tool

        local gmodTool = weapons.GetStored("gmod_tool")
        if ( gmodTool ) then
            gmodTool.Tool = gmodTool.Tool or {}
            gmodTool.Tool[className] = tool
        end

        bLoadedTools = true
    end

    ProcessGroup("entities", "ENT", scripted_ents.Register, {
        Type = "anim",
        Base = "base_gmodentity",
        Spawnable = true,
    })

    ProcessGroup("weapons", "SWEP", weapons.Register, {
        Primary = {},
        Secondary = {},
        Base = "weapon_base",
    })

    ProcessGroup("tools", "TOOL", RegisterTool, {}, false, function(className)
        if ( string.StartsWith(className, "sh_") ) then
            className = string.sub(className, 4)
        end

        TOOL = marauth.tool.meta:Create()
        TOOL.Mode = className
    end, function(tool)
        if ( istable(tool) and isfunction(tool.CreateConVars) ) then
            tool:CreateConVars()
        end
    end)

    ProcessGroup("effects", "EFFECT", effects and effects.Register, nil, true)

    self:PopForcedIncludes()
    self:EndListingCache()
end
