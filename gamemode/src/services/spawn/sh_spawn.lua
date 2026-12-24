---@class marauth.spawn
--- Reader for the `FACTION.spawns` / `CLASS.spawns` tables and owner of the spawn selection flow. Resolves the zones a character may spawn in on the running map, picks points inside them, and answers the single eligibility question both the picker and `GM:PlayerSelectSpawn` key off. Deliberately shared rather than server-only: the client predicts whether a picker is coming so it can hold its fade to black instead of revealing the world first, and that prediction has to be the same code the server decides with.
marauth.spawn = marauth.spawn or {}

--- Why a spawn selection was opened. Carried in the `spawn.open` payload so schemas hooking `OnSpawnSelectionOpened` can tell a fresh embodiment from a respawn without tracking state themselves.
MARAUTH_SPAWN_REASON_LOAD = "load"
MARAUTH_SPAWN_REASON_RESPAWN = "respawn"
MARAUTH_SPAWN_REASON_FACTION = "faction"
MARAUTH_SPAWN_REASON_MANUAL = "manual"

--- Returns the zone table a faction or class definition declares for `map`, or nil when it declares none. Takes any definition table rather than a faction specifically, so the same reader serves both registries.
---@realm shared
---@param definition table|nil Registered faction or class table.
---@param map? string Map name; defaults to the running map.
---@return table|nil zones Zone label to Vector array, or nil when nothing is declared for that map.
function marauth.spawn:GetDefinitionZones(definition, map)
    if ( !istable(definition) ) then return nil end

    if ( marauth.builder and marauth.builder.GetSpawnZones ) then
        local roleKind = marauth.class and marauth.class:Get(definition.id) == definition and "class" or "faction"
        local zones = marauth.builder:GetSpawnZones(roleKind, definition.id, map)
        if ( zones ) then return zones end
    end

    if ( !istable(definition.spawns) ) then return nil end

    local zones = definition.spawns[map or game.GetMap()]
    if ( !istable(zones) ) then return nil end

    return zones
end

--- Resolves the zones in force for a character, applying class-over-faction precedence: a class declaring `CLASS.spawns` for the map replaces the faction's table outright rather than merging, so a class can be posted somewhere its faction never lists.
---@realm shared
---@param character table|nil Character to resolve for.
---@param map? string Map name; defaults to the running map.
---@return table|nil zones Zone label to Vector array, or nil when neither role declares anything.
function marauth.spawn:GetCharacterZones(character, map)
    if ( !istable(character) ) then return nil end

    map = map or game.GetMap()

    local classZones = self:GetDefinitionZones(character:GetClassTable(), map)
    if ( classZones ) then return classZones end

    return self:GetDefinitionZones(character:GetFactionTable(), map)
end

--- Returns a character's zone labels as an alphabetically sorted array. Sorted rather than left in `pairs` order so the picker's rows land in the same order between two openings and between two clients; Lua hash iteration order is not a contract.
---@realm shared
---@param character table|nil Character to resolve for.
---@param map? string Map name; defaults to the running map.
---@return string[] labels Sorted zone labels; empty when there is no data.
function marauth.spawn:GetZoneLabels(character, map)
    local labels = {}

    local zones = self:GetCharacterZones(character, map)
    if ( !zones ) then return labels end

    for label, points in pairs(zones) do
        if ( isstring(label) and istable(points) and points[1] != nil ) then
            labels[#labels + 1] = label
        end
    end

    table.sort(labels)

    return labels
end

--- True when a character has at least one usable zone for `map`. This is the whole eligibility test for the character-load picker: the load path is deliberately flagless, so having authored spawn data is the opt-in.
---@realm shared
---@param character table|nil Character to test.
---@param map? string Map name; defaults to the running map.
---@return boolean bHas True when at least one zone with points exists.
function marauth.spawn:HasZones(character, map)
    return self:GetZoneLabels(character, map)[1] != nil
end

--- True when a character should be shown the picker rather than placed silently. Folds `HasZones` together with the single-zone shortcut into one predicate on purpose: the server's decision to send `spawn.open` and the client's decision to hold a black screen must produce the same answer, and a disagreement here strands the client on black waiting for a message that was never sent.
---@realm shared
---@param character table|nil Character to test.
---@param map? string Map name; defaults to the running map.
---@param extraOptions? number One-off options on offer besides the role's zones; see `GetLoadOptionCount`.
---@return boolean bOffer True when the picker should be opened.
function marauth.spawn:ShouldOfferPicker(character, map, extraOptions)
    local count = #self:GetZoneLabels(character, map) + ( extraOptions or 0 )
    if ( count == 0 ) then return false end
    if ( count > 1 ) then return true end

    return MARAUTH_CONFIG_SPAWN_SELECT_SINGLE == true
end

--- Returns how many one-off options the server resolved for a character's current load. Stamped on the character before `character.loaded` is sent, because those options depend on server-only state and the client's fade prediction still has to match the server's decision.
---@realm shared
---@param character table|nil Character to read.
---@return number count Number of load options; 0 when there are none.
function marauth.spawn:GetLoadOptionCount(character)
    return istable(character) and tonumber(character.loadOptionCount) or 0
end

--- Returns the number of points declared in a zone, or 0 when the label is unknown. Used to build the "N POSITIONS" subtext without shipping the points themselves.
---@realm shared
---@param character table|nil Character whose zones are consulted.
---@param label string Zone label exactly as declared in the spawn table.
---@param map? string Map name; defaults to the running map.
---@return number count Number of points in the zone.
function marauth.spawn:GetZonePointCount(character, label, map)
    local zones = self:GetCharacterZones(character, map)
    if ( !zones or !isstring(label) ) then return 0 end

    local points = zones[label]

    return istable(points) and #points or 0
end

--- Returns a random Vector from the named zone, or nil when the label is unknown or its list is empty.
---@realm shared
---@param character table|nil Character whose zones are consulted.
---@param label string Zone label exactly as declared in the spawn table.
---@param map? string Map name; defaults to the running map.
---@return Vector|nil position A copy of one of the zone's points.
function marauth.spawn:PickPointInZone(character, label, map)
    local zones = self:GetCharacterZones(character, map)
    if ( !zones or !isstring(label) ) then return nil end

    local points = zones[label]
    if ( !istable(points) or points[1] == nil ) then return nil end

    return Vector(points[math.random(1, #points)])
end

--- Returns a random Vector from a random zone. Uniform over zones first and only then over the points inside the chosen one, because a zone is the unit of authorial intent and how densely someone happened to mark one up should not make it likelier.
---@realm shared
---@param character table|nil Character whose zones are consulted.
---@param map? string Map name; defaults to the running map.
---@return Vector|nil position
---@return string|nil label The zone the point came from.
function marauth.spawn:PickRandomPoint(character, map)
    local labels = self:GetZoneLabels(character, map)
    if ( labels[1] == nil ) then return nil, nil end

    local label = labels[math.random(1, #labels)]

    return self:PickPointInZone(character, label, map), label
end
