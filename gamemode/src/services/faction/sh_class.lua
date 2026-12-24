---@class marauth.class
--- Class registry. Classes are sub-roles within a faction; every character carries a numeric class index alongside its faction index. The CRUD surface is shared with `marauth.faction` via `marauth.util:DefineRegistry`; this file owns the class-only `GetByFaction` lookup and the `CLASS.faction` resolution step.
marauth.class = marauth.class or {}

--- Resolves a `CLASS.faction` value to a numeric faction index. Accepts either a string faction id (e.g. `"citizen"`) or an already-numeric index. Sets the field to 0 if unresolvable; surfaces the broken reference via ErrorNoHalt because a class pointing at a nonexistent faction is a content bug worth seeing in the console.
---@realm shared
---@param definition table Class definition table with a `faction` field to resolve in place.
local function resolveFaction(definition)
    local value = definition.faction
    if ( isnumber(value) ) then
        definition.faction = value
        return
    end

    if ( isstring(value) ) then
        local faction = marauth.faction:Get(value)
        if ( istable(faction) ) then
            definition.faction = faction.index
            return
        end
    end

    ErrorNoHalt("[marauth.class] Class \"" .. tostring(definition.id) .. "\" has an unresolvable CLASS.faction (" .. tostring(value) .. ")\n")
    definition.faction = 0
end

marauth.util:DefineRegistry(marauth.class, {
    logName = "class",
    transformOnRegister = function(definition)
        resolveFaction(definition)
    end,
})

--- Returns every class whose owning faction matches the given faction index. Results are ordered by `CLASS.sortOrder` ascending; classes without a `sortOrder` fall back to their registration index, so mixing sorted and unsorted classes preserves a deterministic ordering.
---@realm shared
---@param factionIndex number
---@return table Array of class tables (may be empty).
function marauth.class:GetByFaction(factionIndex)
    local results = {}
    if ( !isnumber(factionIndex) ) then return results end

    for i = 1, #self.indices do
        local class = self.indices[i]
        if ( class.faction == factionIndex ) then
            results[#results + 1] = class
        end
    end

    table.sort(results, function(a, b)
        local aSort = tonumber(a.sortOrder) or math.huge
        local bSort = tonumber(b.sortOrder) or math.huge
        if ( aSort != bSort ) then return aSort < bSort end

        return ( a.index or 0 ) < ( b.index or 0 )
    end)

    return results
end

--- Returns the skin a faction or class definition gives a player. `skin` is a number, or a `function(definition, client)` returning one. A class that sets no skin and no model of its own wears its faction's model, so it takes the faction's skin as well.
---@realm shared
---@param definition table Faction or class definition.
---@param client Player Player wearing the definition's model.
---@return number skin
function marauth.class:ResolveSkin(definition, client)
    local skin = definition.skin

    if ( skin == nil and definition.model == nil and definition.models == nil and isnumber(definition.faction) ) then
        local faction = marauth.faction:GetByIndex(definition.faction)
        if ( istable(faction) ) then
            definition = faction
            skin = faction.skin
        end
    end

    if ( isfunction(skin) ) then
        skin = skin(definition, client)
    end

    return tonumber(skin) or 0
end

--- Loads class files from a directory. Walks `path/*.lua` and recurses into subdirectories. Each file runs with a global `CLASS` table in scope; populated fields are registered once the file completes.
---@realm shared
---@param path string LUA-relative directory path.
---@return boolean
function marauth.class:Include(path)
    if ( !isstring(path) or path == "" ) then
        marauth.util:PrintError("Include: Invalid path parameter provided")
        return false
    end

    marauth.util:PrintDebug("Including class files from path: " .. path)

    return marauth.util:WalkRegistryDirectory(path, {
        target = self,
        globalKey = "CLASS",
        logName = "class",
    })
end
