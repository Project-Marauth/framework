---@class marauth.util
--- Load profiler. Records where framework boot and each incremental reload pass spend their time, attributed per file and per subsystem, and emits it on demand.
--
-- Two hard constraints on everything in this file. First, no entry point may take a concatenated string: `RecordFile` and `MarkPhase` take already-materialized values or string literals only, because an argument list is built at the call site whether or not the callee decides to discard it. Second, the profiler must never call `marauth.util:PrintDebug`: that helper gates internally but its arguments are built regardless, which is the exact cost this file exists to measure.

marauth.util = marauth.util or {}

---@class marauth.util.profile
--- Persistent profiler state. Hangs off `marauth.util` so an autorefresh of this file cannot wipe the baseline or reset the boot clock.
---@field startTime number `SysTime()` at first load, the origin for every timeline mark.
---@field current table The stats table receiving records right now.
---@field passes table<string, table> Sealed pass stats keyed by pass name.
---@field passOrder table Pass names in seal order, used to evict all but the most recent.
---@field buckets table<string, string> Memo of LUA-relative path to resolved bucket name.
---@field tiers table<string, string> Memo of service name to the tier it loaded in.
marauth.util.profile = marauth.util.profile or {}

local PROFILE = marauth.util.profile

PROFILE.startTime = PROFILE.startTime or SysTime()
PROFILE.passes    = PROFILE.passes or {}
PROFILE.passOrder = PROFILE.passOrder or {}
PROFILE.buckets   = PROFILE.buckets or {}
PROFILE.tiers     = PROFILE.tiers or {}

-- Pass names kept in `passes` before the oldest is evicted. The boot pass is pinned and never counts against this.
local PASS_HISTORY = 8

-- Per-file records kept per pass. A cold boot produces around 1,400, so this leaves headroom for a larger schema while still bounding the pass that stays open during normal play, where an occasional include would otherwise accumulate forever.
local FILE_RECORD_LIMIT = 4096

-- Name of the pinned pass covering framework boot.
local BOOT_PASS = "boot"

-- Profiler verbosity, read once per pass rather than per include. 0 records the timeline and per-bucket rollups only; 1 adds a per-file record; 2 also auto-prints the full report once the schema finishes loading.
local profileLevel = CreateConVar("marauth_profile", "0", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Load profiler: 0 = timeline and bucket rollups, 1 = also record every file, 2 = also print the full report on OnSchemaLoaded.")

local recordLevel = profileLevel:GetInt()

-- Collector pause the client runs with while it boots, in percent of the live heap after the last cycle. LuaJIT's default of 200 lets garbage grow to the size of the live heap before a cycle starts, which doubles the heap's peak exactly while a join is loading the most.
local BOOT_GC_PAUSE = 120

-- Seconds after the client's first frame that the heap is still sampled for its peak, covering the one-off work addons do just after spawn, before the boot memory report is sent.
local POST_LOAD_WATCH = 60

-- Seconds between two heap samples while watching that minute.
local POST_LOAD_INTERVAL = 0.5

-- Most timeline marks a client may send in its memory report; a boot records about twenty.
local MEMORY_REPORT_MARKS = 64

-- Ordered bucket patterns, each `{ pattern, label, bCapture }`. The framework's own `marauth/` paths must be tested before the generic `<gamemode>/` ones, or a schema pattern would claim them. `bCapture` marks the patterns whose capture group is appended to the label, which is how per-service and per-addon attribution falls out without any call site knowing about it; it has to be declared rather than inferred, because `string.match` on a pattern with no capture returns the matched text rather than nil.
local BUCKET_PATTERNS = {
    { "^marauth/gamemode/src/external/",         "framework:external" },
    { "^marauth/gamemode/src/ui/",               "framework:ui" },
    { "^marauth/gamemode/src/boot/",             "framework:boot" },
    { "^marauth/gamemode/src/hooks/",            "framework:hooks" },
    { "^marauth/gamemode/src/items/",            "framework:items" },
    { "^marauth/gamemode/src/services/([^/]+)",  "service:",         true },
    { "^marauth/gamemode/addons/([^/]+)",        "addon:",          true },
    { "^marauth/entities/",                      "framework:entities" },
    { "^[^/]+/gamemode/src/items/",              "schema:items" },
    { "^[^/]+/gamemode/src/factions/",           "schema:factions" },
    { "^[^/]+/gamemode/src/classes/",            "schema:classes" },
    { "^[^/]+/gamemode/src/config/",             "schema:config" },
    { "^[^/]+/gamemode/addons/([^/]+)",          "schemaAddon:",    true },
    { "^[^/]+/gamemode/src/",                    "schema:core" },
    { "^[^/]+/entities/",                        "schema:entities" },
}

--- Resolves a LUA-relative path to the subsystem bucket it belongs to, memoized so the pattern walk runs once per unique path per session. Returns `"other"` for anything outside the known trees.
---@realm shared
---@param path string LUA-relative path, as handed to `marauth.util:Include`.
---@return string bucket Bucket label, e.g. `"service:inventory"` or `"schema:items"`.
function marauth.util:ResolveBucket(path)
    local cached = PROFILE.buckets[path]
    if ( cached ) then return cached end

    local bucket = "other"

    for i = 1, #BUCKET_PATTERNS do
        local entry = BUCKET_PATTERNS[i]
        local matched = string.match(path, entry[1])

        if ( matched ) then
            bucket = entry[3] and ( entry[2] .. matched ) or entry[2]
            break
        end
    end

    PROFILE.buckets[path] = bucket

    return bucket
end

-- Builds an empty stats table. The five counters `EndReloadPass` has always returned keep their names and meaning so existing callers need no change.
local function NewStats(name)
    return {
        name           = name,
        included       = 0,
        skipped        = 0,
        includeTime    = 0,
        addcsTime      = 0,
        signatureTime  = 0,
        signatureCount = 0,
        startTime      = SysTime(),
        buckets        = {},
        files          = {},
        marks          = {},
    }
end

PROFILE.current = PROFILE.current or NewStats(BOOT_PASS)

if ( CLIENT and PROFILE.current.name == BOOT_PASS and !PROFILE.bootGCPause ) then
    PROFILE.bootGCPause = collectgarbage("setpause", BOOT_GC_PAUSE)
end

--- Returns the stats table currently receiving records. Never nil, so callers can accumulate without a guard.
---@realm shared
---@return table stats The live stats table.
function marauth.util:GetPassStats()
    return PROFILE.current
end

--- True when the profiler is recording a per-file entry for every include. Read this rather than the convar; the convar is sampled once per pass.
---@realm shared
---@return boolean bRecording
function marauth.util:IsRecordingFiles()
    return recordLevel >= 1
end

-- Fetches (creating if absent) the per-bucket rollup entry on a stats table.
local function GetBucketEntry(stats, bucket)
    local entry = stats.buckets[bucket]
    if ( entry ) then return entry end

    entry = {
        bucket      = bucket,
        files       = 0,
        skipped     = 0,
        includeTime = 0,
        addcsTime   = 0,
    }

    stats.buckets[bucket] = entry

    return entry
end

--- Records one executed include against the live pass. Every argument is already materialized at the call site: this function must never be handed a concatenation.
---@realm shared
---@param path string LUA-relative path that was included.
---@param realm string Realm the file was routed to.
---@param addcsTime number Seconds spent in `AddCSLuaFile`, zero when it did not run.
---@param runTime number Seconds spent in `include`, zero when it did not run.
function marauth.util:RecordFile(path, realm, addcsTime, runTime)
    local stats = PROFILE.current
    local bucket = self:ResolveBucket(path)
    local entry = GetBucketEntry(stats, bucket)

    entry.files = entry.files + 1
    entry.includeTime = entry.includeTime + runTime
    entry.addcsTime = entry.addcsTime + addcsTime

    if ( recordLevel < 1 ) then return end

    local files = stats.files
    if ( #files >= FILE_RECORD_LIMIT ) then
        stats.bTruncated = true
        return
    end

    files[#files + 1] = {
        path      = path,
        realm     = realm,
        bucket    = bucket,
        addcsTime = addcsTime,
        runTime   = runTime,
    }
end

--- Records one include that was skipped as unchanged, so a reload report can show which subsystems were quiet.
---@realm shared
---@param path string LUA-relative path that was skipped.
function marauth.util:RecordSkip(path)
    local entry = GetBucketEntry(PROFILE.current, self:ResolveBucket(path))
    entry.skipped = entry.skipped + 1
end

--- Records a named point on the load timeline with the Lua heap size at that point. Always recorded regardless of profiler level, because the timeline is the answer most of the time and it costs one table insert. On the client's boot pass each mark also runs a full collection, so one stage's garbage is freed before the next stage adds its own, and records the heap left after it.
---@realm shared
---@param label string A string literal naming the point reached, e.g. `"schema.items"`.
function marauth.util:MarkPhase(label)
    local stats = PROFILE.current
    local marks = stats.marks

    local mark = {
        label    = label,
        time     = SysTime(),
        included = stats.included,
        memory   = collectgarbage("count"),
    }

    marks[#marks + 1] = mark

    if ( CLIENT and stats.name == BOOT_PASS ) then
        collectgarbage("collect")

        mark.gcTime = SysTime() - mark.time
        mark.memoryAfter = collectgarbage("count")
    end
end

--- Hands the profiler the tier grouping `GroupSystemsByTier` already computed, so the report can roll `service:*` buckets up by tier without paying anything per include.
---@realm shared
---@param grouped table Map of tier name to the array of service directory names in that tier.
function marauth.util:SetServiceTiers(grouped)
    if ( !istable(grouped) ) then return end

    for tier, systems in pairs(grouped) do
        if ( istable(systems) ) then
            for i = 1, #systems do
                PROFILE.tiers[systems[i]] = tier
            end
        end
    end
end

-- Seals a stats table into the pass history, evicting the oldest non-pinned pass once the history is full.
local function SealPass(stats)
    if ( !istable(stats) or !isstring(stats.name) ) then return end

    stats.endTime = SysTime()
    stats.totalTime = stats.endTime - stats.startTime

    if ( !PROFILE.passes[stats.name] ) then
        PROFILE.passOrder[#PROFILE.passOrder + 1] = stats.name
    end

    PROFILE.passes[stats.name] = stats

    while ( #PROFILE.passOrder > PASS_HISTORY ) do
        local oldest = table.remove(PROFILE.passOrder, 1)
        if ( oldest != BOOT_PASS ) then
            PROFILE.passes[oldest] = nil
        end
    end
end

--- Opens a named profiling pass and makes it the live stats table. Pair with `EndPass`.
---@realm shared
---@param name string Pass name, used as the key in the pass history.
---@return table stats The freshly opened stats table.
function marauth.util:BeginPass(name)
    recordLevel = profileLevel:GetInt()

    PROFILE.current = NewStats(name)

    return PROFILE.current
end

--- Closes the live pass, seals it into the history and returns it. The returned table still carries `included`, `skipped`, `includeTime`, `signatureTime` and `signatureCount`, so existing callers keep working unchanged.
---@realm shared
---@return table stats The sealed stats table.
function marauth.util:EndPass()
    local stats = PROFILE.current

    SealPass(stats)

    PROFILE.current = NewStats("idle")

    return stats
end

--- Seals the implicitly-open boot pass. Called once, when the schema finishes loading; further includes land in a discard pass.
---@realm shared
---@return table stats The sealed boot stats.
function marauth.util:SealBootPass()
    local stats = PROFILE.current
    if ( stats.name != BOOT_PASS ) then return stats end

    return self:EndPass()
end

--- Returns a sealed pass by name, defaulting to the boot pass.
---@realm shared
---@param name? string Pass name. Defaults to `"boot"`.
---@return table|nil stats The sealed stats table, or nil when that pass is not in the history.
function marauth.util:GetProfilePass(name)
    return PROFILE.passes[name or BOOT_PASS]
end

-- Sorts bucket entries by total time descending.
local function SortBuckets(a, b)
    return ( a.includeTime + a.addcsTime ) > ( b.includeTime + b.addcsTime )
end

-- Sorts file records by total time descending.
local function SortFiles(a, b)
    return ( a.runTime + a.addcsTime ) > ( b.runTime + b.addcsTime )
end

-- Flattens the bucket map into a time-sorted array.
local function CollectBuckets(stats)
    local list = {}

    for _, entry in pairs(stats.buckets) do
        list[#list + 1] = entry
    end

    table.sort(list, SortBuckets)

    return list
end

-- Appends the tier a service bucket loaded in, so the report reads `service:inventory (low)`.
local function DescribeBucket(bucket)
    local service = string.match(bucket, "^service:(.+)$")
    if ( !service ) then return bucket end

    local tier = PROFILE.tiers[service]
    if ( !tier ) then return bucket end

    return bucket .. " (" .. tier .. ")"
end

--- Prints the one-line summary for a pass: wall time, file counts, and the split between running files and registering them for client download.
---@realm shared
---@param stats table A sealed stats table.
function marauth.util:PrintProfileSummary(stats)
    if ( !istable(stats) ) then return end

    self:Print(string.format(
        "Profile [%s]: %.0fms | %d file(s) run in %.0fms | %.0fms AddCSLuaFile | %d skipped | %d signature check(s) in %.0fms",
        stats.name, ( stats.totalTime or 0 ) * 1000,
        stats.included, stats.includeTime * 1000,
        stats.addcsTime * 1000, stats.skipped,
        stats.signatureCount, stats.signatureTime * 1000
    ))
end

--- Prints the full report for a pass: the timeline, the per-bucket rollup sorted by time, and the slowest individual files.
---@realm shared
---@param stats table A sealed stats table.
---@param topCount? number How many individual files to list. Defaults to 20.
function marauth.util:PrintProfileReport(stats, topCount)
    if ( !istable(stats) ) then
        self:PrintWarning("Profile: no such pass recorded.")
        return
    end

    topCount = math.max(1, tonumber(topCount) or 20)

    self:Print(string.format("===== marauth framework profile [%s] (%s) =====", stats.name, SERVER and "server" or "client"))
    self:PrintProfileSummary(stats)

    local marks = stats.marks
    if ( marks[1] ) then
        self:Print("--- timeline (segment / cumulative / files run / Lua heap, after collection on the client boot) ---")

        local previous = stats.startTime
        for i = 1, #marks do
            local mark = marks[i]
            self:Print(string.format(
                "  %-28s %7.1fms  %8.1fms  %5d  %7.1fMB%s",
                mark.label, ( mark.time - previous ) * 1000, ( mark.time - stats.startTime ) * 1000, mark.included,
                ( mark.memory or 0 ) / 1024,
                mark.memoryAfter and string.format("  %7.1fMB  %5.0fms gc", mark.memoryAfter / 1024, ( mark.gcTime or 0 ) * 1000) or ""
            ))
            previous = mark.time
        end
    end

    local buckets = CollectBuckets(stats)
    if ( buckets[1] ) then
        self:Print("--- subsystems (run / AddCSLuaFile / files / skipped) ---")

        for i = 1, #buckets do
            local entry = buckets[i]
            self:Print(string.format(
                "  %-34s %7.1fms  %7.1fms  %5d  %5d",
                DescribeBucket(entry.bucket), entry.includeTime * 1000, entry.addcsTime * 1000, entry.files, entry.skipped
            ))
        end
    end

    local files = stats.files
    if ( !files[1] ) then
        self:Print("--- per-file records disabled (set marauth_profile 1 and reboot) ---")
        return
    end

    local sorted = {}
    for i = 1, #files do
        sorted[i] = files[i]
    end

    table.sort(sorted, SortFiles)

    if ( stats.bTruncated ) then
        self:PrintWarning(string.format("Profile: per-file records hit the %d entry cap; the rollup above is complete, the list below is not.", FILE_RECORD_LIMIT))
    end

    self:Print(string.format("--- slowest %d file(s) of %d ---", math.min(topCount, #sorted), #sorted))

    for i = 1, math.min(topCount, #sorted) do
        local record = sorted[i]
        self:Print(string.format(
            "  %7.1fms  %7.1fms  %-8s %s",
            record.runTime * 1000, record.addcsTime * 1000, record.realm, record.path
        ))
    end
end

--- Builds the serializable form of a pass, for writing to `DATA` so two runs can be diffed offline.
---@realm shared
---@param stats table A sealed stats table.
---@return table payload Plain tables and numbers only, safe for `marauth.util:WriteJSON`.
function marauth.util:BuildProfilePayload(stats)
    local payload = {
        name      = stats.name,
        realm     = SERVER and "server" or "client",
        gamemode  = engine.ActiveGamemode(),
        map       = game.GetMap(),
        totalTime = stats.totalTime or 0,
        included  = stats.included,
        skipped   = stats.skipped,
        runTime   = stats.includeTime,
        addcsTime = stats.addcsTime,
        marks     = {},
        buckets   = {},
        files     = {},
    }

    for i = 1, #stats.marks do
        local mark = stats.marks[i]
        payload.marks[i] = {
            label       = mark.label,
            offset      = mark.time - stats.startTime,
            included    = mark.included,
            memory      = mark.memory,
            memoryAfter = mark.memoryAfter,
            gcTime      = mark.gcTime,
        }
    end

    local buckets = CollectBuckets(stats)
    for i = 1, #buckets do
        payload.buckets[i] = buckets[i]
    end

    for i = 1, #stats.files do
        payload.files[i] = stats.files[i]
    end

    return payload
end

-- Resolves a pass name to its stats, preferring a sealed pass but falling back to the live one so a report can be pulled before the pass closes: on the client the boot pass stays open until the first frame after the curtain lifts.
local function ResolvePass(name)
    name = name or BOOT_PASS

    local sealed = PROFILE.passes[name]
    if ( sealed ) then return sealed end

    if ( PROFILE.current.name == name ) then
        PROFILE.current.totalTime = SysTime() - PROFILE.current.startTime
        return PROFILE.current
    end

    return nil
end

-- True when the caller may run a profiler command. Mirrors the gate on `marauth_lua_refresh_full`: the server console and admins pass, everyone else is refused.
local function CanReport(client)
    if ( !SERVER ) then return true end
    if ( !marauth.util:IsValidPlayer(client) ) then return true end

    return client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA)
end

-- Most timed entries a client sends in its boot report, slowest first.
local JOIN_COST_REPORT = 24

-- Bytecode instructions between two samples of where Lua is running while the client joins. At about a million, a sample lands every few milliseconds of busy Lua, which is cheap enough to leave on for the whole join.
local JOIN_SAMPLE_INTERVAL = 1000000

-- Seconds a frame must already have run before a sample inside it is recorded, so only the frames that stall the join are sampled.
local JOIN_SAMPLE_FRAME = 1

-- Most sampled source lines a client sends in its boot report.
local JOIN_SAMPLE_REPORT = 10

-- Adds one call's time to a cost entry and hands back whatever the timed function returned.
local function FinishTimedCall(entry, startTime, ...)
    entry.time = entry.time + ( SysTime() - startTime )
    entry.calls = entry.calls + 1

    return ...
end

-- Builds a stand-in for `fn` that adds the time of every call to `entry`, passing every argument and return value through unchanged. The time is inclusive: a listener that runs another hook counts that hook's time as well.
local function WrapTimed(entry, fn)
    return function(...)
        return FinishTimedCall(entry, SysTime(), fn(...))
    end
end

-- Creates a cost entry for the join timing in progress.
local function NewCostEntry(timing, label)
    local entry = { label = string.sub(label, 1, 96), time = 0, calls = 0 }
    timing.entries[#timing.entries + 1] = entry

    return entry
end

-- Swaps a function on a table for its timed stand-in and remembers how to put it back.
local function WrapField(timing, target, key, label)
    local original = target[key]
    if ( !isfunction(original) ) then return end

    local wrapper = WrapTimed(NewCostEntry(timing, label), original)
    target[key] = wrapper
    timing.fields[#timing.fields + 1] = { target, key, original, wrapper }
end

-- Names a hook listener for the report. Listeners are usually keyed by a string; panels and entities keyed as objects are named by their type.
local function DescribeHookID(id)
    if ( isstring(id) ) then return id end

    return type(id)
end

-- Names a timer callback for the report by the file and line it was defined on, so every timer one function starts adds to a single entry.
local function DescribeTimerCallback(fn)
    local info = debug.getinfo(fn, "S")
    if ( !info ) then return "timer ?" end

    return "timer " .. info.short_src .. ":" .. tostring(info.linedefined)
end

-- Builds a stand-in for a timer callback that adds its time to the join timing while the timing runs, and calls the callback straight through once it has stopped.
local function WrapTimerCallback(timing, fn)
    local label = DescribeTimerCallback(fn)
    local entry = timing.timers[label]

    if ( !entry ) then
        entry = NewCostEntry(timing, label)
        timing.timers[label] = entry
    end

    return function(...)
        if ( timing.endTime ) then return fn(...) end

        return FinishTimedCall(entry, SysTime(), fn(...))
    end
end

-- Swaps `timer.Simple` and `timer.Create` for versions that time every callback started during the join, since addons defer their heaviest work into timers that no hook timing sees.
local function WrapTimerCreators(timing)
    timing.timers = {}

    local simple, create = timer.Simple, timer.Create

    local timedSimple = function(delay, fn, ...)
        if ( isfunction(fn) ) then fn = WrapTimerCallback(timing, fn) end

        return simple(delay, fn, ...)
    end

    local timedCreate = function(name, delay, repetitions, fn, ...)
        if ( isfunction(fn) ) then fn = WrapTimerCallback(timing, fn) end

        return create(name, delay, repetitions, fn, ...)
    end

    timer.Simple = timedSimple
    timer.Create = timedCreate
    timing.fields[#timing.fields + 1] = { timer, "Simple", simple, timedSimple }
    timing.fields[#timing.fields + 1] = { timer, "Create", create, timedCreate }
end

--- Starts timing what the client runs while it finishes joining: every hook listener and every gamemode function as they stand once `GM:Initialize` is done, the `Initialize` of every scripted entity and weapon, every raw `net.Receive` handler, every NikNaks BSP method and every timer callback started in that window, plus how many frames are drawn, the longest one and how much it grew the Lua heap. A count hook also samples which source line Lua is running, once per million bytecode instructions, inside any frame that has already run for a second; a long frame with no samples was spent in the engine, not in Lua. Runs once per session on the client, while the boot pass is live; the timing stops at the first frame and the slowest entries go out with the boot report. This is how the stretch between the client's Lua loading and its first frame, which can run for minutes, is attributed to the code that runs in it.
---@realm client
function marauth.util:BeginJoinTiming()
    if ( !CLIENT or PROFILE.joinTiming or PROFILE.current.name != BOOT_PASS ) then return end

    local timing = {
        startTime = SysTime(),
        entries = {},
        fields = {},
        hooks = {},
        frames = 0,
        longestFrame = 0,
    }

    PROFILE.joinTiming = timing

    for event, listeners in pairs(hook.GetTable()) do
        for id, fn in pairs(listeners) do
            if ( isfunction(fn) and ( isstring(id) or IsValid(id) ) ) then
                local wrapper = WrapTimed(NewCostEntry(timing, event .. " " .. DescribeHookID(id)), fn)
                hook.Add(event, id, wrapper)
                timing.hooks[#timing.hooks + 1] = { event, id, fn, wrapper }
            end
        end
    end

    for key, value in pairs(GAMEMODE or {}) do
        if ( isstring(key) and isfunction(value) ) then
            WrapField(timing, GAMEMODE, key, "GM:" .. key)
        end
    end

    for class in pairs(scripted_ents.GetList()) do
        local stored = scripted_ents.GetStored(class)
        if ( stored and istable(stored.t) ) then
            WrapField(timing, stored.t, "Initialize", class .. ":Initialize")
        end
    end

    for _, weapon in ipairs(weapons.GetList()) do
        local stored = isstring(weapon.ClassName) and weapons.GetStored(weapon.ClassName)
        if ( stored ) then
            WrapField(timing, stored, "Initialize", weapon.ClassName .. ":Initialize")
        end
    end

    for name, fn in pairs(net.Receivers) do
        if ( isfunction(fn) ) then
            WrapField(timing, net.Receivers, name, "net.Receive " .. name)
        end
    end

    local bspMeta = istable(NikNaks) and istable(NikNaks.__metatables) and NikNaks.__metatables["BSP"]
    if ( istable(bspMeta) ) then
        for key, value in pairs(bspMeta) do
            if ( isstring(key) and isfunction(value) and !string.StartWith(key, "__") ) then
                WrapField(timing, bspMeta, key, "NikNaks BSP:" .. key)
            end
        end
    end

    WrapTimerCreators(timing)

    local lastFrame = SysTime()
    local frameHeap = collectgarbage("count")
    hook.Add("Think", "marauth.profile.joinFrames", function()
        local now = SysTime()
        local heap = collectgarbage("count")
        timing.frames = timing.frames + 1

        if ( now - lastFrame > timing.longestFrame ) then
            timing.longestFrame = now - lastFrame
            timing.longestFrameHeap = heap - frameHeap
        end

        lastFrame = now
        frameHeap = heap
    end)

    timing.samples = {}
    timing.sampleTotal = 0
    timing.previousHook = { debug.gethook() }

    debug.sethook(function()
        if ( SysTime() - lastFrame < JOIN_SAMPLE_FRAME ) then return end

        local info = debug.getinfo(2, "Sl")
        if ( !info ) then return end

        local where = info.short_src .. ":" .. tostring(info.currentline)
        timing.samples[where] = ( timing.samples[where] or 0 ) + 1
        timing.sampleTotal = timing.sampleTotal + 1
    end, "", JOIN_SAMPLE_INTERVAL)
end

-- Stops the join timing and puts every wrapped function back, unless something replaced it in the meantime.
local function EndJoinTiming()
    local timing = PROFILE.joinTiming
    if ( !timing or timing.endTime ) then return end

    timing.endTime = SysTime()
    hook.Remove("Think", "marauth.profile.joinFrames")

    local previous = timing.previousHook
    if ( previous and previous[1] ) then
        debug.sethook(previous[1], previous[2], previous[3])
    else
        debug.sethook()
    end

    local current = hook.GetTable()
    for i = 1, #timing.hooks do
        local event, id, original, wrapper = unpack(timing.hooks[i])
        local listeners = current[event]

        if ( listeners and listeners[id] == wrapper and ( isstring(id) or IsValid(id) ) ) then
            hook.Add(event, id, original)
        end
    end

    for i = 1, #timing.fields do
        local target, key, original, wrapper = unpack(timing.fields[i])
        if ( target[key] == wrapper ) then
            target[key] = original
        end
    end

    timing.hooks = nil
    timing.fields = nil
end

-- The slowest join timing entries as `{ label, milliseconds, calls }`, for the boot report.
local function CollectJoinCosts()
    local timing = PROFILE.joinTiming
    if ( !timing ) then return nil end

    local entries = {}
    for i = 1, #timing.entries do
        local entry = timing.entries[i]
        if ( entry.calls > 0 ) then
            entries[#entries + 1] = entry
        end
    end

    table.sort(entries, function(a, b) return a.time > b.time end)

    local costs = {}
    for i = 1, math.min(JOIN_COST_REPORT, #entries) do
        costs[i] = { entries[i].label, math.floor(entries[i].time * 1000), entries[i].calls }
    end

    return costs
end

-- The source lines sampled most often inside frames that ran past `JOIN_SAMPLE_FRAME`, as `{ "file:line", samples }`.
local function CollectJoinSamples()
    local timing = PROFILE.joinTiming
    if ( !timing or !timing.samples ) then return nil end

    local list = {}
    for where, count in pairs(timing.samples) do
        list[#list + 1] = { string.sub(where, 1, 96), count }
    end

    table.sort(list, function(a, b) return a[2] > b[2] end)

    local samples = {}
    for i = 1, math.min(JOIN_SAMPLE_REPORT, #list) do
        samples[i] = list[i]
    end

    return samples
end

-- Sends the client's boot report to the server: the heap at every timeline mark, before and after its collection, the milliseconds since Lua started at each mark and spent collecting there, the peak sampled in the minute after the first frame, and how long ago Lua started, so the server can place the client's own timeline on its join timeline. When the join was timed it also carries the slowest code run between `GM:Initialize` and the first frame, the frames drawn in that window and the longest of them.
local function SendMemoryReport(stats, postPeak)
    local timing = PROFILE.joinTiming

    local marks = {}
    for i = 1, math.min(#stats.marks, MEMORY_REPORT_MARKS) do
        local mark = stats.marks[i]
        marks[i] = {
            mark.label,
            math.floor(mark.memory or 0),
            math.floor(mark.memoryAfter or mark.memory or 0),
            math.floor(( mark.time - stats.startTime ) * 1000),
            math.floor(( mark.gcTime or 0 ) * 1000),
        }
    end

    local payload = {
        arch = jit.arch,
        branch = BRANCH,
        postPeak = math.floor(postPeak),
        marks = marks,
        uptime = math.floor(( SysTime() - stats.startTime ) * 1000),
        costs = CollectJoinCosts(),
        frames = timing and timing.frames or nil,
        longestFrame = timing and math.floor(timing.longestFrame * 1000) or nil,
        longestFrameHeap = timing and timing.longestFrameHeap and math.floor(timing.longestFrameHeap) or nil,
        samples = CollectJoinSamples(),
        sampleTotal = timing and timing.sampleTotal or nil,
    }

    net.Start("marauth.profile.memory")
        net.WriteTable(payload)
    net.SendToServer()
end

-- Samples the heap for POST_LOAD_WATCH seconds after the first frame, then puts the collector's pause back and sends the memory report.
local function WatchPostLoad(stats)
    local peak = collectgarbage("count")
    local deadline = SysTime() + POST_LOAD_WATCH
    local nextSample = 0

    hook.Add("Think", "marauth.profile.memoryWatch", function()
        local now = SysTime()
        if ( now < nextSample ) then return end

        nextSample = now + POST_LOAD_INTERVAL
        peak = math.max(peak, collectgarbage("count"))
        if ( now < deadline ) then return end

        hook.Remove("Think", "marauth.profile.memoryWatch")

        if ( PROFILE.bootGCPause ) then
            collectgarbage("setpause", PROFILE.bootGCPause)
            PROFILE.bootGCPause = nil
        end

        SendMemoryReport(stats, peak)
    end)
end

-- Seals the boot pass and emits whatever the profiler level asks for. The server closes the book once the schema is up; the client waits for its first rendered frame, so the timeline covers the join as well as the load, then watches its memory for a minute and reports it.
local function FinishBootPass()
    local stats = marauth.util:SealBootPass()

    if ( CLIENT ) then
        EndJoinTiming()
        WatchPostLoad(stats)
    end

    if ( recordLevel >= 2 ) then
        marauth.util:PrintProfileReport(stats)
        return
    end

    marauth.util:PrintProfileSummary(stats)
end

-- Clients that already sent their boot memory report this session.
local memoryReported = setmetatable({}, { __mode = "k" })

-- Whether a number from a client is a plausible heap size in kilobytes.
local function IsHeapSize(value)
    return isnumber(value) and value >= 0 and value < 16777216
end

-- Whether a value from a client is a plausible duration in milliseconds, at most an hour. Clients from before the report carried times send nothing, which counts as missing rather than wrong.
local function IsDuration(value)
    return isnumber(value) and value >= 0 and value <= 3600000
end

-- Validates the slowest join code a client reported, returning `{ label, seconds, calls }` entries, or nil when the list is missing or malformed.
local function ReadJoinCosts(costs)
    if ( !istable(costs) or #costs > JOIN_COST_REPORT ) then return nil end

    local result = {}
    for i = 1, #costs do
        local cost = costs[i]
        if ( !istable(cost) or !isstring(cost[1]) or #cost[1] > 96 or !IsDuration(cost[2]) or !isnumber(cost[3]) or cost[3] < 0 or cost[3] >= 1e7 ) then return nil end

        result[i] = { cost[1], cost[2] / 1000, math.floor(cost[3]) }
    end

    return result
end

-- Validates the sampled source lines a client reported, returning `{ "file:line", samples }` entries, or nil when the list is missing or malformed.
local function ReadJoinSamples(samples)
    if ( !istable(samples) or #samples > JOIN_SAMPLE_REPORT ) then return nil end

    local result = {}
    for i = 1, #samples do
        local sample = samples[i]
        if ( !istable(sample) or !isstring(sample[1]) or #sample[1] > 96 or !isnumber(sample[2]) or sample[2] < 0 or sample[2] >= 1e9 ) then return nil end

        result[i] = { sample[1], math.floor(sample[2]) }
    end

    return result
end

-- Prints one client's boot memory report: the largest heap seen at a mark and where, the heap left after the load, the peak in the minute after it, and the three stages that grew the collected heap the most. A report that also carries times is handed on through `ClientBootReported(client, report)`, where `report.marks` holds `{ label, offset, gcTime }` in seconds since the client's Lua started and `report.startedAt` is the server's `SysTime()` when that was. When the client timed its join, `report.costs` holds its slowest code as `{ label, seconds, calls }`, `report.frames` the frames it drew between `GM:Initialize` and the first frame, `report.longestFrame` the longest of them in seconds and `report.longestFrameHeap` how many megabytes the Lua heap grew across it, and `report.samples` the source lines Lua was running most often inside frames over a second long, as `{ "file:line", samples }` out of `report.sampleTotal`.
local function ReceiveMemoryReport(client, payload)
    if ( memoryReported[client] or !istable(payload) or !istable(payload.marks) ) then return end
    if ( #payload.marks == 0 or #payload.marks > MEMORY_REPORT_MARKS or !IsHeapSize(payload.postPeak) ) then return end

    memoryReported[client] = true

    local peak, peakLabel, previous = 0, "?", 0
    local growth = {}
    local timed = IsDuration(payload.uptime) and {} or nil
    for i = 1, #payload.marks do
        local mark = payload.marks[i]
        if ( !istable(mark) or !isstring(mark[1]) or #mark[1] > 64 or !IsHeapSize(mark[2]) or !IsHeapSize(mark[3]) ) then return end

        if ( mark[2] > peak ) then peak, peakLabel = mark[2], mark[1] end

        growth[#growth + 1] = { mark[1], mark[3] - previous }
        previous = mark[3]

        if ( timed and IsDuration(mark[4]) and IsDuration(mark[5]) ) then
            timed[#timed + 1] = { mark[1], mark[4] / 1000, mark[5] / 1000 }
        else
            timed = nil
        end
    end

    table.sort(growth, function(a, b) return a[2] > b[2] end)

    local top = {}
    for i = 1, math.min(3, #growth) do
        top[i] = string.format("%s +%.0f MB", growth[i][1], growth[i][2] / 1024)
    end

    local arch = isstring(payload.arch) and string.sub(payload.arch, 1, 8) or "?"
    local branch = isstring(payload.branch) and string.sub(payload.branch, 1, 32) or "?"

    marauth.util:Print(string.format(
        "Boot memory: %s (%s) peaked at %.0f MB at %s, kept %.0f MB after loading, %.0f MB peak in the first minute (%s, %s). Most growth: %s.",
        client:Nick(), client:SteamID64(), peak / 1024, peakLabel, previous / 1024, payload.postPeak / 1024, arch, branch, table.concat(top, ", ")
    ))

    if ( timed ) then
        hook.Run("ClientBootReported", client, {
            marks = timed,
            startedAt = SysTime() - payload.uptime / 1000,
            costs = ReadJoinCosts(payload.costs),
            frames = isnumber(payload.frames) and payload.frames >= 0 and payload.frames < 1e7 and math.floor(payload.frames) or nil,
            longestFrame = IsDuration(payload.longestFrame) and payload.longestFrame / 1000 or nil,
            longestFrameHeap = isnumber(payload.longestFrameHeap) and math.abs(payload.longestFrameHeap) < 16777216 and payload.longestFrameHeap / 1024 or nil,
            samples = ReadJoinSamples(payload.samples),
            sampleTotal = isnumber(payload.sampleTotal) and payload.sampleTotal >= 0 and payload.sampleTotal < 1e9 and math.floor(payload.sampleTotal) or nil,
        })
    end
end

hook.Add("OnSchemaLoaded", "marauth.profile.schemaLoaded", function()
    recordLevel = profileLevel:GetInt()

    if ( CLIENT ) then return end

    net.Receive("marauth.profile.memory", function(len, client)
        local payload = net.ReadTable()
        ReceiveMemoryReport(client, payload)
    end)
    FinishBootPass()
end)

if ( SERVER ) then
    net.Receive("marauth.profile.memory", function(len, client)
        local payload = net.ReadTable()
        ReceiveMemoryReport(client, payload)
    end)
end

if ( CLIENT ) then
    hook.Add("InitPostEntity", "marauth.profile.initPostEntity", function()
        marauth.util:MarkPhase("client.initPostEntity")
    end)

    hook.Add("PlayerReady", "marauth.profile.playerReady", function()
        marauth.util:MarkPhase("client.playerReady")

        hook.Add("HUDPaint", "marauth.profile.firstFrame", function()
            local curtain = marauth.ui and marauth.ui.curtain
            if ( IsValid(curtain) and !curtain.bRevealing ) then return end

            hook.Remove("HUDPaint", "marauth.profile.firstFrame")

            marauth.util:MarkPhase("client.firstFrame")
            FinishBootPass()
        end)
    end)
end

--- Console command: `marauth_boot_report [pass] [topN]` Prints the timeline, per-subsystem rollup and slowest files for a recorded pass. Defaults to the boot pass and the twenty slowest files. Run it in the client console for client numbers and the server console for server numbers, the same per-realm convention `marauth_lua_refresh_full` uses.
---@realm shared
concommand.Add("marauth_boot_report", function(client, _, arguments)
    if ( !CanReport(client) ) then return end

    local stats = ResolvePass(arguments[1])
    if ( !stats ) then
        marauth.util:PrintWarning("Profile: no pass named \"" .. tostring(arguments[1] or BOOT_PASS) .. "\" was recorded.")
        return
    end

    marauth.util:PrintProfileReport(stats, tonumber(arguments[2]))
end)

--- Console command: `marauth_boot_report_dump [pass]` Writes a recorded pass to `marauth/global/profile/<realm>_<pass>.json` so two runs can be diffed offline instead of eyeballed in console.
---@realm shared
concommand.Add("marauth_boot_report_dump", function(client, _, arguments)
    if ( !CanReport(client) ) then return end

    local stats = ResolvePass(arguments[1])
    if ( !stats ) then
        marauth.util:PrintWarning("Profile: no pass named \"" .. tostring(arguments[1] or BOOT_PASS) .. "\" was recorded.")
        return
    end

    local realm = SERVER and "server" or "client"
    local path = "marauth/global/profile/" .. realm .. "_" .. marauth.util:SanitizeKey(stats.name) .. ".json"

    if ( !marauth.util:WriteJSON(path, marauth.util:BuildProfilePayload(stats)) ) then
        marauth.util:PrintWarning("Profile: failed to write " .. path)
        return
    end

    marauth.util:PrintSuccess("Profile: wrote " .. path)
end)
