--- Player accessors for cosmetic parts. Reads are shared and answer off the replicated set, so a HUD or a panel can ask what somebody is wearing without a realm check; the mutators exist on the server only, because what a player wears is not theirs to decide.
---@realm shared

local PLAYER = marauth.player.meta

--- Returns the ids of every part this player wears, as a `{ partID = true }` map.
---@realm shared
---@return table set
function PLAYER:GetPacParts()
    if ( SERVER ) then return marauth.pac:GetParts(self) end

    local set = self:GetSyncVar(MARAUTH_PAC_SYNCVAR_PARTS, nil)

    return istable(set) and set or {}
end

--- Whether this player currently wears `partID`.
---@realm shared
---@param partID string Registered part id.
---@return boolean
function PLAYER:HasPacPart(partID)
    if ( !isstring(partID) ) then return false end

    return self:GetPacParts()[partID] == true
end

if ( !SERVER ) then return end

--- Attaches a registered part to this player.
---@realm server
---@param partID string Registered part id.
---@param sourceTag? string A `MARAUTH_PAC_SOURCE_*` tag; defaults to MANUAL.
---@return boolean ok
---@return string|nil failureCode
function PLAYER:AttachPacPart(partID, sourceTag)
    return marauth.pac:Attach(self, partID, sourceTag)
end

--- Detaches a part from this player.
---@realm server
---@param partID string Registered part id.
---@return boolean ok
---@return string|nil failureCode
function PLAYER:DetachPacPart(partID)
    return marauth.pac:Detach(self, partID)
end
