---@class marauth.voices
--- Server-authoritative character queues and recipient routing.
---@field sessions table<Player, table> Character speech sessions, including their cancellation generation.
marauth.voices.sessions = marauth.voices.sessions or {}
marauth.voices.serial = marauth.voices.serial or 0

--- Allocates a monotonically increasing generation that survives Lua refresh.
---@realm server
---@return number
function marauth.voices:NextGeneration()
    self.serial = self.serial + 1
    return self.serial
end

--- Stops a character's current and pending clips for every recipient that received this session.
---@realm server
---@param client Player
function marauth.voices:Cancel(client)
    local session = self.sessions[client]
    if ( !session ) then return end

    local receivers = {}
    for listener in pairs(session.listeners) do
        if ( IsValid(listener) ) then receivers[#receivers + 1] = listener end
    end

    if ( #receivers > 0 ) then
        local generation = self:NextGeneration()

        net.Start("marauth.voices.cancel")
            net.WriteUInt(session.userID, 32)
            net.WriteUInt(generation, 32)
        net.Send(receivers)
    end

    self.sessions[client] = nil
end

--- Clears all sessions before a reload or map cleanup.
---@realm server
function marauth.voices:ResetPlayback()
    for client in pairs(self.sessions) do self:Cancel(client) end
end

--- Checks identity and live microphone state before processing a character's queue.
---@realm server
---@param client Player
---@param session table
---@return boolean
function marauth.voices:IsSessionValid(client, session)
    if ( !IsValid(client) or !client:Alive() or client:IsSpeaking() ) then return false end

    if ( marauth.nearDeath and (marauth.nearDeath:IsDown(client) or marauth.nearDeath:IsUnconscious(client)) ) then return false end

    local character = client:GetCharacter()

    return character != nil and character:GetID() == session.characterID
        and character:GetFaction() == session.faction and character:GetClass() == session.class
end

--- Checks the speaker's current pack and route access without changing the message's captured frequency.
---@realm server
---@param client Player
---@param entry table
---@return boolean
function marauth.voices:CanPlayEntry(client, entry)
    if ( !self:CanUse(client, entry.clip.classID) ) then return false end

    if ( !self.chatClasses[entry.chatClass] ) then
        local class = marauth.chat:GetClass(entry.chatClass)
        if ( !class or class.bVoiceLines != true or !class:CanSay(client) ) then return false end
    end

    if ( entry.chatClass != "radio" ) then return true end
    if ( !marauth.radio or !marauth.radio:IsLive(client) ) then return false end

    return marauth.radio:GetFrequency(client) == entry.data.frequency
        and marauth.radio:CanUseFrequency(client, entry.data.frequency)
end

--- Rechecks the original audience against current chat restrictions. A listener who overheard the line from somewhere other than their own body, as chat allows through `CanOverhear`, still counts for as long as they go on hearing from there.
---@realm server
---@param client Player
---@param listener Player
---@param entry table
---@return boolean
function marauth.voices:CanReceiveEntry(client, listener, entry)
    if ( !IsValid(listener) ) then return false end

    local character = listener:GetCharacter()
    if ( !character or !entry.recipientCharacters or character:GetID() != entry.recipientCharacters[listener] ) then return false end
    if ( entry.chatClass == "radio" and !marauth.radio:CanHearFrequency(listener, entry.data.frequency) ) then return false end
    if ( entry.chatClass == "radio" and !marauth.radio:CanUseFrequency(listener, entry.data.frequency) ) then return false end

    local class = marauth.chat:GetClass(entry.chatClass)
    if ( !class ) then return false end
    if ( listener != client and !class:CanHear(client, listener, entry.data) and !marauth.chat:CanOverhear(class, client, listener) ) then return false end

    return hook.Run("CanPlayerReceiveMessage", listener, client, entry.chatClass, entry.text, entry.data) != false
end

--- Appends an accepted utterance atomically; rejected messages never acquire partial audio.
---@realm server
---@param client Player
---@param utterance table
---@param chatClass string
---@param receivers table
---@param data table
---@return boolean
---@return string|nil
function marauth.voices:Enqueue(client, utterance, chatClass, receivers, data)
    if ( !IsValid(client) or !client:Alive() or client:IsSpeaking() ) then return false end

    local character = client:GetCharacter()
    if ( !character ) then return false end

    local session = self.sessions[client]
    if ( session and !self:IsSessionValid(client, session) ) then
        self:Cancel(client)
        session = nil
    end

    local now = CurTime()
    local outstanding = session and math.max(0, session.nextAt - now) or 0
    if ( session ) then
        for _, pending in ipairs(session.queue) do
            outstanding = outstanding + pending.clip.duration + self.gap
        end
    end

    if ( outstanding + utterance.duration > self.maxQueuedSeconds ) then
        return false, marauth.language:Pack("voices.error.queue", self.maxQueuedSeconds)
    end

    if ( !session ) then
        session = {
            userID = client:UserID(),
            characterID = character:GetID(),
            faction = character:GetFaction(),
            class = character:GetClass(),
            generation = self:NextGeneration(),
            sequence = 0,
            queue = {},
            listeners = {},
            nextAt = now,
        }
        self.sessions[client] = session
    end

    local recipientCharacters = {}
    for _, listener in ipairs(receivers) do
        local recipient = IsValid(listener) and listener:GetCharacter()
        if ( recipient ) then recipientCharacters[listener] = recipient:GetID() end
    end

    for _, clip in ipairs(utterance.clips) do
        session.queue[#session.queue + 1] = {
            clip = clip,
            chatClass = chatClass,
            receivers = table.Copy(receivers),
            recipientCharacters = recipientCharacters,
            data = table.Copy(data),
            text = utterance.text,
        }
    end

    return true
end

--- Resolves only accepted chat into speech; chat text is returned immediately while audio remains queued.
---@realm server
---@param client Player
---@param chatClass string
---@param rawText string
---@param receivers table
---@param data table
---@return string|nil
function marauth.voices:HandleMessage(client, chatClass, rawText, receivers, data)
    local utterance, reason = self:Parse(client, rawText, chatClass)
    if ( utterance ) then
        local bQueued
        bQueued, reason = self:Enqueue(client, utterance, chatClass, receivers, data)
        if ( bQueued ) then return utterance.text end
    end

    if ( reason and IsValid(client) ) then client:ChatAddText(reason) end
end

--- Starts the next scheduled clip with one server-selected recording for all authorized listeners.
---@realm server
---@param client Player
---@param session table
---@param entry table
function marauth.voices:StartEntry(client, session, entry)
    local receivers = {}
    entry.listeners = {}
    session.sequence = session.sequence + 1
    entry.sequence = session.sequence

    for _, listener in ipairs(entry.receivers) do
        if ( !self:CanReceiveEntry(client, listener, entry) ) then continue end

        receivers[#receivers + 1] = listener
        entry.listeners[listener] = true
        session.listeners[listener] = true
    end

    if ( #receivers > 0 ) then
        local class = marauth.chat:GetClass(entry.chatClass)

        local payload = {
            userID = session.userID,
            characterID = session.characterID,
            generation = session.generation,
            sequence = entry.sequence,
            id = entry.clip.id,
            chatClass = entry.chatClass,
            frequency = entry.data.frequency,
            radius = class.hearDistance or 400,
            emitters = istable(entry.data.voiceEmitters) and entry.data.voiceEmitters or nil,
        }

        net.Start("marauth.voices.play")
            net.WriteEntity(client)
            net.WriteTable(payload)
        net.Send(receivers)
    end

    session.current = entry
    session.nextAt = CurTime() + entry.clip.duration + self.gap
end

--- Cancels active recipients whose permissions or radio state changed during a clip.
---@realm server
---@param client Player
---@param session table
function marauth.voices:RefreshListeners(client, session)
    local entry = session.current
    if ( !entry ) then return end

    for listener in pairs(entry.listeners) do
        if ( self:CanReceiveEntry(client, listener, entry) ) then continue end

        if ( IsValid(listener) ) then
            net.Start("marauth.voices.drop")
                net.WriteUInt(session.userID, 32)
                net.WriteUInt(session.generation, 32)
                net.WriteUInt(entry.sequence, 32)
            net.Send(listener)
        end

        entry.listeners[listener] = nil
    end
end

--- Advances persistent FIFOs rather than creating an independent timer batch for each message.
---@realm server
function marauth.voices:TickServer()
    local now = CurTime()

    for client, session in pairs(self.sessions) do
        if ( !self:IsSessionValid(client, session) or (session.current and !self:CanPlayEntry(client, session.current)) ) then
            self:Cancel(client)
            continue
        end

        self:RefreshListeners(client, session)
        if ( now < session.nextAt ) then continue end

        session.current = nil
        local entry = table.remove(session.queue, 1)
        if ( !entry ) then continue end

        if ( !self:CanPlayEntry(client, entry) ) then
            self:Cancel(client)
            continue
        end

        self:StartEntry(client, session, entry)
    end
end
