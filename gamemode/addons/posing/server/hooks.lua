local ADDON = ADDON
local POSING = marauth.posing

--- Stands a posing player up when they press jump.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( key != IN_JUMP ) then return end

    POSING:Stand(client)
end

--- Watches held poses for removed or moved supports, model changes and knockdowns.
---@realm server
function ADDON:Think()
    local now = CurTime()
    if ( ( self.nextSupportCheck or 0 ) > now ) then return end

    self.nextSupportCheck = now + MARAUTH_POSING_SUPPORT_INTERVAL
    POSING:CheckHeld()
end

---@realm server
---@param client Player
function ADDON:PlayerDeath(client)
    POSING:Release(client)
end

---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    POSING.active[client] = nil
end

---@realm server
---@param client Player
function ADDON:OnCharacterLoadout(client)
    POSING:Release(client)
end

--- Lets noclip break a pose instead of being refused by it. The player is stood up first, so a refused toggle still leaves them free to move.
---@realm server
---@param client Player
function ADDON:PlayerNoClip(client)
    POSING:Release(client)
end

--- Lets go of a pose when staff pick the player up. The physgun owns position and movetype from here, and restores walking on drop.
---@realm server
---@param holder Player
---@param target Player
function ADDON:OnPhysgunPlayerPickup(holder, target)
    POSING:Release(target, { bKeepPosition = true })
end

---@realm server
---@param client Player
---@return boolean|nil bAllowed
function ADDON:CanPlayerEnterVehicle(client)
    if ( POSING:IsPosing(client) ) then return false end
end
