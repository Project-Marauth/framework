--- Server side of beds: laying a player down, the slow recovery while they rest, and letting the bed go when they get up.
---@realm server

local BEDS = marauth.beds

--- Returns why a player cannot lie down on a bed right now, or nil when they can. Fires `CanPlayerRest(client, bed)` before the pose; return a string or false to refuse.
---@realm server
---@param client Player
---@param bed Entity
---@return string|nil reason
function BEDS:GetBlockReason(client, bed)
    if ( !IsValid(bed) or IsValid(bed:GetOccupant()) ) then return "@beds.block.occupied" end
    if ( marauth.posing:IsPosing(client) ) then return "@beds.block.standup" end

    local reason = marauth.posing:GetBlockReason(client)
    if ( reason ) then return reason end

    reason = hook.Run("CanPlayerRest", client, bed)
    if ( reason == false ) then return "@beds.block.refused" end
    if ( isstring(reason) ) then return reason end
end

--- Picks one of the lying animations the player's model has, at random so a ward of beds does not look stamped out.
---@realm server
---@param client Player
---@return table|nil variant
---@return table|nil candidate
function BEDS:PickPose(client)
    local POSING = marauth.posing
    local category = POSING:GetCategory(MARAUTH_BED_POSE_CATEGORY)
    local choices = {}

    for index = 1, #category.variants do
        local variant, candidate = POSING:Resolve(client, category.id, index)
        if ( variant ) then
            choices[#choices + 1] = { variant = variant, candidate = candidate }
        end
    end

    if ( #choices == 0 ) then return end

    local choice = choices[math.random(#choices)]

    return choice.variant, choice.candidate
end

--- Lays a player down on a bed. The bed is the pose's support, so editing or removing it stands them back up. Fires `OnPlayerRested(client, bed)` after they lie down.
---@realm server
---@param client Player
---@param bed Entity
---@return boolean bResting
function BEDS:Rest(client, bed)
    local reason = self:GetBlockReason(client, bed)
    if ( reason ) then
        client:Notify(reason, MARAUTH_TYPE_ALERT)
        return false
    end

    local variant, candidate = self:PickPose(client)
    if ( !variant ) then
        client:Notify("@beds.rest.nopose", MARAUTH_TYPE_ALERT)
        return false
    end

    self.resting[client] = bed
    bed:SetOccupant(client)
    marauth.posing:Hold(client, variant, candidate, bed:GetPos(), bed:GetAngles().y, bed)
    client:EmitSound(MARAUTH_BED_SOUND_ENTER, 60, math.random(96, 104), 0.6)
    client:Notify("@beds.rest.lying")

    hook.Run("OnPlayerRested", client, bed)

    return true
end

--- Frees whatever bed a player was on. Safe to call for a player who is not resting.
---@realm server
---@param client Player
function BEDS:Leave(client)
    local bed = self.resting[client]
    self.resting[client] = nil

    if ( IsValid(bed) and bed:GetOccupant() == client ) then
        bed:SetOccupant(NULL)
    end
end

--- Gives one player one tick of recovery: a very little health, and some sleep through the rest need. Fires `OnPlayerSleepTick(client, bed)`, which is where progression sleeps on practice.
---@realm server
---@param client Player
---@param bHealth boolean Whether this tick also restores health.
function BEDS:Recover(client, bHealth)
    local maxHealth = client:GetMaxHealth()
    if ( bHealth and client:Health() < maxHealth ) then
        client:SetHealth(math.min(client:Health() + MARAUTH_BED_HEALTH_PER_TICK, maxHealth))
    end

    local character = client:GetCharacter()
    if ( istable(character) ) then
        character:ModifyNeed(MARAUTH_NEED_ENERGY, MARAUTH_BED_REST_PER_TICK)
    end

    hook.Run("OnPlayerSleepTick", client, self.resting[client])
end

--- Runs one recovery pass over everyone lying down.
---@realm server
function BEDS:Tick()
    self.tickCount = ( self.tickCount or 0 ) + 1

    local bHealth = self.tickCount % MARAUTH_BED_HEALTH_EVERY_TICKS == 0

    for client, bed in pairs(self.resting) do
        if ( !IsValid(client) or !IsValid(bed) ) then
            self.resting[client] = nil
            continue
        end

        self:Recover(client, bHealth)
    end
end
