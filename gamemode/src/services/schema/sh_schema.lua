---@class marauth.schema
--- Schema bootstrap. The schema is the active gamemode (e.g. `marauth-hl2rp`); this file owns its discovery, load order, and per-map config resolution.
marauth.schema = marauth.schema or {}
marauth.schema.stored = marauth.schema.stored or {}

-- Top-level directories under `gamemode/src/` (the schema's source folder) that the autoload sweep skips because each is handled by its own loader.
local AUTOLOAD_RESERVED = {
    ["libraries"]  = true,
    ["meta"]       = true,
    ["core"]       = true,
    ["hooks"]      = true,
    ["networking"] = true,
    ["interface"]  = true,
    ["factions"]   = true,
    ["classes"]    = true,
    ["ranks"]      = true,
    ["items"]      = true,
    ["config"]     = true,
    ["boot.lua"]   = true,
}

--- Attaches every function-valued member of `schema` as an engine hook. The schema must carry a `uniqueID` (set automatically by `Initialize`).
---@realm shared
---@param schema table Schema table whose function members become hooks.
function marauth.schema:AttachHooks(schema)
    if ( istable(schema) and isstring(schema.uniqueID) ) then
        self.stored[schema.uniqueID] = schema
    end

    marauth.util:AttachHooks(schema, "schema", self.stored)
end

-- Loads the per-map override for `mapName`, which may be a single `maps/<mapname>.lua` file or a `maps/<mapname>/` directory whose Lua files are included by filename realm prefix; when both exist the file loads first, then the directory. Returns false when the schema ships neither.
local function loadMapConfig(configPath, mapName)
    local mapsPath = configPath .. "/maps/" .. mapName
    local mapConfigFile = mapsPath .. ".lua"
    local bLoaded = false

    if ( marauth.util:FileExists(mapConfigFile) ) then
        marauth.util:Include(mapConfigFile, "shared")
        bLoaded = true
    end

    if ( marauth.util:IsDirectory(mapsPath) ) then
        marauth.util:IncludeDirectory(mapsPath, true)
        bLoaded = true
    end

    return bLoaded
end

--- Loads schema-side configuration from `<active>/gamemode/src/config`, including the per-map override for the active map. The whole tree is force-included: the schema is the last word on every `MARAUTH_CONFIG_*` global, so its declarations have to be re-applied on every pass regardless of whether the schema's own files changed. The force covers the root sweep, not just the map branch. A reload pass that re-runs any framework declaration of a `MARAUTH_CONFIG_*` global - the engine's own autorefresh of `services/config/sh_config.lua`, or a framework addon re-running its `sh_config.lua` inside the forced scope `marauth.addon` opens around a changed addon - resets that global to the framework default, and change detection would then skip the schema file that overrides it because the schema file itself did not change. The framework default stands until the next map load, which is exactly the schema override going missing. Config files assign and register into keyed registries, so re-running them is idempotent and costs a handful of includes per pass.
---@realm shared
---@param active string Active gamemode folder.
function marauth.schema:LoadConfig(active)
    local configPath = active .. "/gamemode/src/config"
    local mapName = ( isfunction(game.GetMap) and game.GetMap() ) or ""

    marauth.util:PushForcedIncludes()

    marauth.util:IncludeDirectory(configPath, true, {
        ["maps"] = true
    })

    local bLoaded = mapName != "" and loadMapConfig(configPath, mapName)

    marauth.util:PopForcedIncludes()

    if ( mapName == "" ) then return end

    if ( bLoaded ) then
        marauth.util:PrintSuccess("Loaded schema map config for \"" .. mapName .. "\".")
    else
        marauth.util:PrintWarning("No schema map config found for map \"" .. mapName .. "\".")
    end
end

--- Boots the active schema. Running the framework directly rather than a schema makes `active` "marauth", which points every path below at the framework's own tree: the boot file is `src/boot.lua`, which would re-run external, ui, all four service tiers and hooks a second time, and the addon sweep further down would repeat the one `GM:Initialize` already did. There is no schema to load in that case, so the whole sequence is skipped.
---@realm shared
---@return boolean? bFailed Returns false when the schema boot file fails to load; nil otherwise.
function marauth.schema:Initialize()
    SCHEMA = SCHEMA or { folder = engine.ActiveGamemode() }

    local active = SCHEMA.folder or engine.ActiveGamemode()
    SCHEMA.uniqueID = SCHEMA.uniqueID or active

    if ( active == "marauth" ) then
        SCHEMA.name = SCHEMA.name or GAMEMODE.Name
        self:AttachHooks(SCHEMA)

        hook.Run("OnSchemaLoaded")
        marauth.util:MarkPhase("schema.loaded")

        return
    end

    local boot = marauth.util:Include(active .. "/gamemode/src/boot.lua", "shared")
    if ( boot == false ) then
        marauth.util:PrintError("Failed to load schema boot file for \"" .. active .. "\". Please ensure your schema is set up correctly.")
        return false
    end

    marauth.util:MarkPhase("schema.boot")

    local schemaRoot = active .. "/gamemode/src"
    marauth.util:IncludeFrameworkSubdirs(schemaRoot)
    marauth.util:MarkPhase("schema.subdirs")

    marauth.util:IncludeDirectory(schemaRoot, true, AUTOLOAD_RESERVED)
    marauth.util:MarkPhase("schema.src")

    marauth.faction:Include(schemaRoot .. "/factions")
    marauth.util:MarkPhase("schema.factions")

    marauth.class:Include(schemaRoot .. "/classes")
    marauth.util:MarkPhase("schema.classes")

    marauth.item:Include(schemaRoot .. "/items")
    marauth.util:MarkPhase("schema.items")

    marauth.addon:Include(active .. "/gamemode/addons")
    marauth.util:MarkPhase("schema.addons")

    self:LoadConfig(active)
    marauth.util:MarkPhase("schema.config")

    marauth.util:SignDirectory(schemaRoot)

    self:AttachHooks(SCHEMA)

    hook.Run("OnSchemaLoaded")
    marauth.util:MarkPhase("schema.loaded")
end
