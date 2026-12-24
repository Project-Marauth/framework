local PLAYER = marauth.player.meta

--- Currently-occupied zone table, or nil. On the client this answers for the local player only.
---@realm shared
---@return table|nil
function PLAYER:GetZone()
    return marauth.zone:GetPlayerZone(self)
end

--- Currently-occupied zone id, or "" if none. On the client this answers for the local player only.
---@realm shared
---@return string
function PLAYER:GetZoneID()
    return marauth.zone:GetPlayerZoneID(self)
end

--- Test whether the player is in a specific zone or any descendant of it.
---@realm shared
---@param id string Zone id.
---@return boolean
function PLAYER:InZone(id)
    return marauth.zone:PlayerInZone(self, id)
end

--- Seconds since the current zone entry. 0 if not in a zone.
---@realm shared
---@return number
function PLAYER:GetZoneTime()
    if ( !marauth.zone.playerState ) then return 0 end

    local state = marauth.zone.playerState[self:SteamID64()]
    if ( !state or !state.enteredAt or state.enteredAt == 0 ) then return 0 end

    return CurTime() - state.enteredAt
end
