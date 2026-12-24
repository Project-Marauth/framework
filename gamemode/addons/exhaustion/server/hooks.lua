local ADDON = ADDON
local EXHAUSTION = marauth.exhaustion

--- Drives the exhaustion check.
---@realm server
function ADDON:Think()
    local now = CurTime()
    if ( ( self.nextCheck or 0 ) > now ) then return end

    self.nextCheck = now + MARAUTH_EXHAUSTION_CHECK_INTERVAL
    EXHAUSTION:Check()
end

---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    EXHAUSTION:Forget(client)
end

--- Lets everyone nearby read a character coming round after a blackout.
---@realm server
---@param client Player
---@param reason string
function ADDON:OnPlayerRagdollRestored(client, reason)
    if ( reason == MARAUTH_EXHAUSTION_RAGDOLL_REASON and client:Alive() ) then
        EXHAUSTION:Emote(client, "wake")
    end
end
