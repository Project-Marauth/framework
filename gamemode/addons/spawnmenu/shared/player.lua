--- Player meta extensions that Sandbox's spawnmenu / toolgun / spawn commands rely on. Ported from `sandbox/gamemode/player_extension.lua`. Without these, `Player:GetTool` (used by the toolgun ControlPanel) and `Player:CheckLimit` / `AddCount` / `AddCleanup` (used by `PlayerSpawn*` hooks) are nil and every spawn silently fails.
---@class Player
---@realm shared

local meta = FindMetaTable("Player")
if ( !meta ) then return end

if ( SERVER ) then
    g_SBoxObjects = g_SBoxObjects or {}
end

--- Spawn-limit check stub; always passes because spawn limits are disabled in marauth.
---@realm shared
---@param str string Limit name being checked.
---@return boolean allowed Always true.
function meta:CheckLimit(str)
    return true
end

local function CleanInvalidEntities(uid)
    if ( !g_SBoxObjects[uid] ) then return end

    for countType, entities in pairs(g_SBoxObjects[uid]) do
        for k, v in pairs(entities) do
            if ( !IsValid(v) ) then entities[k] = nil end
        end

        if ( !next(entities) ) then g_SBoxObjects[uid][countType] = nil end
    end

    if ( !next(g_SBoxObjects[uid]) ) then g_SBoxObjects[uid] = nil end
end

local function QueueUpdateCleanup(uid, countType)
    timer.Create("SBoxCountUpdate_" .. countType .. "_" .. uid, 0, 1, function()
        CleanInvalidEntities(uid)
    end)
end

local function QueueUpdateCounts(ply, countType)
    local key = ply:UniqueID()
    timer.Create("SBoxCountUpdate_" .. countType .. "_" .. key, 0, 1, function()
        if ( IsValid(ply) ) then ply:GetCount(countType) else CleanInvalidEntities(key) end
    end)
end

--- Returns how many entities of a given count type the player owns, pruning invalid entries and syncing the networked count.
---@realm shared
---@param str string Count type (e.g. "props", "ragdolls").
---@param minus? number Amount subtracted from the networked count value (default 0).
---@return number count Number of valid owned entities of this type.
function meta:GetCount(str, minus)
    if ( CLIENT ) then
        return self:GetNWInt("Count." .. str, 0)
    end

    if ( !self:IsValid() ) then return end

    local key = self:UniqueID()
    local tab = g_SBoxObjects[key]
    if ( !tab or !tab[str] ) then
        self:SetNWInt("Count." .. str, 0)
        return 0
    end

    local c = 0
    for k, v in pairs(tab[str]) do
        if ( IsValid(v) and !v:IsMarkedForDeletion() ) then
            c = c + 1
        else
            tab[str][k] = nil
        end
    end

    if ( c == 0 ) then tab[str] = nil end
    if ( !next(tab) ) then g_SBoxObjects[key] = nil end

    minus = minus or 0
    self:SetNWInt("Count." .. str, math.max(c - minus, 0))

    return c
end

--- Registers an entity under a count type for this player and schedules count cleanup when it is removed (server-only).
---@realm server
---@param str string Count type to register the entity under.
---@param ent Entity Entity to track.
function meta:AddCount(str, ent)
    if ( !SERVER ) then return end

    local key = self:UniqueID()
    g_SBoxObjects[key] = g_SBoxObjects[key] or {}
    g_SBoxObjects[key][str] = g_SBoxObjects[key][str] or {}

    local tab = g_SBoxObjects[key][str]

    table.insert(tab, ent)

    QueueUpdateCounts(self, str)

    ent:CallOnRemove("GetCountUpdate", function(removedEnt, ply, countType, uid)
        if ( !IsValid(ply) ) then ply = player.GetByUniqueID(uid) end
        if ( !IsValid(ply) ) then QueueUpdateCleanup(uid, countType) return end

        QueueUpdateCounts(ply, countType)
    end, self, str, key)
end

--- Returns the toolgun ToolObj for the given mode, used by the spawnmenu control panel.
---@realm shared
---@param mode string Tool mode name.
---@return table|nil tool Tool object for the mode, or nil if the toolgun or mode is unavailable.
function meta:GetTool(mode)
    local wep = self:GetWeapon("gmod_tool")
    if ( !IsValid(wep) or !wep.GetToolObject ) then return nil end

    local tool = wep:GetToolObject(mode)
    if ( !tool ) then return nil end

    return tool
end

if ( SERVER ) then
    --- Registers an entity with the cleanup system under the given type for this player.
    ---@realm server
    ---@param type string Cleanup category (e.g. "props", "npcs").
    ---@param ent Entity Entity to track for cleanup.
    function meta:AddCleanup(type, ent)
        cleanup.Add(self, type, ent)
    end

    --- Tells the client to run the LimitHit hook for the given limit name.
    ---@realm server
    ---@param str string Limit name that was hit.
    function meta:LimitHit(str)
        self:SendLua(string.format("hook.Run(\"LimitHit\", %q)", str))
    end

    --- Sends a one-time gameplay hint to the client, suppressing repeats of the same hint.
    ---@realm server
    ---@param str string Hint identifier.
    ---@param delay number Delay in seconds before the hint is shown.
    function meta:SendHint(str, delay)
        self.Hints = self.Hints or {}
        if ( self.Hints[str] ) then return end

        self:SendLua(string.format("hook.Run(\"AddHint\", %q, %d)", str, delay))
        self.Hints[str] = true
    end

    --- Tells the client to suppress a hint, marking it as already shown so it never appears.
    ---@realm server
    ---@param str string Hint identifier to suppress.
    function meta:SuppressHint(str)
        self.Hints = self.Hints or {}
        if ( self.Hints[str] ) then return end

        self:SendLua(string.format("hook.Run(\"SuppressHint\", %q)", str))
        self.Hints[str] = true
    end
end
