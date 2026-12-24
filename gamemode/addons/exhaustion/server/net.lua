local EXHAUSTION = marauth.exhaustion

net.Receive("marauth.exhaustion.nod", function(len, client)
    EXHAUSTION:OnNod(client)
end)
