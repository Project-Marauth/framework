local PLAYER = marauth.player.meta

--- Force this player to be considered inside a specific zone, bypassing volume tests until the override expires or is cleared.
---@realm server
---@param zoneID string A registered zone id.
---@param duration? number Seconds until expiry; nil means persistent.
function PLAYER:SetZoneOverride(zoneID, duration)
    if ( !isstring(zoneID) ) then return end

    if ( !marauth.zone:Get(zoneID) ) then
        marauth.util:PrintWarning("[ZONE] SetZoneOverride: unknown zone " .. zoneID)
        return
    end

    local state = marauth.zone:GetPlayerStateTable(self)
    if ( !state ) then return end

    state.overrideID    = zoneID
    state.overrideUntil = isnumber(duration) and duration > 0 and (CurTime() + duration) or nil

    local steam = self:SteamID64()
    timer.Remove("marauth.zone.override." .. steam)

    if ( state.overrideUntil ) then
        local client = self
        timer.Create("marauth.zone.override." .. steam, duration, 1, function()
            if ( IsValid(client) ) then marauth.zone:Resolve(client) end
        end)
    end

    marauth.zone:Resolve(self)
end

--- Clear any active zone override.
---@realm server
function PLAYER:ClearZoneOverride()
    local state = marauth.zone:GetPlayerStateTable(self)
    if ( !state ) then return end

    state.overrideID    = nil
    state.overrideUntil = nil

    timer.Remove("marauth.zone.override." .. self:SteamID64())
    marauth.zone:Resolve(self)
end

--- Return the player's active zone override id and expiry time, if any.
---@realm server
---@return string|nil overrideID Overriding zone id, or nil.
---@return number|nil overrideUntil CurTime expiry, or nil if persistent/unset.
function PLAYER:GetZoneOverride()
    local state = marauth.zone:GetPlayerStateTable(self)
    if ( !state ) then return nil, nil end

    return state.overrideID, state.overrideUntil
end

--- Pick a spawn point for this player from the given group, or any eligible group if no id is supplied.
---@realm server
---@param preferredGroupId? string Spawn group id to try first.
---@return Vector|nil pos
---@return Angle|nil ang
function PLAYER:GetSpawnPoint(preferredGroupId)
    if ( isstring(preferredGroupId) ) then
        local pos, ang = marauth.zone:PickSpawn(self, preferredGroupId)
        if ( pos ) then return pos, ang end
    end

    return marauth.zone:PickSpawnAny(self)
end
