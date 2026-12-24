--- Receives server-selected clips; no client playback request endpoint exists.
---@realm client
net.Receive("marauth.voices.play", function()
    local speaker = net.ReadEntity()
    local payload = net.ReadTable()

    marauth.voices:ReceivePlay(speaker, payload)
end)

net.Receive("marauth.voices.cancel", function()
    local userID = net.ReadUInt(32)
    local generation = net.ReadUInt(32)

    marauth.voices:ReceiveCancel(userID, generation)
end)

net.Receive("marauth.voices.drop", function()
    local userID = net.ReadUInt(32)
    local generation = net.ReadUInt(32)
    local sequence = net.ReadUInt(32)

    marauth.voices:ReceiveDrop(userID, generation, sequence)
end)
