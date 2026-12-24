--- Converts accepted speech and appends its audio to the speaker's existing queue.
---@realm server
function ADDON:PlayerMessageSend(client, chatClass, rawText, text, receivers, data)
    return marauth.voices:HandleMessage(client, chatClass, rawText, receivers, data)
end

--- Advances queues and reconciles microphone, role, and recipient changes.
---@realm server
function ADDON:Think()
    marauth.voices:TickServer()
end

--- Gives pain and death vocals priority over recorded speech.
---@realm server
function ADDON:PlayerVocalEmitting(client)
    marauth.voices:Cancel(client)
end

--- Cancels speech when the character dies.
---@realm server
function ADDON:PlayerDeath(client)
    marauth.voices:Cancel(client)
end

--- Cancels speech before the player entity disappears.
---@realm server
function ADDON:PlayerDisconnected(client)
    marauth.voices:Cancel(client)
end

--- Cancels speech when the player leaves their current character.
---@realm server
function ADDON:OnCharacterUnloaded(client)
    marauth.voices:Cancel(client)
end

--- Clears all speech during map cleanup.
---@realm server
function ADDON:PostCleanupMap()
    marauth.voices:ResetPlayback()
end
