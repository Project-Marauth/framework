--- Server authority for wheel actions: validates the request, plays gestures for every nearby client, and runs emotes through the forced-sequence lifecycle.
---@realm server

local WHEEL = marauth.actionwheel

--- Returns the server-only action state stored on a player.
---@param client Player
---@return table
local function getState(client)
    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.actionwheel = clientTable.marauth.actionwheel or {}

    return clientTable.marauth.actionwheel
end

--- Returns why a player cannot act right now, or nil when they can.
---@realm server
---@param client Player
---@return string|nil reason
function WHEEL:GetBlockReason(client)
    if ( !IsValid(client) or !client:Alive() or !client:GetCharacter() ) then return "@actionwheel.reason.blocked" end
    if ( client:IsRagdolled() ) then return "@actionwheel.reason.down" end
    if ( client:InVehicle() ) then return "@actionwheel.reason.vehicle" end
end

--- Plays an action by id, dispatching on its kind. Pose ids (`pose.<category>.<index>`) open the posing placement preview.
---@realm server
---@param client Player
---@param id string
---@return string|nil error
function WHEEL:Play(client, id)
    if ( !isstring(id) or #id > 64 ) then return end

    local reason = self:GetBlockReason(client)
    if ( reason ) then return reason end

    local poseCategory, poseIndex = string.match(id, "^pose%.([%w_]+)%.(%d+)$")
    if ( poseCategory ) then
        if ( !marauth.posing ) then return "@actionwheel.reason.missing" end

        return marauth.posing:RequestPreview(client, poseCategory, tonumber(poseIndex))
    end

    local item = self.items[string.lower(id)]
    if ( !item ) then return "@actionwheel.reason.missing" end
    if ( hook.Run("CanPlayerSeeAction", client, item) == false ) then return "@actionwheel.reason.refused" end

    local sequence = self:ResolveSequence(client, item)
    if ( !sequence ) then return "@actionwheel.reason.model" end

    if ( hook.Run("CanPlayerPlayAction", client, item) == false ) then return "@actionwheel.reason.blocked" end

    if ( item.kind == MARAUTH_ACTIONWHEEL_KIND_EMOTE ) then
        return self:PlayEmote(client, item, sequence)
    end

    return self:PlayGesture(client, sequence)
end

--- Plays a gesture layer on a player for everyone who can see them. Gestures leave movement alone, so they work while walking, sitting or holding a pose.
---@realm server
---@param client Player
---@param sequence string Sequence name on the player's model.
---@return string|nil error
function WHEEL:PlayGesture(client, sequence)
    local sequenceID = client:LookupSequence(sequence)
    if ( sequenceID == -1 ) then return "@actionwheel.reason.model" end

    local state = getState(client)
    local now = CurTime()
    if ( ( state.gestureUntil or 0 ) > now ) then return end

    state.gestureUntil = now + math.max(client:SequenceDuration(sequenceID) * 0.5, MARAUTH_ACTIONWHEEL_GESTURE_COOLDOWN)

    self:ApplyGesture(client, sequence)

    net.Start("marauth.actionwheel.gesture")
        net.WritePlayer(client)
        net.WriteString(sequence)
    net.SendPVS(client:GetPos())

    hook.Run("OnPlayerGesture", client, sequence)
end

--- Plays a full-body emote. Looping emotes are held until the player moves or jumps; one-shot emotes end when the sequence does. A wheel emote already playing is ended first: `ForceSequence` refuses a frozen player, so starting over a running emote would otherwise fail and leave the running one untracked, with nothing left to stop it until it times out.
---@realm server
---@param client Player
---@param item table
---@param sequence string
---@return string|nil error
function WHEEL:PlayEmote(client, item, sequence)
    if ( marauth.posing and marauth.posing:IsPosing(client) ) then return "@actionwheel.reason.standup" end

    local state = getState(client)
    local duration = item.bLoop and MARAUTH_ACTIONWHEEL_LOOP_DURATION or nil

    if ( state.emote ) then
        self:StopEmote(client)
    end

    local token = {}
    local played = client:ForceSequence(sequence, function(target)
        local current = getState(target)
        if ( current.emote == token ) then
            current.emote = nil
        end
    end, duration)

    if ( played <= 0 ) then return "@actionwheel.reason.blocked" end

    state.emote = token
    hook.Run("OnPlayerEmote", client, item.id)
end

--- Ends the wheel emote a player is playing, leaving sequences forced by anything else alone.
---@realm server
---@param client Player
function WHEEL:StopEmote(client)
    local state = getState(client)
    if ( !state.emote ) then return end

    state.emote = nil
    client:LeaveSequence()
end
