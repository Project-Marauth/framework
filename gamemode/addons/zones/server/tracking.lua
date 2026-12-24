--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    You may use, copy, modify, merge, publish, distribute, and sublicense this file
    under the terms of the LICENSE file included with this project.

    Attribution is required. If you use or modify this file, you must retain this notice.
]]

local ZONE = marauth.zone
ZONE.tracked = ZONE.tracked or {}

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

local function DispatchMembership(entity, previous, current, enterEvent, exitEvent)
    for id, zone in pairs(previous) do
        if ( !current[id] ) then
            hook.Run(exitEvent, entity, zone)
        end
    end

    for id, zone in pairs(current) do
        if ( !previous[id] ) then
            hook.Run(enterEvent, entity, zone)
        end
    end
end

--- Returns a player tracking state compatible with existing zone effect handlers.
---@param client Player
---@return table
function ZONE:GetPlayerStateTable(client)
    local key = client:SteamID64()
    self.playerState[key] = self.playerState[key] or {
        currentZoneID = nil,
        enteredAt = 0,
        lastStayAt = 0,
        hookState = {},
    }

    return self.playerState[key]
end

--- Starts physical and visibility tracking for an entity.
---@param entity Entity
function ZONE:TrackEntity(entity)
    if ( !IsValid(entity) ) then
        return
    end

    local id = entity:EntIndex()
    if ( self.tracked[id] and self.tracked[id].entity == entity ) then
        return
    end

    local playerState = entity:IsPlayer() and self.playerState[entity:SteamID64()] or nil
    local previousLogical = playerState and playerState.currentZoneID and self.logical[playerState.currentZoneID] or nil

    self.tracked[id] = {
        entity = entity,
        physical = {},
        visible = {},
        physicalSet = {},
        visibleSet = {},
        dominant = previousLogical and previousLogical.records[1] or nil,
        logicalDominant = previousLogical,
        lastCheck = 0,
        hysteresis = { candidateID = nil, since = 0 },
    }
end

--- Removes an entity from automatic evaluation.
---@param entity Entity
function ZONE:UntrackEntity(entity)
    if ( entity and entity.EntIndex ) then
        self.tracked[entity:EntIndex()] = nil
    end
end

--- Returns tracked memberships and the hysteresis-resolved dominant record.
---@param entity Entity
---@return table|nil
function ZONE:GetTracking(entity)
    return IsValid(entity) and self.tracked[entity:EntIndex()] or nil
end

--- Builds the effects in force for a player: every effect of the dominant zone, and for each effect it does not declare, that effect from the highest-priority other zone the player stands in. A small zone inside a larger one so keeps the larger one's ambience, restriction or radiation unless it sets its own.
---@param dominant table|nil Dominant logical zone.
---@param physical table|nil Zone records the player stands in, highest priority first.
---@return table effective Array of `{ key, id, decl, zone }`.
function ZONE:GetEffectiveEffects(dominant, physical)
    local effective, claimed, seen = {}, {}, {}

    local function Collect(zone, bDominant)
        if ( !zone or seen[zone.id] or zone.enabled == false ) then return end

        seen[zone.id] = true

        local declared, counts = {}, {}
        for _, decl in ipairs(zone.effects or {}) do
            local id = decl.id
            if ( !isstring(id) or !bDominant and claimed[id] ) then continue end

            declared[id] = true
            counts[id] = (counts[id] or 0) + 1
            effective[#effective + 1] = { key = id .. "#" .. counts[id], id = id, decl = decl, zone = zone }
        end

        for id in pairs(declared) do
            claimed[id] = true
        end
    end

    Collect(dominant, true)

    for _, record in ipairs(physical or {}) do
        Collect(self:GetLogical(record), false)
    end

    return effective
end

--- Whether two entries of the effects in force are the same declaration from the same zone.
---@param left table
---@param right table
---@return boolean
local function SameEffect(left, right)
    return left.zone.id == right.zone.id and (rawequal(left.decl, right.decl) or util.TableToJSON(left.decl) == util.TableToJSON(right.decl))
end

--- Brings a player's effects in force up to date: effects that ended or changed source run OnExit, then the `between` callback runs, then effects that began or changed source run OnEnter. A player with no record yet, as after a reload, is taken to have their committed zone's own effects running, which is what entering it started.
---@param client Player
---@param dominant table|nil Dominant logical zone.
---@param physical table|nil Zone records the player stands in.
---@param between? function Runs after the exits and before the entries.
function ZONE:ApplyEffectiveEffects(client, dominant, physical, between)
    local state = self:GetPlayerStateTable(client)
    local previous = state.effective
    if ( !previous ) then
        local committed = state.currentZoneID and self.logical[state.currentZoneID]
        previous = committed and self:GetEffectiveEffects(committed) or {}
    end
    local current = self:GetEffectiveEffects(dominant, physical)
    local previousByKey, currentByKey = {}, {}

    for _, entry in ipairs(previous) do
        previousByKey[entry.key] = entry
    end

    for _, entry in ipairs(current) do
        currentByKey[entry.key] = entry
    end

    for _, entry in ipairs(previous) do
        local replacement = currentByKey[entry.key]
        if ( !replacement or !SameEffect(entry, replacement) ) then
            self.effects:RunDeclaration("OnExit", client, entry.zone, entry.decl)
        end
    end

    state.effective = current

    if ( between ) then
        between()
    end

    for _, entry in ipairs(current) do
        local old = previousByKey[entry.key]
        if ( !old or !SameEffect(old, entry) ) then
            self.effects:RunDeclaration("OnEnter", client, entry.zone, entry.decl)
        end
    end
end

--- Whether the zones a player's effects come from changed since they were last applied: a different dominant zone, a different set of zones underfoot, or any of them rebuilt by an edit. Compares table identities only, so a player standing still costs no allocation.
---@param playerState table
---@param tracking table
---@return boolean bChanged
function ZONE:HaveEffectSourcesChanged(playerState, tracking)
    local sources = playerState.effectSources or {}
    local bChanged = !rawequal(sources[1], tracking.logicalDominant or false)
    local count = 1

    for _, record in ipairs(tracking.physical or {}) do
        count = count + 1
        bChanged = bChanged or !rawequal(sources[count], self:GetLogical(record) or false)
    end

    bChanged = bChanged or sources[count + 1] != nil
    if ( !bChanged ) then
        return false
    end

    sources = { tracking.logicalDominant or false }
    for _, record in ipairs(tracking.physical or {}) do
        sources[#sources + 1] = self:GetLogical(record) or false
    end

    playerState.effectSources = sources

    return true
end

--- Applies dominant-zone gameplay changes once per linked logical identity. Effects follow the effects in force, so one inherited from a larger zone does not restart when the dominant zone changes inside it.
---@param client Player
---@param oldZone table|nil
---@param newZone table|nil
function ZONE:CommitTransition(client, oldZone, newZone)
    local state = self:GetPlayerStateTable(client)
    local tracking = self:GetTracking(client)
    local physical = newZone and tracking and tracking.physical or nil

    self:ApplyEffectiveEffects(client, newZone, physical, function()
        if ( oldZone ) then
            hook.Run("OnZoneExit", client, oldZone)
        end

        state.currentZoneID = newZone and newZone.id or nil
        state.enteredAt = CurTime()
        state.hookState = {}
        state.lastStayAt = 0
        client:SetLocalSyncVar("zone.current", state.currentZoneID or "")
    end)

    if ( newZone ) then
        hook.Run("OnZoneEnter", client, newZone)
    end

    hook.Run("OnZoneChanged", client, oldZone, newZone)

    net.Start("marauth.zone.changed")
        net.WriteString(newZone and newZone.id or "")
        net.WriteString(oldZone and oldZone.id or "")
    net.Send(client)
end

--- Runs dominant-zone stay effects using the existing per-effect interval dispatcher.
---@param client Player
function ZONE:RunStay(client)
    local state = self:GetPlayerStateTable(client)
    local zone = state.currentZoneID and self.logical[state.currentZoneID] or nil
    if ( !zone or !zone.enabled ) then
        return
    end

    local now = CurTime()
    if ( now - state.lastStayAt < MARAUTH_ZONE_STAY_INTERVAL ) then
        return
    end

    state.lastStayAt = now

    for _, entry in ipairs(state.effective or {}) do
        self.effects:RunDeclaration("OnStay", client, entry.zone, entry.decl, now - state.enteredAt)
    end
end

--- Evaluates memberships and resolves dominance using Parallax time and priority hysteresis. Effects are only serialised and compared when the dominant zone's record was replaced, such as by a layout reload; the same record always carries the same effects, and comparing it with itself twenty times a second per player was most of what this allocated.
---@param entity Entity
---@param bImmediate? boolean
function ZONE:UpdateTracking(entity, bImmediate)
    local state = self:GetTracking(entity)
    if ( !state ) then
        return
    end

    local now = CurTime()
    local blend = self:BlendFor(entity)
    local physicalSet = LogicalSet(blend.physical)
    local visibleSet = LogicalSet(blend.visible)
    DispatchMembership(entity, state.physicalSet, physicalSet, "OnZoneEntered", "OnZoneExited")
    DispatchMembership(entity, state.visibleSet, visibleSet, "OnZoneSeen", "OnZoneUnseen")

    state.physical = blend.physical
    state.visible = blend.visible
    state.physicalSet = physicalSet
    state.visibleSet = visibleSet
    state.lastCheck = now

    local oldDominant = state.dominant
    local oldLogical = oldDominant and state.logicalDominant or nil
    local nextDominant = blend.dominant
    local playerState = entity:IsPlayer() and self:GetPlayerStateTable(entity) or nil

    if ( playerState and playerState.overrideID ) then
        if ( playerState.overrideUntil and playerState.overrideUntil <= now ) then
            playerState.overrideID = nil
            playerState.overrideUntil = nil
        else
            local override = self:Get(playerState.overrideID)
            if ( override and override.records ) then
                override = override.records[1]
            end

            if ( override and self:IsActive(override) ) then
                nextDominant = override
            end
        end
    end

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

        if ( playerState and oldLogical and !rawequal(oldLogical, nextLogical) and util.TableToJSON(oldLogical.effects or {}) != util.TableToJSON(nextLogical.effects or {}) ) then
            self:CommitTransition(entity, oldLogical, nextLogical)
        end
    else
        local hysteresis = state.hysteresis
        if ( hysteresis.candidateID != nextID ) then
            hysteresis.candidateID = nextID
            hysteresis.since = now
        end

        local priorityDifference = nextDominant and oldDominant and math.abs(nextDominant.priority - oldDominant.priority) or 0
        local bSwitch = bImmediate or !bOldActive or now - hysteresis.since >= self:GetTrackingSetting("hysteresis_time") or priorityDifference >= self:GetTrackingSetting("hysteresis_margin")

        if ( bSwitch ) then
            state.dominant = nextDominant
            state.logicalDominant = nextLogical
            hysteresis.candidateID = nil
            hysteresis.since = 0

            if ( playerState ) then
                self:CommitTransition(entity, oldLogical, nextLogical)
            else
                hook.Run("OnZoneChanged", entity, oldLogical, nextLogical)
            end
        end
    end

    if ( playerState ) then
        if ( self:HaveEffectSourcesChanged(playerState, state) ) then
            self:ApplyEffectiveEffects(entity, playerState.currentZoneID and state.logicalDominant or nil, playerState.currentZoneID and state.physical or nil)
        end

        self:RunStay(entity)
    end
end

--- Applies the Parallax tracking interval to all tracked entities.
function ZONE:TickTracking()
    local now = CurTime()
    local interval = self:GetTrackingSetting("server_interval")

    for id, state in pairs(self.tracked) do
        if ( now - state.lastCheck < interval ) then continue end

        local entity = state.entity

        if ( !IsValid(entity) ) then
            self.tracked[id] = nil
        elseif ( !entity:IsPlayer() or entity:Alive() and entity:GetCharacter() ) then
            self:UpdateTracking(entity)
        end
    end
end

--- Reconciles a player immediately after teleports, spawning, or override changes.
---@param client Player
function ZONE:RefreshPlayer(client)
    if ( !IsValid(client) ) then
        return
    end

    self:TrackEntity(client)
    self:UpdateTracking(client, true)
end

--- Re-evaluates an override without forcing a position scan elsewhere.
---@param client Player
function ZONE:Resolve(client)
    self:RefreshPlayer(client)
end

--- Clears gameplay effects and membership events when a player leaves active play.
---@param client Player
function ZONE:ClearPlayerState(client)
    if ( !IsValid(client) ) then
        return
    end

    local tracking = self:GetTracking(client)
    if ( tracking ) then
        DispatchMembership(client, tracking.physicalSet, {}, "OnZoneEntered", "OnZoneExited")
        DispatchMembership(client, tracking.visibleSet, {}, "OnZoneSeen", "OnZoneUnseen")

        if ( tracking.logicalDominant ) then
            self:CommitTransition(client, tracking.logicalDominant, nil)
        end
    end

    client:SetLocalSyncVar("zone.current", "")
    self.playerState[client:SteamID64()] = nil
    self:UntrackEntity(client)
end
