--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    Attribution is required. Retain this notice and the accompanying PARALLAX-LICENSE.txt.
]]

local ZONE = marauth.zone
ZONE.clientTracking = ZONE.clientTracking or {
    physical = {},
    visible = {},
    dominant = nil,
    logicalDominant = nil,
    lastCheck = 0,
    hysteresis = { candidateID = nil, since = 0 },
}

local function LogicalSet(zones)
    local result = {}
    for i = 1, #zones do
        local logical = ZONE:GetLogical(zones[i])
        if ( logical ) then
            result[logical.id] = logical
        end
    end

    return result
end

local function DispatchMembership(client, previous, current, enterEvent, exitEvent)
    for id, zone in pairs(previous) do
        if ( !current[id] ) then
            hook.Run(exitEvent, client, zone)
        end
    end

    for id, zone in pairs(current) do
        if ( !previous[id] ) then
            hook.Run(enterEvent, client, zone)
        end
    end
end

--- Returns local Parallax memberships and predicted dominance without applying server gameplay effects.
---@return table
function ZONE:GetClientTracking()
    return self.clientTracking
end

--- Evaluates local membership and dominance at the configured Parallax client interval.
function ZONE:TickClientTracking()
    local client = LocalPlayer()
    if ( !IsValid(client) or !client:GetCharacter() ) then
        return
    end

    local state = self.clientTracking
    local now = CurTime()
    if ( now - state.lastCheck < self:GetTrackingSetting("client_interval") ) then
        return
    end

    local blend = self:BlendFor(client)
    DispatchMembership(client, LogicalSet(state.physical), LogicalSet(blend.physical), "OnZoneEntered", "OnZoneExited")
    DispatchMembership(client, LogicalSet(state.visible), LogicalSet(blend.visible), "OnZoneSeen", "OnZoneUnseen")
    state.physical = blend.physical
    state.visible = blend.visible
    state.lastCheck = now

    local oldDominant = state.dominant
    local oldLogical = state.logicalDominant
    local nextDominant = blend.dominant
    local bOldActive = oldDominant and self.stored[oldDominant.id] and self:IsActive(self.stored[oldDominant.id])
    if ( !nextDominant and bOldActive and self:GetTrackingSetting("use_last_dominant") ) then
        nextDominant = self.stored[oldDominant.id]
    end

    local nextLogical = self:GetLogical(nextDominant)
    local oldID = oldLogical and oldLogical.id or false
    local nextID = nextLogical and nextLogical.id or false
    if ( oldID == nextID ) then
        state.dominant = nextDominant
        state.logicalDominant = nextLogical
        state.hysteresis.candidateID = nil
        state.hysteresis.since = 0
        return
    end

    if ( state.hysteresis.candidateID != nextID ) then
        state.hysteresis.candidateID = nextID
        state.hysteresis.since = now
    end

    local priorityDifference = nextDominant and oldDominant and math.abs(nextDominant.priority - oldDominant.priority) or 0
    if ( bOldActive and now - state.hysteresis.since < self:GetTrackingSetting("hysteresis_time") and priorityDifference < self:GetTrackingSetting("hysteresis_margin") ) then
        return
    end

    state.dominant = nextDominant
    state.logicalDominant = nextLogical
    state.hysteresis.candidateID = nil
    state.hysteresis.since = 0
    hook.Run("OnZoneChanged", client, oldLogical, nextLogical)
end
