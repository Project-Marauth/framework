--- Zone effect that flags players whose faction is not in the zone's allowed list as restricted. A zone with no allowed factions admits nobody.

--- Whether an allowed-list entry names the faction at `factionIndex`. Build Mode stores faction ids, older data may hold indices, so both resolve through the registry.
---@realm shared
---@param entry string|number Faction id or index from the zone's allowed list.
---@param factionIndex number The character's faction index.
---@return boolean
local function IsAllowedFaction(entry, factionIndex)
    local faction = isnumber(entry) and marauth.faction:GetByIndex(entry) or marauth.faction:Get(entry)

    return istable(faction) and faction.index == factionIndex
end

--- Whether a player's character may be in a zone. The allowed list comes from the effect's parameters, or from the zone's `data.restricted.factions` where Build Mode keeps it.
---@realm server
---@param client Player Player inside the zone.
---@param zone table Zone definition.
---@param params table Effect parameters.
---@return boolean|nil bAllowed Nil when the player has no character, and so is neither.
local function IsAllowed(client, zone, params)
    local char = client.GetCharacter and client:GetCharacter() or nil
    if ( !char ) then return nil end

    local factions = params.factions
    if ( !istable(factions) and istable(zone.data) and istable(zone.data.restricted) ) then
        factions = zone.data.restricted.factions
    end

    local fac = char.GetFaction and char:GetFaction() or nil
    for _, entry in ipairs(istable(factions) and factions or {}) do
        if ( IsAllowedFaction(entry, fac) ) then return true end
    end

    return false
end

--- Sets the player's restricted flag from their current faction, running `OnZoneRestrictedEntry` when it turns on.
---@realm server
---@param client Player Player inside the zone.
---@param zone table Zone definition.
---@param params table Effect parameters.
local function Evaluate(client, zone, params)
    local bAllowed = IsAllowed(client, zone, params)
    if ( bAllowed == nil ) then return end

    local bRestricted = !bAllowed
    if ( client:GetSyncVar("zone.restricted", false) == bRestricted ) then return end

    client:SetSyncVar("zone.restricted", bRestricted)

    if ( bRestricted ) then
        hook.Run("OnZoneRestrictedEntry", client, zone)
    end
end

marauth.zone.effects:Register("restricted", {
    interval = 1,

    --- Marks the player restricted on entry when their faction is not in the allowed list.
    ---@realm server
    ---@param client Player Player entering the zone.
    ---@param zone table Zone definition the player entered.
    ---@param params table Effect parameters; an optional `factions` table of allowed faction identifiers.
    OnEnter = function(client, zone, params)
        if ( !SERVER ) then return end

        Evaluate(client, zone, params)
    end,

    --- Checks again every second, so a player who changes character or faction inside the zone is flagged or cleared without leaving it.
    ---@realm server
    ---@param client Player Player inside the zone.
    ---@param zone table Zone definition.
    ---@param params table Effect parameters.
    OnStay = function(client, zone, params)
        if ( !SERVER ) then return end

        Evaluate(client, zone, params)
    end,

    --- Clears the player's restricted flag on zone exit.
    ---@realm server
    ---@param client Player Player leaving the zone.
    ---@param zone table Zone definition the player left.
    ---@param params table Effect parameters.
    OnExit = function(client, zone, params)
        if ( !SERVER ) then return end

        client:SetSyncVar("zone.restricted", false)
    end,
})
