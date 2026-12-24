---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.). This file owns the boot-time model precache deferral: while the framework, the engine's entity sweep and the schema load on the server, `Model()` queues instead of loading, and the queue is drained a slice per tick once the server is up. Precaching does nothing on the client, so there the helpers below are plain pass-throughs.

marauth.util = marauth.util or {}

---@class marauth.util.precache
--- Persistent deferral state. Hangs off `marauth.util` so an autorefresh of this file cannot drop the queue or put the engine's `Model` back twice.
---@field queue table Model paths in the order they were first asked for.
---@field queued table<string, boolean> Set view of `queue`, so a model named by twenty files is loaded once.
---@field cursor number Index of the next queue entry the drain will load.
---@field bDeferring boolean True while `Model()` is queuing rather than loading.
---@field bBootDone boolean True once the boot window has closed; a refresh of the boot sequence never reopens it.
---@field engineModel function|nil The engine's own `Model`, held while it is swapped out.
---@field hibernateThink string|nil Value `sv_hibernate_think` had before the drain forced it on, restored when the drain finishes.
---@field bHoldAwake boolean|nil True once `HoldServerAwake` has claimed `sv_hibernate_think` for the session, so the drain leaves it on.
marauth.util.precache = marauth.util.precache or {
    queue = {},
    queued = {},
    cursor = 1,
    bDeferring = false,
    bBootDone = false,
}

local PRECACHE = marauth.util.precache

-- Timer driving the drain. One model is loaded per tick at minimum, then more while the slice budget allows.
local DRAIN_TIMER = "marauth.precache.drain"

-- Seconds of work a drain tick may spend while players are connected. A single player model can take most of a second on its own, so the budget only decides whether a second model follows the first in the same tick.
local DRAIN_BUDGET_OCCUPIED = 0.004

-- Seconds of work a drain tick may spend on an empty server, where nobody can feel the hitch.
local DRAIN_BUDGET_EMPTY = 0.25

-- The engine's precache entry point, captured once so the drain keeps working whatever `Model` currently points at.
local PrecacheModel = util.PrecacheModel

-- Stand-in for `Model()` during the boot window. Kept on the persistent table so its identity survives an autorefresh and `EndBootPrecache` can tell whether `Model` is still ours to restore.
PRECACHE.deferredModel = PRECACHE.deferredModel or function(model)
    return marauth.util:QueueModelPrecache(model)
end

--- Asks for a model to be precached and returns the path unchanged, so it can stand anywhere `Model()` stands. During the server's boot window the model joins the drain queue; at any other time it is precached immediately, which is exactly what `Model()` does.
---@realm shared
---@param model string Model path, e.g. `"models/props_c17/oildrum001.mdl"`.
---@return string model The same path.
function marauth.util:QueueModelPrecache(model)
    if ( !isstring(model) or model == "" ) then return model end

    if ( !PRECACHE.bDeferring ) then
        PrecacheModel(model)
        return model
    end

    if ( PRECACHE.queued[model] ) then return model end

    PRECACHE.queued[model] = true
    PRECACHE.queue[#PRECACHE.queue + 1] = model

    return model
end

--- Opens the server's boot window: from here until `EndBootPrecache`, `Model()` queues its model rather than loading it. Loading a player or view model costs the server tens to hundreds of milliseconds each, and faction, class and weapon files name well over a hundred of them at file scope, which made precaching the larger part of the boot. Only the initial load can open it, recognised by the profiler's boot pass still being live; a refresh of the boot sequence later in the session runs with `Model()` untouched, since nothing would be left to close the window.
---@realm shared
function marauth.util:BeginBootPrecache()
    if ( !SERVER ) then return end
    if ( PRECACHE.bDeferring or PRECACHE.bBootDone ) then return end
    if ( !isfunction(Model) ) then return end
    if ( self:GetPassStats().name != "boot" ) then return end

    if ( Model != PRECACHE.deferredModel ) then
        PRECACHE.engineModel = Model
    end

    Model = PRECACHE.deferredModel
    PRECACHE.bDeferring = true
end

--- True while the boot window is open and `Model()` is queuing.
---@realm shared
---@return boolean bDeferring
function marauth.util:IsPrecacheDeferred()
    return PRECACHE.bDeferring
end

--- Returns how many queued models the drain has not loaded yet.
---@realm shared
---@return number pending
function marauth.util:GetPendingPrecacheCount()
    return math.max(0, #PRECACHE.queue - PRECACHE.cursor + 1)
end

-- Puts `sv_hibernate_think` back the way the drain found it, unless `HoldServerAwake` has claimed it for the session.
local function RestoreHibernation()
    local previous = PRECACHE.hibernateThink
    if ( previous == nil ) then return end

    PRECACHE.hibernateThink = nil
    if ( PRECACHE.bHoldAwake ) then return end

    RunConsoleCommand("sv_hibernate_think", previous)
end

-- An empty dedicated server hibernates and stops running timers, which would leave the queue untouched until the first player joined and then load it under their feet. The drain keeps the server awake for the few seconds it needs.
local function KeepServerAwake()
    if ( PRECACHE.hibernateThink != nil ) then return end

    local hibernateThink = GetConVar("sv_hibernate_think")
    if ( !hibernateThink or hibernateThink:GetBool() ) then return end

    PRECACHE.hibernateThink = hibernateThink:GetString()
    RunConsoleCommand("sv_hibernate_think", "1")
end

--- Keeps an empty server thinking for the rest of the session, for anything that must keep working with nobody connected. The claim is recorded here rather than read back from the convar because `RunConsoleCommand` only applies on a later frame, so a caller on the tick the drain starts would otherwise have its value recorded as off and restored over its own setting.
---@realm server
function marauth.util:HoldServerAwake()
    if ( !SERVER ) then return end

    PRECACHE.bHoldAwake = true
    RunConsoleCommand("sv_hibernate_think", "1")
end

-- Clears the queue once every entry has been loaded.
local function FinishDrain()
    timer.Remove(DRAIN_TIMER)

    PRECACHE.queue = {}
    PRECACHE.queued = {}
    PRECACHE.cursor = 1

    RestoreHibernation()
end

-- Seconds the current drain tick may spend.
local function DrainBudget()
    if ( player.GetCount() == 0 ) then
        return DRAIN_BUDGET_EMPTY
    end

    return DRAIN_BUDGET_OCCUPIED
end

-- Loads queued models until the tick's budget is spent. Models already resident (a map entity or a joining player may have needed one first) are skipped for free.
local function DrainStep()
    local queue = PRECACHE.queue
    local budget = DrainBudget()
    local startTime = SysTime()

    while ( PRECACHE.cursor <= #queue ) do
        local model = queue[PRECACHE.cursor]
        PRECACHE.cursor = PRECACHE.cursor + 1

        if ( !util.IsModelLoaded(model) ) then
            PrecacheModel(model)

            if ( SysTime() - startTime >= budget ) then return end
        end
    end

    FinishDrain()
end

--- Starts draining the queue, one slice per tick. Safe to call repeatedly; a running drain simply picks up whatever was queued since.
---@realm shared
function marauth.util:StartPrecacheDrain()
    if ( self:GetPendingPrecacheCount() == 0 ) then
        FinishDrain()
        return
    end

    KeepServerAwake()

    timer.Create(DRAIN_TIMER, 0, 0, DrainStep)
end

--- Closes the boot window: `Model()` is handed back to the engine and the queue collected during boot starts draining. Called once the schema has loaded, and again as a safety net when the map's entities are up.
---@realm shared
function marauth.util:EndBootPrecache()
    if ( !PRECACHE.bDeferring ) then return end

    PRECACHE.bDeferring = false
    PRECACHE.bBootDone = true

    if ( Model == PRECACHE.deferredModel and isfunction(PRECACHE.engineModel) ) then
        Model = PRECACHE.engineModel
    end

    self:StartPrecacheDrain()
end

--- Loads everything still queued right now, in one go. For code that is about to need a queued model resident and cannot wait for the drain.
---@realm shared
function marauth.util:FlushPrecacheQueue()
    local queue = PRECACHE.queue

    while ( PRECACHE.cursor <= #queue ) do
        local model = queue[PRECACHE.cursor]
        PRECACHE.cursor = PRECACHE.cursor + 1

        if ( !util.IsModelLoaded(model) ) then
            PrecacheModel(model)
        end
    end

    if ( !PRECACHE.bDeferring ) then
        FinishDrain()
    end
end

hook.Add("InitPostEntity", "marauth.precache.safety", function()
    marauth.util:EndBootPrecache()
end)
