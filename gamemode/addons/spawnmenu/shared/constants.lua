--- Shared constants and convars for the spawnmenu addon.
---@realm shared

-- Replicated so client + server agree on the mask used for tool traces and the maximum search results returned by spawnmenu providers.
MARAUTH_TOOL_TRACE_MASK = bit.bor(CONTENTS_SOLID, CONTENTS_MOVEABLE, CONTENTS_MONSTER, CONTENTS_WINDOW, CONTENTS_DEBRIS, CONTENTS_GRATE, CONTENTS_AUX)

-- Entities tab category that lists every registered lootable type, one tile per world model.
MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY = "Marauth: Lootables"

if ( CLIENT ) then
    list.Set("ContentCategoryIcons", MARAUTH_SPAWNMENU_LOOTABLE_CATEGORY, "icon16/box.png")
end

-- Sandbox `sbox_max*` limits. These are created by sandbox's own startup files, but marauth derives from `base` so they don't exist by default. Without them, `Player:CheckLimit("props")` reads `cvars.Number("sbox_maxprops", 0)` and rejects every spawn. Defaults below match stock Sandbox; `-1` means unlimited.
local SBOX_LIMITS = {
    props        = 150,
    ragdolls     = 25,
    effects      = 50,
    npcs         = 10,
    vehicles     = 6,
    sents        = 20,
    constraints  = 200,
    balloons     = 10,
    buttons      = 20,
    cameras      = 10,
    dynamite     = 10,
    emitters     = 5,
    hoverballs   = 20,
    lamps        = 20,
    lights       = 20,
    paintcans    = 50,
    pulleys      = 20,
    spawners     = 3,
    thrusters    = 30,
    turrets      = 8,
    wheels       = 20,
}

for name, default in pairs(SBOX_LIMITS) do
    if ( !ConVarExists("sbox_max" .. name) ) then
        CreateConVar("sbox_max" .. name, tostring(default), FCVAR_REPLICATED, "Maximum " .. name .. " a player can spawn. -1 for unlimited.")
    end
end

-- Other Sandbox convars referenced by the toolgun / spawn handlers but never created in marauth.
if ( !ConVarExists("sbox_godmode") ) then
    CreateConVar("sbox_godmode", "0", FCVAR_REPLICATED, "Whether players can take damage.")
end

if ( !ConVarExists("sbox_playershurtplayers") ) then
    CreateConVar("sbox_playershurtplayers", "1", FCVAR_REPLICATED, "Whether players can damage each other.")
end

if ( !ConVarExists("sbox_noclip") ) then
    CreateConVar("sbox_noclip", "1", FCVAR_REPLICATED, "Whether noclip is allowed.")
end

if ( !ConVarExists("sbox_persist") ) then
    CreateConVar("sbox_persist", "", FCVAR_ARCHIVE, "Name of the persistence file.")
end

if ( !ConVarExists("sbox_search_maxresults") ) then
    CreateClientConVar("sbox_search_maxresults", "1024", true, false, "The maximum amount of results the spawnmenu search should show.")
end

if ( !ConVarExists("sbox_bonemanip_npc") ) then
    CreateConVar("sbox_bonemanip_npc", "0", FCVAR_REPLICATED, "Whether bone manipulation is allowed on NPCs.")
end

if ( !ConVarExists("sbox_bonemanip_player") ) then
    CreateConVar("sbox_bonemanip_player", "0", FCVAR_REPLICATED, "Whether bone manipulation is allowed on players.")
end

if ( !ConVarExists("sbox_bonemanip_misc") ) then
    CreateConVar("sbox_bonemanip_misc", "1", FCVAR_REPLICATED, "Whether bone manipulation is allowed on everything else.")
end

-- Cleanup registries the spawn commands push entities into so the engine's `cleanup` library can wipe them between rounds / admin invocations.
if ( !cleanup or !cleanup.GetTable ) then return end

local CLEANUP_GROUPS = {
    "props",
    "ragdolls",
    "effects",
    "npcs",
    "constraints",
    "ropeconstraints",
    "sents",
    "vehicles",
}

for i = 1, #CLEANUP_GROUPS do
    local registered = cleanup.GetTable()
    if ( !registered[CLEANUP_GROUPS[i]] ) then
        cleanup.Register(CLEANUP_GROUPS[i])
    end
end
