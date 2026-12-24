--- Server authority for pose placement: opening previews, validating confirmations, holding the pose, and putting the player back on their feet.
---@realm server

local POSING = marauth.posing
local VECTOR_UP = Vector(0, 0, 1)

--- Returns the server-only bookkeeping for a player's held pose.
---@param client Player
---@return table|nil
local function getRecord(client)
    local clientTable = client:GetTable()
    return clientTable.marauth and clientTable.marauth.posing
end

--- Stores or clears a player's held-pose bookkeeping.
---@param client Player
---@param record table|nil
local function setRecord(client, record)
    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.posing = record
end

--- Returns why a player cannot start or place a pose right now, or nil when they can.
---@realm server
---@param client Player
---@return string|nil reason
function POSING:GetBlockReason(client)
    if ( !IsValid(client) or !client:Alive() ) then return "@posing.reason.busy" end
    if ( !client:GetCharacter() ) then return "@posing.reason.busy" end
    if ( client:IsRagdolled() ) then return "@posing.reason.down" end
    if ( client:InVehicle() ) then return "@posing.reason.vehicle" end
    if ( client:ResolveForcedSequence() ) then return "@posing.reason.playing" end

    if ( getRecord(client) ) then return end
    if ( client:GetMoveType() != MOVETYPE_WALK ) then return "@posing.reason.busy" end
    if ( !client:OnGround() ) then return "@posing.reason.standing" end

    local reason = hook.Run("CanPlayerPose", client)
    if ( isstring(reason) ) then return reason end
end

--- Opens the placement preview for a category variant on the player's client.
---@realm server
---@param client Player
---@param categoryID string
---@param index? number
---@return string|nil error
function POSING:RequestPreview(client, categoryID, index)
    local reason = self:GetBlockReason(client)
    if ( reason ) then return reason end

    local variant, _, err = self:Resolve(client, categoryID, index)
    if ( !variant ) then return err end

    net.Start("marauth.posing.preview")
        net.WriteString(categoryID)
        net.WriteUInt(variant.index, 16)
    net.Send(client)
end

--- Validates a confirmed placement and puts the player into the pose. A rejection leaves the client's preview open so the player can correct it.
---@realm server
---@param client Player
---@param categoryID string
---@param index number
---@param contact Vector World point the seat touches.
---@param yaw number
---@return boolean bPlaced
---@return string|nil reason
function POSING:Place(client, categoryID, index, contact, yaw)
    local reason = self:GetBlockReason(client)
    if ( reason ) then return false, reason end

    if ( !isstring(categoryID) or !isnumber(index) or !self:IsFiniteVector(contact) or !isnumber(yaw) ) then
        return false, "@posing.reason.invalid"
    end

    local variant, candidate, err = self:Resolve(client, categoryID, index)
    if ( !variant ) then return false, err end

    yaw = math.NormalizeAngle(yaw)

    local bReachable, reachReason = self:CanReach(client, contact)
    if ( !bReachable ) then return false, reachReason end

    local bValid, validReason, support = self:Validate(candidate, contact, yaw, client)
    if ( !bValid ) then return false, validReason end

    if ( hook.Run("CanPlayerPlacePose", client, categoryID, variant.index, contact, yaw) == false ) then
        return false, "@posing.reason.busy"
    end

    local previous = getRecord(client)
    if ( previous ) then
        self:Release(client, { bKeepPosition = true, bSilent = true })
    end

    self:Hold(client, variant, candidate, contact, yaw, support, previous)

    return true
end

--- Moves the player onto a validated placement and starts holding the pose.
---@realm server
---@param client Player
---@param variant table
---@param candidate table
---@param contact Vector
---@param yaw number
---@param support Entity|nil
---@param previous table|nil Record of a pose this one replaces, whose return position is kept.
function POSING:Hold(client, variant, candidate, contact, yaw, support, previous)
    local source = self:GetPoseSource(client, candidate)
    local sequence = self:LookupPoseSequence(client, source, candidate.sequence)
    local entry = self:LookupPoseSequence(client, source, candidate.entry)
    local exit = self:LookupPoseSequence(client, source, candidate.exit)
    local weapon = client:GetActiveWeapon()

    local record = {
        category = variant.category,
        index = variant.index,
        candidate = candidate,
        yaw = yaw,
        origin = self:GetOrigin(candidate, contact, yaw),
        returnPosition = previous and previous.returnPosition or client:GetPos(),
        anchor = previous and previous.anchor or client:WorldSpaceCenter(),
        previousMoveType = previous and previous.previousMoveType or client:GetMoveType(),
        viewOffset = previous and previous.viewOffset or client:GetViewOffset(),
        viewOffsetDucked = previous and previous.viewOffsetDucked or client:GetViewOffsetDucked(),
        support = support,
        supportPosition = IsValid(support) and support:GetPos() or nil,
        weapon = IsValid(weapon) and weapon or nil,
        bWeaponHidden = IsValid(weapon) and !weapon:GetNoDraw(),
    }

    setRecord(client, record)
    self.active[client] = true

    client:SetWeaponRaised(false)

    if ( record.bWeaponHidden ) then
        weapon:SetNoDraw(true)
    end

    local viewOffset = self:GetViewOffset(candidate, yaw)
    client:SetMoveType(MOVETYPE_NONE)
    client:SetLocalVelocity(vector_origin)
    client:SetPos(record.origin)
    client:SetEyeAngles(Angle(0, yaw, 0))
    client:SetViewOffset(viewOffset)
    client:SetViewOffsetDucked(viewOffset)
    client:SetCurrentViewOffset(viewOffset)

    client:SetSyncVar("pose", {
        model = client:GetModel(),
        source = source,
        category = variant.category,
        sequence = sequence,
        entry = entry != -1 and entry or nil,
        entryDuration = entry != -1 and self:GetPoseDuration(client, source, entry) or nil,
        exit = exit != -1 and exit or nil,
        startedAt = CurTime(),
        yaw = yaw,
        look = candidate.look,
        anchor = record.anchor,
    })

    hook.Run("OnPlayerPosed", client, variant.category, variant.index)
end

--- Starts standing up: plays the pose's exit sequence when it has one, then releases. Safe to call when the player is not posing.
---@realm server
---@param client Player
function POSING:Stand(client)
    local record = getRecord(client)
    if ( !record or record.bStanding ) then return end

    local state = client:GetSyncVar("pose")
    if ( !istable(state) or !state.exit ) then
        self:Release(client)
        return
    end

    record.bStanding = true

    local standing = table.Copy(state)
    standing.exitStartedAt = CurTime()
    client:SetSyncVar("pose", standing)

    client:CreateTimer("posing.stand", math.max(self:GetPoseDuration(client, state.source, state.exit), 0.1), 1, function(target)
        POSING:Release(target)
    end)
end

--- Whether a player-sized hull fits at a standing position.
---@param client Player
---@param position Vector
---@return boolean
local function hullFits(client, position)
    local mins, maxs = client:GetHull()
    local trace = util.TraceHull({
        start = position + VECTOR_UP,
        endpos = position + VECTOR_UP,
        mins = mins,
        maxs = maxs,
        filter = client,
        mask = MASK_PLAYERSOLID,
    })

    return !trace.Hit
end

--- Finds the floor under a candidate standing spot.
---@param client Player
---@param position Vector
---@return Vector|nil floor
local function dropToFloor(client, position)
    local mins, maxs = client:GetHull()
    local trace = util.TraceHull({
        start = position + VECTOR_UP * 24,
        endpos = position - VECTOR_UP * 48,
        mins = mins,
        maxs = maxs,
        filter = client,
        mask = MASK_PLAYERSOLID,
    })

    if ( trace.StartSolid or !trace.Hit or trace.HitNormal.z < MARAUTH_POSING_MIN_SUPPORT_NORMAL ) then return end

    return trace.HitPos
end

--- Picks where a player stands after leaving a pose: the pose origin, then spots in front, beside and behind it, then wherever they stood before posing. A spot only counts when the player's body could pass to it from where they stood before posing, so legs that hang through bars never stand the player up on the far side. A `bReturnToStart` candidate tries the place they stood before posing first.
---@realm server
---@param client Player
---@param record table
---@return Vector
function POSING:FindStandPosition(client, record)
    if ( record.candidate.bReturnToStart and hullFits(client, record.returnPosition) ) then
        return record.returnPosition
    end

    local forward = Angle(0, record.yaw, 0):Forward()
    local right = Angle(0, record.yaw, 0):Right()
    local origin = record.origin
    local center = client:OBBCenter()
    local anchor = record.anchor or record.returnPosition + center
    local candidates = {
        origin,
        origin + forward * 16,
        origin + forward * 32,
        origin + right * 24,
        origin - right * 24,
        origin - forward * 24,
    }

    for i = 1, #candidates do
        local floor = dropToFloor(client, candidates[i])
        if ( floor and hullFits(client, floor) and self:CanPass(anchor, floor + center) ) then return floor end
    end

    return record.returnPosition
end

--- Ends a held pose and restores movement, view and weapon. Safe to call when the player is not posing.
---@realm server
---@param client Player
---@param options? table `bKeepPosition` leaves the player where they are and frozen, for a pose that is about to be replaced; `bSilent` skips the `OnPlayerUnposed` hook.
function POSING:Release(client, options)
    options = options or {}

    self.active[client] = nil
    if ( !IsValid(client) ) then return end

    local record = getRecord(client)
    client:RemoveTimer("posing.stand")
    client:SetSyncVar("pose", nil)
    if ( !record ) then return end

    setRecord(client, nil)

    if ( IsValid(record.weapon) and record.bWeaponHidden ) then
        record.weapon:SetNoDraw(false)
    end

    client:SetViewOffset(record.viewOffset)
    client:SetViewOffsetDucked(record.viewOffsetDucked)
    client:SetCurrentViewOffset(record.viewOffset)

    if ( !options.bKeepPosition and client:Alive() and !client:IsRagdolled() ) then
        client:SetPos(self:FindStandPosition(client, record))

        if ( client:GetMoveType() == MOVETYPE_NONE ) then
            client:SetMoveType(record.previousMoveType or MOVETYPE_WALK)
        end
    end

    if ( !options.bSilent ) then
        hook.Run("OnPlayerUnposed", client)
    end
end

--- Lets go of poses whose support was removed or moved, whose model changed, or whose player went down.
---@realm server
function POSING:CheckHeld()
    for client in pairs(self.active) do
        if ( !IsValid(client) ) then
            self.active[client] = nil
            continue
        end

        local record = getRecord(client)
        if ( !record ) then
            self.active[client] = nil
            continue
        end

        if ( !client:Alive() or client:IsRagdolled() or !self:GetState(client) ) then
            self:Release(client)
            continue
        end

        local support = record.support
        if ( record.supportPosition and ( !IsValid(support) or support:GetPos():DistToSqr(record.supportPosition) > MARAUTH_POSING_SUPPORT_TOLERANCE * MARAUTH_POSING_SUPPORT_TOLERANCE ) ) then
            self:Release(client)
        end
    end
end
