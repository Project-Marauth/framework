--- Server side of exhaustion: finding who has run out of rest and putting them on the floor.
---@realm server

local EXHAUSTION = marauth.exhaustion

--- Whether a player should pass out right now. Someone already lying in a bed is recovering, and staff in noclip or Build Mode are working, so both are left alone until they stop. `CanPlayerPassOut(client)` may return false to spare anyone else.
---@realm server
---@param client Player
---@return boolean
function EXHAUSTION:ShouldPassOut(client)
    local character = client:GetCharacter()
    if ( !istable(character) or !client:Alive() or client:IsRagdolled() or client:InVehicle() ) then return false end
    if ( marauth.needs:IsIgnored(character) ) then return false end
    if ( marauth.needs:GetLevel(character, MARAUTH_NEED_ENERGY) > MARAUTH_EXHAUSTION_THRESHOLD ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP or marauth.builder:IsBuilding(client) or marauth.beds.resting[client] ) then return false end

    return hook.Run("CanPlayerPassOut", client) != false
end

--- Knocks a player out and gives them their rest back at once, so a disconnect or death during the blackout cannot leave them to collapse again straight away. Any held pose ends first, since the ragdoll would otherwise restore its frozen movement on waking.
---@realm server
---@param client Player
---@return boolean bPassedOut
function EXHAUSTION:PassOut(client)
    marauth.posing:Release(client)

    local body = client:SetRagdolled(true, {
        reason = MARAUTH_EXHAUSTION_RAGDOLL_REASON,
        duration = MARAUTH_EXHAUSTION_DURATION,
    })

    if ( !IsValid(body) ) then return false end

    client:GetCharacter():SetNeed(MARAUTH_NEED_ENERGY, MARAUTH_EXHAUSTION_RECOVERED_LEVEL)
    client:Notify("@exhaustion.reason.passout", MARAUTH_TYPE_ALERT)
    self:Emote(client, "faint")
    hook.Run("OnPlayerPassedOut", client)

    return true
end

--- Starts the last few seconds before a player drops: their client plays the collapse, a final heavy breath carries to anyone nearby, and the body falls when the time is up. The check is made again at the end, so a player who sits in a vehicle, dies, or is handed a coffee in that window stays up and their client is told to let go.
---@realm server
---@param client Player
function EXHAUSTION:Collapse(client)
    self.collapsing[client] = true

    client:EmitSound("marauth/exhaustion/breath_03.ogg", 62, 88, 0.9)

    net.Start("marauth.exhaustion.collapse")
    net.Send(client)

    self:Emote(client, "collapse")

    client:CreateTimer("exhaustion.collapse", MARAUTH_EXHAUSTION_COLLAPSE_TIME, 1, function(target)
        self.collapsing[target] = nil

        if ( !self:ShouldPassOut(target) or !self:PassOut(target) ) then
            net.Start("marauth.exhaustion.recovered")
            net.Send(target)

            if ( target:Alive() ) then self:Emote(target, "steady") end
        end
    end)
end

--- Runs one pass over every player. Polling rather than `OnNeedChanged`, because a character who logs in already at the bottom of the meter never changes level.
---@realm server
function EXHAUSTION:Check()
    for _, client in player.Iterator() do
        if ( !marauth.util:IsValidPlayer(client) or self.collapsing[client] ) then continue end

        if ( self:ShouldPassOut(client) ) then
            self:Collapse(client)
        else
            self:UpdateYawn(client)
        end
    end
end

--- Forgets a player who has left.
---@realm server
---@param client Player
function EXHAUSTION:Forget(client)
    self.collapsing[client] = nil
    self.yawn[client] = nil
    self.lastEmote[client] = nil
    self.lastNod[client] = nil
end
