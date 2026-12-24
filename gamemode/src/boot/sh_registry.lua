---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.). Named-registry helpers shared by `marauth.faction`, `marauth.class`, and other "lookup table by string id + numeric index" subsystems. The convention these adopt: `target.stored` → keyed by string `id`; `target.indices` → 1-based array, ordered by registration time; each entry table has fields `id` (string) and `index` (number).

local DEFAULT_LOG_NAME = "registry"

local function maxFromValue(maxValue)
    local max = tonumber(maxValue)
    if ( !max or max <= 0 ) then return 0 end

    if ( max < 1 ) then
        return math.max(1, math.Round(player.GetCount() * max))
    end

    return math.Round(max)
end

--- Decorates `target` with the standard registry CRUD methods. After the call, the target exposes `Get(id)`, `GetByIndex(index)`, `Exists(id)`, `GetAll()`, `GetMaxPlayerCount(definitionOrID)`, and `Register(definition)`. Subsystems that need extra methods (e.g. classes' `GetByFaction`) declare those in their own file. `options`: `logName` string is a short label for log messages, defaults `"registry"`; `transformOnRegister` function(definition, target) mutates a definition before it is stored, used by classes to resolve `CLASS.faction` to a numeric index; `onAfterRegister` function(definition, target) runs after the entry is stored, used by factions to call `team.SetUp` and precache models.
---@realm shared
---@param target table The registry table to decorate.
---@param options? table Optional behavior overrides (`logName`, `transformOnRegister`, `onAfterRegister`).
---@return table # The same `target`, for chaining.
function marauth.util:DefineRegistry(target, options)
    if ( !istable(target) ) then
        marauth.util:PrintError("DefineRegistry: target must be a table.")
        return target
    end

    options = options or {}
    local logName = options.logName or DEFAULT_LOG_NAME

    target.stored  = target.stored  or {}
    target.indices = target.indices or {}

    --- Returns the stored definition for a string `id`, or nil when absent.
    ---@realm shared
    ---@param id string The registry entry id.
    ---@return table|nil # The definition table, or nil when not found.
    function target:Get(id)
        if ( !isstring(id) ) then return nil end

        return self.stored[id]
    end

    --- Returns the definition at a 1-based registration index, or nil when out of range.
    ---@realm shared
    ---@param index number The 1-based index.
    ---@return table|nil # The definition table, or nil when not found.
    function target:GetByIndex(index)
        if ( !isnumber(index) ) then return nil end

        return self.indices[index]
    end

    --- Returns true when a definition is registered under the given `id`.
    ---@realm shared
    ---@param id string The registry entry id.
    ---@return boolean
    function target:Exists(id)
        return istable(self:Get(id))
    end

    --- Returns the index-ordered array of all registered definitions.
    ---@realm shared
    ---@return table # The 1-based array of definitions.
    function target:GetAll()
        return self.indices
    end

    --- Resolves the maximum player count for a definition. Accepts either a definition table or its `id` string.
    ---@realm shared
    ---@param definitionOrID table|string A definition table or its id string.
    ---@return number # The resolved max player count, or 0 when unavailable.
    function target:GetMaxPlayerCount(definitionOrID)
        local definition = definitionOrID
        if ( isstring(definitionOrID) ) then
            definition = self:Get(definitionOrID)
        end

        if ( !istable(definition) ) then return 0 end

        return maxFromValue(definition.max)
    end

    --- Registers a fully populated definition table. Sets `definition.index` and inserts into both lookup tables. When a prior entry under the same id exists, the index is preserved so references elsewhere stay valid across reloads.
    ---@realm shared
    ---@param definition table The fully populated definition to register (requires `id`).
    ---@return number # The assigned 1-based index, or 0 on failure.
    function target:Register(definition)
        if ( !istable(definition) ) then
            marauth.util:PrintError("Cannot register " .. logName .. " with invalid definition.")
            return 0
        end

        if ( isfunction(options.transformOnRegister) ) then
            options.transformOnRegister(definition, self)
        end

        local id = definition.id
        local existing = isstring(id) and self.stored[id] or nil
        local index = (istable(existing) and existing.index) or (#self.indices + 1)

        definition.index = index
        self.indices[index] = definition

        if ( isstring(id) ) then
            self.stored[id] = definition
        end

        if ( isfunction(options.onAfterRegister) ) then
            options.onAfterRegister(definition, self)
        end

        return index
    end

    return target
end

--- Walks `path` for `*.lua` files, primes a global, runs each file, and registers the populated definition. For every file: 1. Compute `id` from the filename (strip extension + `sh_`/`sv_`/`cl_` prefix). 2. Set `_G[ctx.globalKey] = ctx.template` (deep-copied) merged with `{ id = id, index = preassignedIndex }`. 3. Optionally call `ctx.beforeInclude(globalDef)` so the loader can attach helpers. 4. Include the file via `marauth.util:Include(filePath, "shared")`. 5. Call `target:Register(globalDef)`. 6. Clear the global. Subdirectories are recursed into automatically.
--
-- Note: the walk lists `path/*` and filters the `.lua` extension itself rather than listing `path/*.lua`, because `file.Find`'s pattern filters BOTH files and folders: listing `*.lua` returns an empty directory array and silently skips every nested registry tree. `marauth.item:Include` documents the same trap.
--
-- `ctx` fields: `target` table (required) is the registry to register into; `globalKey` string (required) is the global symbol files are expected to populate; `template` table|nil is copied into the global before each file runs; `beforeInclude` function|nil is invoked with the prepared global before the file is included; `logName` string|nil is a short label for log lines.
---@realm shared
---@param path string LUA-relative directory.
---@param ctx table Walk context (`target`, `globalKey`, `template`, `beforeInclude`, `logName`).
---@return boolean # True when the walk proceeded, false on invalid arguments.
function marauth.util:WalkRegistryDirectory(path, ctx)
    if ( !isstring(path) or path == "" ) then return false end
    if ( !istable(ctx) or !istable(ctx.target) or !isstring(ctx.globalKey) ) then return false end

    if ( marauth.util:IsDirectoryUnchanged(path) ) then return true end

    local logName = ctx.logName or DEFAULT_LOG_NAME

    local files, directories = marauth.util:FindCached(path .. "/*")

    for i = 1, #files do
        local fileName = files[i]
        if ( !string.EndsWith(fileName, ".lua") ) then continue end

        local filePath = path .. "/" .. fileName

        if ( marauth.util:IsFileUnchanged(filePath) ) then continue end

        local id = string.StripExtension(fileName)
        local prefix = string.sub(id, 1, 3)
        if ( prefix == "sh_" or prefix == "sv_" or prefix == "cl_" ) then
            id = string.sub(id, 4)
        end

        local existing = ctx.target.stored[id]
        local index = (istable(existing) and existing.index) or (#ctx.target.indices + 1)

        if ( existing ) then
            marauth.util:PrintDebug(logName .. " \"" .. id .. "\" already exists, overwriting from file: " .. fileName)
        end

        local prepared = istable(ctx.template) and table.Copy(ctx.template) or {}
        prepared.id = id
        prepared.index = index

        _G[ctx.globalKey] = prepared

        if ( isfunction(ctx.beforeInclude) ) then
            ctx.beforeInclude(_G[ctx.globalKey])
        end

        marauth.util:PushForcedIncludes()
        marauth.util:Include(filePath, "shared")
        marauth.util:PopForcedIncludes()

        local definition = _G[ctx.globalKey]
        if ( istable(definition) ) then
            ctx.target:Register(definition)
        end

        _G[ctx.globalKey] = nil
    end

    if ( istable(directories) ) then
        for i = 1, #directories do
            self:WalkRegistryDirectory(path .. "/" .. directories[i], ctx)
        end
    end

    return true
end
