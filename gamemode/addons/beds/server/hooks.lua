local ADDON = ADDON
local BEDS = marauth.beds

--- Lays a player down when they press Use while aiming at a free bed.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( key != IN_USE ) then return end

    local bed = BEDS:GetAimedBed(client)
    if ( bed ) then
        BEDS:Rest(client, bed)
    end
end

--- Drives the recovery tick while anyone is resting. The clock only starts once someone lies down, so getting straight back up earns nothing.
---@realm server
function ADDON:Think()
    if ( !next(BEDS.resting) ) then
        self.nextTick = nil
        return
    end

    local now = CurTime()
    if ( !self.nextTick ) then
        self.nextTick = now + MARAUTH_BED_TICK_INTERVAL
        return
    end

    if ( self.nextTick > now ) then return end

    self.nextTick = now + MARAUTH_BED_TICK_INTERVAL
    BEDS:Tick()
end

--- Frees the bed when the pose ends for any reason: standing up, death, the bed being edited.
---@realm server
---@param client Player
function ADDON:OnPlayerUnposed(client)
    if ( BEDS.resting[client] and client:Alive() ) then
        client:EmitSound(MARAUTH_BED_SOUNDS_EXIT[math.random(#MARAUTH_BED_SOUNDS_EXIT)], 60, math.random(96, 104), 0.6)
    end

    BEDS:Leave(client)
end

--- Frees the bed when a resting player swaps straight into another pose, which ends the first without `OnPlayerUnposed`.
---@realm server
---@param client Player
---@param categoryID string
function ADDON:OnPlayerPosed(client, categoryID)
    if ( categoryID != MARAUTH_BED_POSE_CATEGORY ) then
        BEDS:Leave(client)
    end
end

---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    BEDS:Leave(client)
end

--- Places a new bed flat, since a resting body only turns around its vertical axis.
---@realm server
---@param record table
function ADDON:MarauthBuilderInitializeRecord(record)
    if ( record.class != "marauth_bed" ) then return end

    record.ang = Angle(0, record.ang and record.ang.y or 0, 0)
end

--- Gives the editor the authored values its hitbox and preview body are drawn from.
---@realm server
---@param record table
---@param projection table
function ADDON:MarauthBuilderProjectRecord(record, projection)
    if ( record.class != "marauth_bed" ) then return end

    local values = record.dupe and record.dupe.DT or {}
    projection.dupe = {
        DT = {
            HitboxMins = values.HitboxMins,
            HitboxMaxs = values.HitboxMaxs,
            Preview = values.Preview,
        },
    }
end
