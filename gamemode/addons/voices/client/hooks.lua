--- Supplies eligible recordings to the shared chat command preview.
---@realm client
function ADDON:GetChatPreview(text)
    return marauth.voices:GetDraftSuggestions(LocalPlayer(), text)
end

--- Advances audio and private previews.
---@realm client
function ADDON:Think()
    marauth.voices:TickClient()
    marauth.voices:UpdateDraftPreview()
end

--- Removes the voice draft as soon as the chat input closes.
---@realm client
function ADDON:FinishChat()
    marauth.voices:ClearDraftPreview()
end

--- Stops recorded speech immediately when microphone audio starts arriving.
---@realm client
function ADDON:PlayerStartVoice(client)
    if ( !IsValid(client) ) then return end

    local stream = marauth.voices.streams[client:UserID()]
    if ( stream ) then marauth.voices:StopStream(stream) end
    if ( client == LocalPlayer() ) then marauth.voices.microphoneSpeaker = client end
end

--- Releases the local microphone guard, including when voice loopback is disabled.
---@realm client
function ADDON:PlayerEndVoice(client)
    if ( !IsValid(client) ) then return end

    if ( marauth.voices.microphoneSpeaker == client ) then marauth.voices.microphoneSpeaker = nil end
end

--- Releases channels during cleanup.
---@realm client
function ADDON:PostCleanupMap()
    marauth.voices:ResetPlayback()
end

--- Releases channels when the client shuts down.
---@realm client
function ADDON:ShutDown()
    marauth.voices:ResetPlayback()
end
