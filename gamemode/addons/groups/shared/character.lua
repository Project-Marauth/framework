--- Character-level group accessors. These read from the shared `marauth.groups` registry, which on the server holds every group and on the client holds the mirror of groups the local player can see. The active-group selection persists per-character in a stored syncvar.
---@realm shared

local CHARACTER = marauth.character.meta

--- Returns every group this character belongs to.
---@realm shared
---@return table groups Array of group records.
function CHARACTER:GetGroups()
    return marauth.groups:GetByCharID(self:GetID())
end

--- Whether this character belongs to a given group.
---@realm shared
---@param groupID number Group id.
---@return boolean
function CHARACTER:IsInGroup(groupID)
    local group = marauth.groups:Get(groupID)
    return istable(group) and group:IsMember(self:GetID())
end

--- Returns the persisted active-group id (0 when none selected).
---@realm shared
---@return number
function CHARACTER:GetActiveGroupID()
    return tonumber(self:GetStoredSyncVar("groupActiveID", 0)) or 0
end

--- Returns the active group record (the one whose identity this character displays), or nil.
---@realm shared
---@return table|nil
function CHARACTER:GetActiveGroup()
    return marauth.groups:Get(self:GetActiveGroupID())
end
