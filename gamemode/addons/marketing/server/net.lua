--- Server receivers for selling items.
---@realm server

-- A seller confirmed where to set an item down. `marauth.marketing:Place` checks every value again, and the answer goes back to close or keep the preview.
net.Receive("marauth.marketing.place", function(len, client)
    local rowID = net.ReadUInt(32)
    local count = net.ReadUInt(32)
    local price = net.ReadDouble()
    local currency = net.ReadString()
    local contact = net.ReadVector()
    local yaw = net.ReadFloat()
    local bDisplay = net.ReadBool()

    local bPlaced, message = marauth.marketing:Place(client, rowID, count, price, currency, contact, yaw, bDisplay)

    net.Start("marauth.marketing.placed")
        net.WriteBool(bPlaced)
        net.WriteBool(message != nil)
        if ( message != nil ) then
            net.WriteString(message)
        end
    net.Send(client)
end)
