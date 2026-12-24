local POSING = marauth.posing

net.Receive("marauth.posing.confirm", function(len, client)
    local categoryID = net.ReadString()
    local index = net.ReadUInt(16)
    local contact = net.ReadVector()
    local yaw = net.ReadFloat()

    local bPlaced, reason = POSING:Place(client, categoryID, index, contact, yaw)

    net.Start("marauth.posing.result")
        net.WriteBool(bPlaced)
        net.WriteBool(reason != nil)
        if ( reason != nil ) then
            net.WriteString(reason)
        end
    net.Send(client)
end)
