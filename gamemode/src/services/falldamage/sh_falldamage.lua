--- Fall damage curve, region registry and the per-player opt-outs. Shared so a schema can declare its regions from any `sh_` file and both realms agree on what a region covers.
---@realm shared

local regionOrder = 0

--- Returns true when `map` names the current map. Nil matches every map; a string or a list of strings matches case-insensitively.
---@param map string|table|nil
---@return boolean bMatches
local function MatchesMap(map)
    if ( map == nil ) then return true end

    local current = string.lower(game.GetMap())
    if ( isstring(map) ) then
        return string.lower(map) == current
    end

    for i = 1, #map do
        if ( string.lower(map[i]) == current ) then return true end
    end

    return false
end

--- Declares a box where fall damage is scaled. `scale` multiplies the damage of any landing inside it: 0 makes the region safe, 1 applies normal damage even where `MARAUTH_CONFIG_FALLDAMAGE_ENABLED` is off, and anything above 1 makes falls hurt more. Where regions or zones overlap, the highest `priority` wins outright. Re-registering an id replaces it.
---@realm shared
---@param id string Unique region identifier.
---@param data table `{ mins = Vector, maxs = Vector, scale? = number, priority? = number, map? = string|table }`.
---@return boolean bRegistered
function marauth.falldamage:RegisterRegion(id, data)
    if ( !isstring(id) or id == "" or !istable(data) ) then
        marauth.util:PrintWarning("[FallDamage] RegisterRegion needs an id and a data table.")
        return false
    end

    if ( !isvector(data.mins) or !isvector(data.maxs) ) then
        marauth.util:PrintWarning("[FallDamage] Region \"" .. id .. "\" needs mins and maxs vectors.")
        return false
    end

    local scale = tonumber(data.scale) or 1
    if ( scale < 0 ) then
        marauth.util:PrintWarning("[FallDamage] Region \"" .. id .. "\" has a negative scale.")
        return false
    end

    if ( data.map != nil and !isstring(data.map) and !istable(data.map) ) then
        marauth.util:PrintWarning("[FallDamage] Region \"" .. id .. "\" has an invalid map filter.")
        return false
    end

    local mins, maxs = Vector(data.mins), Vector(data.maxs)
    OrderVectors(mins, maxs)

    local existing = self.regions[id]
    if ( !existing ) then
        regionOrder = regionOrder + 1
    end

    self.regions[id] = {
        id = id,
        mins = mins,
        maxs = maxs,
        scale = scale,
        priority = tonumber(data.priority) or 0,
        map = data.map,
        order = existing and existing.order or regionOrder,
    }

    return true
end

--- Removes a region declared with `RegisterRegion`.
---@realm shared
---@param id string
function marauth.falldamage:RemoveRegion(id)
    self.regions[id] = nil
end

--- Returns a registered region, or nil.
---@realm shared
---@param id string
---@return table|nil region
function marauth.falldamage:GetRegion(id)
    return self.regions[id]
end

--- Returns every region on the current map containing `position`, highest priority first, ties in registration order.
---@realm shared
---@param position Vector
---@return table regions
function marauth.falldamage:GetRegionsAt(position)
    local result = {}
    if ( !isvector(position) ) then return result end

    for _, region in pairs(self.regions) do
        if ( MatchesMap(region.map) and position:WithinAABox(region.mins, region.maxs) ) then
            result[#result + 1] = region
        end
    end

    table.sort(result, function(a, b)
        if ( a.priority != b.priority ) then
            return a.priority > b.priority
        end

        return a.order < b.order
    end)

    return result
end

--- Returns the unscaled damage for landing at `speed`: nothing up to `MARAUTH_CONFIG_FALLDAMAGE_SAFE_SPEED`, then proportional to the impact energy above it, reaching `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE` at `MARAUTH_CONFIG_FALLDAMAGE_FATAL_SPEED`. Energy goes with speed squared, which is the height fallen, so every extra metre past the safe drop costs the same health and a long fall is far worse than a short one.
---@realm shared
---@param speed number Downward speed at impact, in units per second.
---@return number damage
function marauth.falldamage:GetDamageForSpeed(speed)
    local safe = MARAUTH_CONFIG_FALLDAMAGE_SAFE_SPEED
    local fatal = math.max(safe + 1, MARAUTH_CONFIG_FALLDAMAGE_FATAL_SPEED)

    speed = tonumber(speed) or 0
    if ( speed <= safe ) then return 0 end

    return ( speed * speed - safe * safe ) / ( fatal * fatal - safe * safe ) * MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE
end

--- Returns how severe a landing that dealt `damage` was, as a 0-1 fraction of `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`.
---@realm shared
---@param damage number
---@return number severity
function marauth.falldamage:GetSeverity(damage)
    return math.Clamp(( tonumber(damage) or 0 ) / math.max(1, MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE), 0, 1)
end

--- True when fall damage never applies to the player: no loaded character, or a class or faction that sets `bIgnoreFallDamage = true`. A class that declares the flag either way wins over its faction.
---@realm shared
---@param client Player
---@return boolean bIgnored
function marauth.falldamage:IsIgnored(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return true end

    local class = character:GetClassTable()
    if ( istable(class) and class.bIgnoreFallDamage != nil ) then
        return class.bIgnoreFallDamage == true
    end

    local faction = character:GetFactionTable()

    return istable(faction) and faction.bIgnoreFallDamage == true
end

--- Returns the replicated hobble `{ start, duration, speed }`, or nil when the player is not hobbled.
---@realm shared
---@param client Player
---@return table|nil hobble
function marauth.falldamage:GetHobble(client)
    local hobble = client:GetSyncVar(MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR)
    if ( !istable(hobble) ) then return nil end

    local duration = tonumber(hobble.duration) or 0
    local elapsed = CurTime() - ( tonumber(hobble.start) or 0 )
    if ( duration <= 0 or elapsed < 0 or elapsed >= duration ) then return nil end

    return hobble
end

--- True while the player is still hobbled by a hard landing.
---@realm shared
---@param client Player
---@return boolean bHobbled
function marauth.falldamage:IsHobbled(client)
    return self:GetHobble(client) != nil
end

--- Returns the fraction of normal movement speed a hobbled player keeps right now, easing from the hobble's starting speed back up to 1 as it wears off. 1 when not hobbled.
---@realm shared
---@param client Player
---@return number factor
function marauth.falldamage:GetHobbleFactor(client)
    local hobble = self:GetHobble(client)
    if ( !hobble ) then return 1 end

    local progress = ( CurTime() - hobble.start ) / hobble.duration

    return Lerp(math.ease.InQuad(progress), hobble.speed, 1)
end

--- Strips sprint and jump from a hobbled player's command. Run from `StartCommand` on both realms so the client predicts it.
---@realm shared
---@param client Player
---@param command CUserCmd
function marauth.falldamage:FilterCommand(client, command)
    if ( !self:IsHobbled(client) ) then return end

    command:RemoveKey(IN_SPEED)
    command:RemoveKey(IN_JUMP)
end

--- Caps a hobbled player's movement speed at their current hobble factor. Run from `SetupMove` on both realms so the client predicts it.
---@realm shared
---@param client Player
---@param moveData CMoveData
function marauth.falldamage:FilterMove(client, moveData)
    local factor = self:GetHobbleFactor(client)
    if ( factor >= 1 ) then return end

    moveData:SetMaxClientSpeed(moveData:GetMaxClientSpeed() * factor)
    moveData:SetMaxSpeed(moveData:GetMaxSpeed() * factor)
end

--- Whether `client` is hobbled, the only time the hobble filters do anything.
---@param client Player
---@return boolean bHobbled
local function IsHobbleGateOpen(client)
    return istable(client:GetSyncVar(MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR))
end

marauth.util:AddGatedHook("StartCommand", "marauth.falldamage.hobble", function(client, command)
    marauth.falldamage:FilterCommand(client, command)
end, IsHobbleGateOpen)

marauth.util:AddGatedHook("SetupMove", "marauth.falldamage.hobble", function(client, moveData)
    marauth.falldamage:FilterMove(client, moveData)
end, IsHobbleGateOpen)
