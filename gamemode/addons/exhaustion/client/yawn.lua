--- Other people's yawns: an open mouth and closing eyes on anyone in view, played on their face from the moment the server says they started. The base gamemode writes the jaw for every player every frame, so `ShouldMoveMouth` stands it aside while a yawn runs.
---@realm client

local EXHAUSTION = marauth.exhaustion

-- Face flexes of the yawn at its widest. A model without one of them simply does not move that part.
local YAWN_FLEXES = {
    jaw_drop = 1,
    left_part = 0.8,
    right_part = 0.8,
    left_mouth_drop = 0.6,
    right_mouth_drop = 0.6,
    left_lid_closer = 0.7,
    right_lid_closer = 0.7,
}

-- How wide the mouth is over the course of the yawn, as `{ time, openness }`. Follows the recordings: a held breath in, then the voice from about a second and a half.
local YAWN_SHAPE = {
    { 0, 0 },
    { 0.6, 0.25 },
    { 1.5, 0.55 },
    { 2.0, 1 },
    { 2.8, 0.9 },
    { 3.5, 0 },
}

--- Reads the mouth's openness at a moment in the yawn.
---@realm client
---@param elapsed number
---@return number openness
function EXHAUSTION:GetYawnOpenness(elapsed)
    for i = 2, #YAWN_SHAPE do
        local key = YAWN_SHAPE[i]
        if ( elapsed < key[1] ) then
            local previous = YAWN_SHAPE[i - 1]
            local fraction = ( elapsed - previous[1] ) / ( key[1] - previous[1] )

            return Lerp(math.ease.InOutSine(fraction), previous[2], key[2])
        end
    end

    return 0
end

--- Notes that a player has started yawning, and runs it from the inside if that player is the local one.
---@realm client
---@param client Player
function EXHAUSTION:OnYawn(client)
    self.yawning[client] = RealTime()

    if ( client == marauth.client ) then
        self:Play("yawn")
    end
end

--- Shapes every yawning player's face for this frame, and lets go of them once the yawn is over.
---@realm client
function EXHAUSTION:ApplyYawns()
    local now = RealTime()

    for client, started in pairs(self.yawning) do
        if ( !IsValid(client) or now - started >= MARAUTH_EXHAUSTION_YAWN_TIME ) then
            self.yawning[client] = nil
            continue
        end

        local openness = self:GetYawnOpenness(now - started)

        for name, weight in pairs(YAWN_FLEXES) do
            local flex = client:GetFlexIDByName(name)
            if ( flex ) then client:SetFlexWeight(flex, weight * openness) end
        end
    end
end
