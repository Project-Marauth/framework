--- Server-side voice networking. Receives the client's voice-mode cycle request and routes it through `marauth.voice`. The request carries no payload: the server owns the cycle order, so a client can only ever ask for "the next mode", never name one.
---@realm server

net.Receive("marauth.voice.mode.cycle", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.voice:CycleMode(client)
end)
