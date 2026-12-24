--- Server-side radio networking. Clients ask for state changes; the server decides. Nothing here trusts a payload beyond its type: the frequency is re-validated against the channel gate and the transmit request against the holder's live radio.
---@realm server

net.Receive("marauth.radio.toggle", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !marauth.radio:HasRadio(client) ) then return end

    marauth.radio:SetEnabled(client, !marauth.radio:IsEnabled(client))
end)

net.Receive("marauth.radio.frequency", function(len, client)
    local frequency = net.ReadDouble()
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isnumber(frequency) ) then return end
    if ( !marauth.radio:HasRadio(client) ) then return end

    if ( !marauth.radio:SetFrequency(client, frequency) ) then
        if ( !marauth.radio:CanUseFrequency(client, frequency) ) then
            client:ChatAddText("@radio.reason.denied")
        end
    end
end)

-- `bNoDelay` because keying up and back down inside the net service's per-message cooldown is completely normal for a push-to-talk key, and a swallowed release would leave the player transmitting.
net.Receive("marauth.radio.transmit", function(len, client)
    local bTransmit = net.ReadBool()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    if ( bTransmit == true ) then
        marauth.radio:BeginTransmit(client)
    else
        marauth.radio:EndTransmit(client)
    end
end)
