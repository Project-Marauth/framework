---@class marauth.lastZone
--- Remembers the zone a character left the world in and resolves it into a spawn option on their next load. A role opts in with `bReturnToLastZone`. Arrival points come from the navmesh inside the remembered zone: its hiding spots first, then random ground on a nav area when the mesh was never analyzed and holds none. A map with no navmesh offers nothing.
marauth.lastZone = marauth.lastZone or {}

-- Key the remembered zone is stored under in `character.data`. Stripped from `CHARACTER:GetNetworked`, so other clients never learn where someone logged out.
local DATA_KEY = "lastZone"
-- Row title in the spawn picker. The zone's own name is shown underneath it.
local OPTION_LABEL = "@lastzone.option.label"
-- `CNavArea:GetHidingSpots` type for spots in a corner with hard cover nearby.
local HIDING_SPOT_IN_COVER = 1
-- Upper bound on the points kept for one option. Candidates are shuffled first, so this keeps the choice random while bounding the per-point traces and zone lookups.
local MAX_POINTS = 32
-- How far above and below a candidate the player hull is dropped to find standing room, matching the height a player can step.
local SETTLE_HEIGHT = Vector(0, 0, 18)
-- Offset from the feet to the point the zone tracker tests, so a point only counts as inside the zone if a player standing on it would be.
local STAND_CENTER = Vector(0, 0, 36)

--- Returns every nav area overlapping a logical zone's volumes, without duplicates or flooded areas.
---@realm server
---@param zone table Logical zone.
---@return CNavArea[] areas
local function collectAreas(zone)
    local areas = {}
    local seen = {}

    for _, record in ipairs(zone.records) do
        local mins, maxs = marauth.zone:GetType(record.type).AABB(record)

        for _, area in ipairs(navmesh.FindInBox(mins, maxs)) do
            local id = area:GetID()

            if ( !seen[id] and !area:IsUnderwater() ) then
                seen[id] = true
                areas[#areas + 1] = area
            end
        end
    end

    return areas
end

--- Returns the in-cover hiding spots of a list of nav areas.
---@realm server
---@param areas CNavArea[] Areas to read.
---@return Vector[] spots
local function collectHidingSpots(areas)
    local spots = {}

    for i = 1, #areas do
        local hiding = areas[i]:GetHidingSpots(HIDING_SPOT_IN_COVER)

        for j = 1, #hiding do
            spots[#spots + 1] = hiding[j]
        end
    end

    return spots
end

--- Returns one random ground point per nav area.
---@realm server
---@param areas CNavArea[] Areas to read.
---@return Vector[] points
local function collectGroundPoints(areas)
    local points = {}

    for i = 1, #areas do
        points[i] = areas[i]:GetRandomPoint()
    end

    return points
end

--- Reduces raw candidates to random points a player can stand on in this zone. A spot is dropped when the player hull does not fit there, or when a higher-priority zone claims it, so a nested restricted area is never entered through the zone around it.
---@realm server
---@param client Player Player being placed; supplies the hull.
---@param zone table Logical zone the points must belong to.
---@param candidates Vector[] Raw candidates; shuffled in place.
---@return Vector[] points At most `MAX_POINTS` standing positions.
local function filterPoints(client, zone, candidates)
    local points = {}
    local mins, maxs = client:GetHull()

    table.Shuffle(candidates)

    for i = 1, #candidates do
        local trace = util.TraceHull({
            start = candidates[i] + SETTLE_HEIGHT,
            endpos = candidates[i] - SETTLE_HEIGHT,
            mins = mins,
            maxs = maxs,
            filter = client,
            mask = MASK_PLAYERSOLID
        })

        if ( trace.Hit and !trace.StartSolid ) then
            local owner = marauth.zone:GetAtPosition(trace.HitPos + STAND_CENTER)

            if ( owner and owner.id == zone.id ) then
                points[#points + 1] = trace.HitPos

                if ( #points >= MAX_POINTS ) then break end
            end
        end
    end

    return points
end

--- True when the character's role returns to its last zone, declared as `bReturnToLastZone` on the class or on the faction. The class is consulted first and its value wins outright, the same precedence as `bSelectSpawnOnRespawn`.
---@realm server
---@param character table Character to test.
---@return boolean bEligible
function marauth.lastZone:IsEligible(character)
    local class = character:GetClassTable()
    if ( istable(class) and class.bReturnToLastZone != nil ) then
        return class.bReturnToLastZone == true
    end

    local faction = character:GetFactionTable()

    return istable(faction) and faction.bReturnToLastZone == true
end

--- True unless the zone's Build Mode setting "Return here on rejoin" was turned off, stored as `data.lastZone.bReturn = false` and exposed on the logical zone as `zone.lastZone`.
---@realm server
---@param zone table Logical zone.
---@return boolean bAllowed
function marauth.lastZone:AllowsReturn(zone)
    return !istable(zone.lastZone) or zone.lastZone.bReturn != false
end

--- Resolves the zone a player is currently standing in, or nil when it should not be remembered: a dead or downed player, somewhere outside every zone, or a zone that refuses returns. Downed players are excluded because near-death state does not survive a reconnect, so they come back as a normal spawn.
---@realm server
---@param client Player Player to read.
---@return table|nil zone Logical zone.
function marauth.lastZone:GetCurrentZone(client)
    if ( !marauth.zone or !client:Alive() ) then return nil end
    if ( marauth.nearDeath and marauth.nearDeath:IsDown(client) ) then return nil end

    local zone = marauth.zone:GetAtPosition(client:WorldSpaceCenter())
    if ( !zone or !self:AllowsReturn(zone) ) then return nil end

    return zone
end

--- Writes the zone a player is standing in onto their character, replacing whatever was recorded before. Standing outside a zone, or dead, clears the record so an older zone is never offered. The character's next save persists it.
---@realm server
---@param client Player Player to read.
---@param character table|nil Their character.
function marauth.lastZone:Record(client, character)
    if ( !istable(character) or !istable(character.data) ) then return end

    local zone = self:GetCurrentZone(client)

    character.data[DATA_KEY] = zone and { map = game.GetMap(), id = zone.id } or nil
end

--- Records the zone a character is leaving the world in. A role that does not return to its last zone leaves the record alone, so the zone a character went on duty from is still on file when they come back to a role that does. Runs from hooks that fire ahead of the character's final save.
---@realm server
---@param client Player Player leaving the world.
---@param character table|nil Their character.
function marauth.lastZone:Remember(client, character)
    if ( !istable(character) or !self:IsEligible(character) ) then return end

    self:Record(client, character)
end

--- Records the zone a character is standing in as it goes on duty: its faction has just changed from one that returns to its last zone into a role that does not. That zone is what the character is offered when it comes back, whether by leaving the role or on its next load.
---@realm server
---@param character table Character whose faction changed.
---@param previousFaction table|nil Faction it left.
function marauth.lastZone:RememberDeparture(character, previousFaction)
    if ( !istable(previousFaction) or previousFaction.bReturnToLastZone != true or self:IsEligible(character) ) then return end

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    self:Record(client, character)
end

--- Returns random navmesh points inside a zone, preferring hiding spots and falling back to nav area ground when none are usable.
---@realm server
---@param client Player Player being placed.
---@param zone table Logical zone.
---@return Vector[] points Empty when the zone has no usable navmesh.
function marauth.lastZone:FindPoints(client, zone)
    local areas = collectAreas(zone)
    local points = filterPoints(client, zone, collectHidingSpots(areas))

    if ( points[1] != nil ) then return points end

    return filterPoints(client, zone, collectGroundPoints(areas))
end

--- Builds the spawn option for a loading character, or nil when there is nothing to return to: no navmesh on this map, an ineligible role, a record from another map, or a zone that has since been removed, disabled or set to refuse returns.
---@realm server
---@param client Player Player the character is loading on.
---@param character table Character being loaded.
---@return table|nil option `{ label, subtext, points }`, as `CollectLoadSpawnOptions` expects.
function marauth.lastZone:BuildOption(client, character)
    if ( !navmesh.IsLoaded() or !marauth.zone or !self:IsEligible(character) ) then return nil end

    local record = istable(character.data) and character.data[DATA_KEY] or nil
    if ( !istable(record) or record.map != game.GetMap() ) then return nil end

    local zone = marauth.zone.logical[record.id]
    if ( !zone or !zone.enabled or !self:AllowsReturn(zone) ) then return nil end

    local points = self:FindPoints(client, zone)
    if ( points[1] == nil ) then return nil end

    return {
        label = OPTION_LABEL,
        subtext = zone.name,
        points = points
    }
end
