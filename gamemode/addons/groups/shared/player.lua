--- Player-level group accessors. The lightweight identity tag is a broadcast entity syncvar, so any client can read any player's active-group identity (name, color, emblem, role) cheaply for nameplates, scoreboards, etc. without holding the full group record.
---@realm shared

local PLAYER = marauth.player.meta

--- Returns this player's replicated active-group tag, or nil when they are in no group / have none active. Shape: { id, name, color = {r,g,b}, emblem, alignment, role }.
---@realm shared
---@return table|nil tag
function PLAYER:GetGroupTag()
    local tag = self:GetSyncVar("groupTag", false)
    return istable(tag) and tag or nil
end

--- Returns the Color from this player's group tag, or nil.
---@realm shared
---@return Color|nil
function PLAYER:GetGroupColor()
    local tag = self:GetGroupTag()
    if ( !tag or !istable(tag.color) ) then return nil end

    return Color(tag.color[1] or 255, tag.color[2] or 255, tag.color[3] or 255)
end

--- Returns this player's active group record on the server (or the local player's mirrored record on the client), or nil.
---@realm shared
---@return table|nil
function PLAYER:GetActiveGroup()
    local character = self:GetCharacter()
    if ( !istable(character) ) then return nil end

    return character:GetActiveGroup()
end

--- Returns every group this player's active character belongs to.
---@realm shared
---@return table groups Array of group records.
function PLAYER:GetGroups()
    local character = self:GetCharacter()
    if ( !istable(character) ) then return {} end

    return character:GetGroups()
end
