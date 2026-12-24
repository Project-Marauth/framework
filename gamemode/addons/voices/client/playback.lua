---@class marauth.voices
--- Client audio channels, keyed by server user ID rather than recycled entity indices.
marauth.voices.streams = marauth.voices.streams or {}
marauth.voices.generations = marauth.voices.generations or {}

--- Starts a silent native WAV channel for embedded phonemes after audible playback begins.
---@realm client
---@param stream table
---@param entry table
function marauth.voices:StartLipSync(stream, entry)
    if ( string.sub(string.lower(entry.definition.sound), -4) != ".wav" or !IsValid(stream.speaker) ) then return end

    entry.lipSyncSpeaker = stream.speaker
    entry.lipSyncSound = entry.definition.sound
    stream.speaker:EmitSound(entry.lipSyncSound, 0, 100, 0, CHAN_VOICE)
end

--- Stops the audible channel and its associated native phoneme channel together.
---@realm client
---@param entry table|nil
function marauth.voices:StopChannel(entry)
    if ( !entry ) then return end

    if ( IsValid(entry.channel) ) then entry.channel:Stop() end

    if ( entry.lipSyncSound and IsValid(entry.lipSyncSpeaker) ) then
        entry.lipSyncSpeaker:EmitSound(entry.lipSyncSound, 0, 100, 0, CHAN_VOICE, SND_STOP)
    end

    entry.lipSyncSpeaker = nil
    entry.lipSyncSound = nil
end

--- Stops a loaded channel and invalidates its asynchronous loader callback.
---@realm client
---@param stream table
function marauth.voices:StopStream(stream)
    self:StopChannel(stream.active)
    stream.active = nil
    stream.queue = {}
end

--- Stops the private catalogue preview and invalidates pending preview loads.
---@realm client
function marauth.voices:StopPreview()
    if ( self.preview and IsValid(self.preview.channel) ) then self.preview.channel:Stop() end
    self.preview = nil
end

--- Releases every audio channel before reload or map cleanup.
---@realm client
function marauth.voices:ResetPlayback()
    for _, stream in pairs(self.streams or {}) do self:StopStream(stream) end
    self.streams = {}
    self:StopPreview()
end

--- Applies a server cancellation fence even when its play packet has not arrived yet.
---@realm client
---@param userID number
---@param generation number
function marauth.voices:ReceiveCancel(userID, generation)
    if ( !isnumber(userID) or !isnumber(generation) ) then return end
    if ( generation < (self.generations[userID] or 0) ) then return end

    self.generations[userID] = generation
    local stream = self.streams[userID]
    if ( stream ) then self:StopStream(stream) end
    self.streams[userID] = nil
end

--- Removes a single revoked clip without discarding later messages on another route.
---@realm client
---@param userID number
---@param generation number
---@param sequence number
function marauth.voices:ReceiveDrop(userID, generation, sequence)
    local stream = self.streams[userID]
    if ( !stream or stream.generation != generation ) then return end

    stream.dropped[sequence] = true

    if ( stream.active and stream.active.payload.sequence == sequence ) then
        self:StopChannel(stream.active)
        stream.active = nil
    end
end

--- Accepts only registered recordings and monotonically ordered server events.
---@realm client
---@param speaker Player
---@param payload table
function marauth.voices:ReceivePlay(speaker, payload)
    if ( !istable(payload) or !isnumber(payload.userID) or !isnumber(payload.characterID) ) then return end
    if ( !isnumber(payload.generation) or !isnumber(payload.sequence) or !self:IsChatClassSupported(payload.chatClass) ) then return end

    if ( payload.emitters != nil and !istable(payload.emitters) ) then payload.emitters = nil end

    local definition = self.stored[payload.id]
    if ( !definition or payload.generation < (self.generations[payload.userID] or 0) ) then return end

    local stream = self.streams[payload.userID]
    if ( stream and payload.generation > stream.generation ) then
        self:StopStream(stream)
        stream = nil
    end

    if ( !stream ) then
        stream = { generation = payload.generation, sequence = 0, queue = {}, dropped = {}, nextAt = 0 }
        self.streams[payload.userID] = stream
    end

    if ( payload.sequence <= stream.sequence ) then return end

    stream.sequence = payload.sequence
    self.generations[payload.userID] = payload.generation
    stream.speaker = speaker
    stream.characterID = payload.characterID

    if ( #stream.queue >= 32 ) then return end

    local listener = LocalPlayer()
    local character = IsValid(listener) and listener:GetCharacter()
    if ( !character ) then return end

    stream.queue[#stream.queue + 1] = {
        definition = definition,
        payload = payload,
        listenerCharacterID = character:GetID(),
        receivedAt = RealTime(),
    }
end

--- Checks local identity and radio membership without trusting a client to broaden the server's audience. A line the server sent because the local player overhears its speaker from somewhere other than their own body is let through by the same test the server used.
---@realm client
---@param stream table
---@param entry table
---@return boolean
function marauth.voices:CanHearPlayback(stream, entry)
    local speaker = stream.speaker
    if ( !IsValid(speaker) or speaker:UserID() != entry.payload.userID or !speaker:Alive() ) then return false end

    local character = speaker:GetCharacter()
    if ( !character or character:GetID() != stream.characterID or !self:CanUse(speaker, entry.definition.classID) ) then return false end
    if ( speaker:IsSpeaking() or self.microphoneSpeaker == speaker ) then return false end

    local listener = LocalPlayer()
    if ( !IsValid(listener) ) then return false end

    local listenerCharacter = listener:GetCharacter()
    if ( !listenerCharacter or listenerCharacter:GetID() != entry.listenerCharacterID ) then return false end
    if ( speaker:IsMuted() ) then return false end

    if ( !self.chatClasses[entry.payload.chatClass] ) then
        local class = marauth.chat:GetClass(entry.payload.chatClass)
        local data = { frequency = entry.payload.frequency, voiceEmitters = entry.payload.emitters }

        return class != nil and class.bVoiceLines == true and class:CanSay(speaker)
            and (listener == speaker or class:CanHear(speaker, listener, data) or marauth.chat:CanOverhear(class, speaker, listener))
    end

    if ( entry.payload.chatClass == "radio" ) then
        return marauth.radio != nil and marauth.radio:CanHearFrequency(listener, entry.payload.frequency)
            and marauth.radio:CanUseFrequency(listener, entry.payload.frequency)
    end

    return true
end

--- Returns where a clip is heard from: the nearest live emitter the server named for it, such as the radio of a unit Overwatch addressed directly, or the speaker's own eyes when it named none.
---@realm client
---@param stream table
---@param entry table
---@return Vector origin
function marauth.voices:GetPlaybackOrigin(stream, entry)
    local emitters = entry.payload.emitters
    if ( !istable(emitters) ) then return stream.speaker:EyePos() end

    local eye = EyePos()
    local best, bestDistance

    for _, emitter in ipairs(emitters) do
        if ( !IsValid(emitter) or emitter:IsDormant() ) then continue end

        local pos = emitter:EyePos()
        local distance = eye:DistToSqr(pos)
        if ( !bestDistance or distance < bestDistance ) then
            best = pos
            bestDistance = distance
        end
    end

    return best or stream.speaker:EyePos()
end

--- Updates a positional channel as its origin moves, using the chat class's audible radius.
---@realm client
---@param stream table
---@param entry table
function marauth.voices:UpdateChannel(stream, entry)
    local channel = entry.channel
    if ( !IsValid(channel) ) then return end

    local volume = 1
    if ( entry.bPositional ) then
        local radius = math.max(1, tonumber(entry.payload.radius) or 400)
        local pos = self:GetPlaybackOrigin(stream, entry)
        local distance = EyePos():Distance(pos)
        channel:SetPos(pos)
        channel:Set3DFadeDistance(radius * 4, radius * 8)
        volume = math.Clamp(1 - distance / radius, 0, 1)
    end

    channel:SetVolume(volume)
end

--- True when this client has the game a recording ships with. Warns once per missing game, so a player can tell why some lines stay silent.
---@realm client
---@param definition table
---@return boolean
function marauth.voices:CanPlayDefinition(definition)
    local game = self:GetRequiredMount(definition)
    if ( !game or IsMounted(game) ) then return true end

    self.missingMounts = self.missingMounts or {}
    if ( !self.missingMounts[game] ) then
        self.missingMounts[game] = true
        marauth.util:PrintWarning("[voices] Some voice lines need the \"" .. game .. "\" game mounted and will stay silent for you.")
    end

    return false
end

--- Starts one asynchronous OGG/WAV/MP3 load; completion can only adopt the still-active entry.
---@realm client
---@param stream table
---@param entry table
function marauth.voices:StartChannel(stream, entry)
    stream.active = entry
    entry.loadDeadline = RealTime() + self.loadTimeout
    entry.bPositional = stream.speaker != LocalPlayer() and (istable(entry.payload.emitters) or !self:IsGlobalChatClass(entry.payload.chatClass))
    local flags = entry.bPositional and "3d mono noplay" or "noplay"

    if ( !self:CanPlayDefinition(entry.definition) ) then
        entry.bFailed = true
        return
    end

    sound.PlayFile("sound/" .. entry.definition.sound, flags, function(channel, errorID, errorName)
        if ( stream.active != entry ) then
            if ( IsValid(channel) ) then channel:Stop() end
            return
        end

        if ( !IsValid(channel) ) then
            marauth.util:PrintWarning("[voices] Could not load " .. entry.definition.sound .. ": " .. tostring(errorName))
            entry.bFailed = true
            return
        end

        if ( !self:CanHearPlayback(stream, entry) ) then
            channel:Stop()
            entry.bFailed = true
            return
        end

        entry.channel = channel
        entry.endsAt = RealTime() + math.max(channel:GetLength(), entry.definition.duration) + 1
        self:UpdateChannel(stream, entry)
        channel:EnableLooping(false)
        channel:Play()
        self:StartLipSync(stream, entry)
    end)
end

--- Advances a speaker only after their actual channel finishes, including late loads and delayed packets.
---@realm client
---@param stream table
function marauth.voices:TickStream(stream)
    local now = RealTime()
    local entry = stream.active

    if ( entry ) then
        local channel = entry.channel
        local bDone = entry.bFailed or !self:CanHearPlayback(stream, entry)
        if ( channel ) then
            bDone = bDone or !IsValid(channel) or channel:GetState() == GMOD_CHANNEL_STOPPED or now >= entry.endsAt
        else
            bDone = bDone or now >= entry.loadDeadline
        end

        if ( !bDone ) then
            self:UpdateChannel(stream, entry)
            return
        end

        self:StopChannel(entry)
        stream.active = nil
        stream.nextAt = now + self.gap
    end

    if ( now < stream.nextAt ) then return end

    local nextEntry = table.remove(stream.queue, 1)
    if ( !nextEntry ) then return end
    if ( stream.dropped[nextEntry.payload.sequence] or now - nextEntry.receivedAt > self.maxQueuedSeconds ) then return end
    if ( !self:CanHearPlayback(stream, nextEntry) ) then return end

    self:StartChannel(stream, nextEntry)
end

--- Plays a catalogue sample privately, replacing the previous sample without networking.
---@realm client
---@param owner Panel
---@param id string
function marauth.voices:Preview(owner, id)
    self:StopPreview()
    local definition = self.stored[id]
    if ( !definition or !IsValid(owner) ) then return end

    local preview = { owner = owner, id = id, deadline = RealTime() + self.loadTimeout }
    self.preview = preview

    sound.PlayFile("sound/" .. definition.sound, "noplay", function(channel, errorID, errorName)
        if ( self.preview != preview or !IsValid(owner) ) then
            if ( IsValid(channel) ) then channel:Stop() end
            return
        end

        if ( !IsValid(channel) ) then
            self:StopPreview()
            marauth.util:PrintWarning("[voices] Preview unavailable: " .. tostring(errorName))
            return
        end

        preview.channel = channel
        preview.deadline = RealTime() + math.max(channel:GetLength(), definition.duration) + 1
        channel:EnableLooping(false)
        channel:SetVolume(0.7)
        channel:Play()
    end)
end

--- Advances all speakers and retires private preview channels.
---@realm client
function marauth.voices:TickClient()
    for _, stream in pairs(self.streams) do self:TickStream(stream) end

    local preview = self.preview
    if ( !preview ) then return end

    if ( !IsValid(preview.owner) or !preview.owner:IsVisible() or RealTime() >= preview.deadline ) then
        self:StopPreview()
    elseif ( preview.channel and (!IsValid(preview.channel) or preview.channel:GetState() == GMOD_CHANNEL_STOPPED) ) then
        self:StopPreview()
    end
end
