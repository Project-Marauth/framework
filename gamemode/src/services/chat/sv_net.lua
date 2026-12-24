--- Server-side chat + command networking. Receives `chat.send`, `chat.typing`, and `command.run` from clients and routes them through `marauth.chat` / `marauth.command`. Voice-mode cycling is handled by the voice service (`voice.mode.cycle` in `src/services/voice/sv_net.lua`).
---@realm server

net.Receive("marauth.chat.send", function(len, client)
    local text = net.ReadString()
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isstring(text) ) then return end

    marauth.chat:HandleSay(client, text)
end)

-- Registered with `bNoDelay`, because opening and closing the chat box inside the dispatcher's cooldown is ordinary and a swallowed close would leave the indicator stuck on. That exemption is also what makes the redundancy check below load-bearing: `SetSyncVar` broadcasts unconditionally, so without it a client could toggle the flag at packet rate and turn one inbound message into one outbound message per connected player, indefinitely. Re-sending a state the player is already in is never anything a real client needs to do.
net.Receive("marauth.chat.typing", function(len, client)
    local bTyping = net.ReadBool()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    bTyping = bTyping == true
    if ( bTyping ) then
        local bucket = client:GetTable().marauth
        if ( istable(bucket) and bucket.spamMuted ) then return end
        if ( !client:Alive() ) then return end
    end

    if ( client:GetSyncVar("marauth.typing", false) == bTyping ) then return end

    client:SetSyncVar("marauth.typing", bTyping)
    hook.Run("PlayerTypingStateChanged", client, bTyping)
end)

-- The other way a client's own text reaches `marauth.chat:Send`: a command whose definition carries a `chatClass` relays its `text` argument verbatim. Without the same treatment `chat.send` gets, `/me` and its siblings were an uncapped, unsanitised route around the chatbox's own limits. `rawArgs` is type-checked here as well - it arrives as whatever the sender encoded, and `ExtractArgs` tokenises it with string functions that error on anything else.
net.Receive("marauth.command.run", function(len, client)
    local name = net.ReadString()
    local rawArgs = net.ReadString()

    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isstring(name) or name == "" ) then return end

    local bucket = client:GetTable().marauth
    if ( istable(bucket) and bucket.spamMuted and CurTime() < (bucket.spamMutedUntil or 0) ) then return end

    rawArgs = isstring(rawArgs) and marauth.chat:SanitizeMessage(rawArgs) or ""

    local ok, result = marauth.command:Run(client, name, rawArgs)
    if ( !ok and isstring(result) ) then
        net.Start("marauth.command.error")
            net.WriteString(result)
        net.Send(client)
    elseif ( ok and isstring(result) and result != "" ) then
        marauth.command:PrintResult(client, result)
    end
end)
