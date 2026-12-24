include("shared.lua")

-- Pitch at which a carried entity is set down, plus the shallower angle the player must return to before another drop can fire.
local RESET_PITCH = -20
local RESET_PITCH_RELEASE = -15
local RESET_COOLDOWN = 2

--- Sends a single drop request when the owner first looks far enough up, instead of one per tick for as long as they hold the angle. Gated on the networked carry target so the message is never sent by a player who is simply looking at the ceiling.
---@realm client
function SWEP:CheckYaw()
    if ( !self:IsCarrying() ) then
        self.bYawReset = false

        return
    end

    local client = self:GetOwner()
    if ( !IsValid(client) ) then return end

    local playerPitch = client:EyeAngles().p
    if ( playerPitch > RESET_PITCH_RELEASE ) then
        self.bYawReset = false

        return
    end

    if ( playerPitch >= RESET_PITCH ) then return end
    if ( self.bYawReset ) then return end

    local curTime = CurTime()
    if ( ( self.nextYawReset or 0 ) > curTime ) then return end

    self.bYawReset = true
    self.nextYawReset = curTime + RESET_COOLDOWN

    net.Start("marauth.hands.reset")
    net.SendToServer()
end

--- Syncs the raise state and checks the drop gesture once per drawn frame. The engine calls this for every predicted command, a dozen times a frame at a low frame rate, and both calls only compare state that prediction never rolls back.
---@realm client
function SWEP:Think()
    if ( !IsFirstTimePredicted() ) then return end

    local frame = FrameNumber()
    if ( self.lastThinkFrame == frame ) then return end

    self.lastThinkFrame = frame

    self:UpdateRaiseState()
    self:CheckYaw()
end
