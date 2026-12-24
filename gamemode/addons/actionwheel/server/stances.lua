--- Server authority for weapon idle stances: validates each choice a client sends and keeps it on the character, so every character remembers its own stances.
---@realm server

local WHEEL = marauth.actionwheel

--- Shortest gap between two stance choices from one player.
local STANCE_INTERVAL = 0.2

--- Longest slot key accepted.
local MAX_SLOT_KEY_LENGTH = 96

--- Returns whether a value is a slot key of the form `<weapon class>.raised` or `<weapon class>.lowered`.
---@param slotKey any
---@return boolean
local function isStanceSlotKey(slotKey)
    if ( !isstring(slotKey) or #slotKey > MAX_SLOT_KEY_LENGTH ) then return false end

    return string.match(slotKey, "^[%w_%-]+%.raised$") != nil or string.match(slotKey, "^[%w_%-]+%.lowered$") != nil
end

--- Stores a player's stance choice for one slot on their current character. `value` is a registered stance id, or false for no stance. A new slot past `MARAUTH_ACTIONWHEEL_STANCE_MAX_SLOTS` is refused, and choices sent closer together than `STANCE_INTERVAL` are dropped.
---@realm server
---@param client Player
---@param slotKey string
---@param value string|boolean
---@return boolean bStored
function WHEEL:SetStanceChoice(client, slotKey, value)
    if ( !IsValid(client) ) then return false end
    if ( !isStanceSlotKey(slotKey) ) then return false end
    if ( value != false and ( !isstring(value) or !self.stances[value] ) ) then return false end

    local character = client:GetCharacter()
    if ( !character ) then return false end

    local clientTable = client:GetTable()
    local now = CurTime()
    if ( ( clientTable.marauthStanceSetAt or 0 ) + STANCE_INTERVAL > now ) then return false end

    clientTable.marauthStanceSetAt = now

    local slots = table.Copy(self:GetStanceSlots(client))
    if ( slots[slotKey] == nil and table.Count(slots) >= MARAUTH_ACTIONWHEEL_STANCE_MAX_SLOTS ) then return false end

    slots[slotKey] = value
    character:SetStoredSyncVar(MARAUTH_ACTIONWHEEL_STANCE_DATA, slots)

    return true
end

--- Switches weapon stances on or off for a player, across every character.
---@realm server
---@param client Player
---@param bEnabled boolean
function WHEEL:SetStancesEnabled(client, bEnabled)
    if ( !IsValid(client) ) then return end

    local bDisabled = bEnabled != true
    if ( self:AreStancesDisabled(client) == bDisabled ) then return end

    client:SetSyncVar(MARAUTH_ACTIONWHEEL_STANCE_DISABLED_SYNCVAR, bDisabled)
end
