--- Client receivers for selling items.
---@realm client

-- The server's answer to a placement the local player confirmed.
net.Receive("marauth.marketing.placed", function()
    local bPlaced = net.ReadBool()

    local message
    if ( net.ReadBool() ) then
        message = net.ReadString()
    end

    marauth.marketing:OnPlacementResult(bPlaced == true, message)
end)

-- The local player's own listings, sent whenever one of them goes up or comes down.
net.Receive("marauth.marketing.owned", function()
    local indices = {}
    for i = 1, net.ReadUInt(16) do
        indices[i] = net.ReadUInt(32)
    end

    if ( !istable(indices) ) then return end

    marauth.marketing:SetOwned(indices)
end)
