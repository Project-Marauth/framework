local WHEEL = marauth.actionwheel

net.Receive("marauth.actionwheel.play", function(len, client)
    local id = net.ReadString()

    local reason = WHEEL:Play(client, id)
    if ( isstring(reason) and reason != "" ) then
        client:Notify(reason, MARAUTH_TYPE_ALERT)
    end
end)

net.Receive("marauth.actionwheel.stance", function(len, client)
    local slotKey = net.ReadString()
    local value = net.ReadType()

    WHEEL:SetStanceChoice(client, slotKey, value)
end)

net.Receive("marauth.actionwheel.stances.enabled", function(len, client)
    local bEnabled = net.ReadBool()

    WHEEL:SetStancesEnabled(client, bEnabled == true)
end)
