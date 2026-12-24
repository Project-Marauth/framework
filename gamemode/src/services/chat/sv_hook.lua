--- Server-side engine hooks for chat routing.
---@realm server

-- Routes any text that lands in the engine PlayerSay hook (e.g. the `say` console command) through the same library that the chatbox uses.
hook.Add("PlayerSay", "marauth.chat.playerSay", function(client, text)
    if ( !marauth.util:IsValidPlayer(client) ) then return "" end
    if ( !isstring(text) or text == "" ) then return "" end

    marauth.chat:HandleSay(client, text)

    return ""
end)

-- Suppress the engine's default chat printing: every message we want to see has already been broadcast by `marauth.chat:Send` and rendered by the chatbox.
hook.Add("OnPlayerChat", "marauth.chat.onPlayerChat", function(client, text, bTeam, bDead)
    return true
end)

-- Voice audibility (voice-mode range, occlusion, phone bridges) and the voice mode itself live in the voice service (`src/services/voice/`), reached through `GM:PlayerCanHearPlayersVoice`. Nothing is gated here so the two rule sets can't drift apart.
