--- Yawning. The one part of being tired other people can see and hear, so it is the one part the server runs: the voice comes from the vocal system, everyone in sight sees the mouth open and the head tip back, and anyone close enough and sleepy enough may catch it.
---@realm server

local EXHAUSTION = marauth.exhaustion

--- Returns a player's yawn schedule, creating it the first time it is needed.
---@realm server
---@param client Player
---@return table schedule `next` is when the next yawn is due, `last` when the latest one started.
function EXHAUSTION:GetYawnSchedule(client)
    local schedule = self.yawn[client]
    if ( !schedule ) then
        schedule = { last = 0 }
        self.yawn[client] = schedule
    end

    return schedule
end

--- Rolls the seconds until a player's next yawn, closer together the more tired they are.
---@realm server
---@param fatigue number
---@return number seconds
function EXHAUSTION:RollYawnGap(fatigue)
    return Lerp(fatigue, MARAUTH_EXHAUSTION_YAWN_GAP_MAX, MARAUTH_EXHAUSTION_YAWN_GAP_MIN) * math.Rand(0.75, 1.25)
end

--- Whether a player is able to yawn right now. `CanPlayerYawn(client)` may return false to stop one.
---@realm server
---@param client Player
---@return boolean
function EXHAUSTION:CanYawn(client)
    if ( !client:Alive() or client:IsRagdolled() or client:IsSpeaking() or self.collapsing[client] ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP or marauth.builder:IsBuilding(client) ) then return false end
    if ( marauth.nearDeath:GetState(client) != MARAUTH_NEARDEATH_STATE_NONE ) then return false end

    local schedule = self:GetYawnSchedule(client)
    if ( CurTime() - schedule.last < MARAUTH_EXHAUSTION_YAWN_COOLDOWN ) then return false end

    return hook.Run("CanPlayerYawn", client) != false
end

--- Tips the head back for everyone watching, if the player's model has a way of doing it.
---@realm server
---@param client Player
function EXHAUSTION:PlayYawnGesture(client)
    local WHEEL = marauth.actionwheel
    local sequence = WHEEL:ResolveSequence(client, WHEEL.items.headup)

    if ( sequence ) then
        WHEEL:PlayGesture(client, sequence)
    end
end

--- Gives everyone close enough, in sight and sleepy enough a chance of catching a yawn a moment later. The cooldown is what keeps a crowd from passing one around forever.
---@realm server
---@param client Player The player who just yawned.
function EXHAUSTION:SpreadYawn(client)
    local origin = client:GetPos()
    local reach = MARAUTH_EXHAUSTION_CONTAGION_RADIUS ^ 2

    for _, other in player.Iterator() do
        if ( other == client or !marauth.util:IsValidPlayer(other) ) then continue end
        if ( other:GetPos():DistToSqr(origin) > reach or !other:IsLineOfSightClear(client) ) then continue end

        local character = other:GetCharacter()
        if ( !istable(character) or marauth.needs:IsIgnored(character) ) then continue end
        if ( marauth.needs:GetLevel(character, MARAUTH_NEED_ENERGY) > MARAUTH_EXHAUSTION_CONTAGION_LEVEL ) then continue end
        if ( !self:CanYawn(other) or math.random() > MARAUTH_EXHAUSTION_CONTAGION_CHANCE ) then continue end

        other:CreateTimer("exhaustion.yawn", math.Rand(1.5, 4), 1, function(target)
            if ( self:CanYawn(target) ) then self:Yawn(target, true) end
        end)
    end
end

--- Yawns. The voice comes through the vocal system, so a role can set its own or set `yawnSounds = false` and never yawn at all.
---@realm server
---@param client Player
---@param bCaught? boolean The yawn was caught from someone nearby, which reads differently in chat.
---@return boolean bYawned
function EXHAUSTION:Yawn(client, bCaught)
    if ( !marauth.sound:EmitVocal(client, MARAUTH_SOUND_VOCAL_YAWN) ) then return false end

    self:GetYawnSchedule(client).last = CurTime()
    self:Emote(client, bCaught and "caught" or "yawn")

    net.Start("marauth.exhaustion.yawn")
        net.WritePlayer(client)
    net.SendPVS(client:GetPos())

    self:PlayYawnGesture(client)
    self:SpreadYawn(client)

    return true
end

--- Yawns once a tired player's next yawn is due, then rolls the one after. A player who has stopped being tired forgets their schedule, so the first yawn of the next tired spell is not already overdue.
---@realm server
---@param client Player
function EXHAUSTION:UpdateYawn(client)
    local fatigue = self:GetFatigue(client)
    local schedule = self:GetYawnSchedule(client)

    if ( fatigue <= 0 ) then
        schedule.next = nil
        return
    end

    local now = CurTime()
    if ( !schedule.next ) then
        schedule.next = now + self:RollYawnGap(fatigue) * math.Rand(0.25, 1)
        return
    end

    if ( now < schedule.next or !self:CanYawn(client) ) then return end

    self:Yawn(client)
    schedule.next = now + self:RollYawnGap(fatigue)
end
