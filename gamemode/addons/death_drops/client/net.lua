--- Client receivers for death drops.
---@realm client

-- Server push after a finished search. The storage session arrived just before on the same ordered channel, so the body only needs anchoring and the person on it remembering for the character side.
net.Receive("marauth.deathDrops.open", function()
    local recordID = net.ReadUInt(32)
    local entIndex = net.ReadUInt(32)
    local identity = net.ReadTable()

    recordID = tonumber(recordID)
    local body = ents.GetByIndex(tonumber(entIndex) or 0)
    if ( !recordID or !IsValid(body) or !istable(identity) ) then return end

    marauth.deathDrops:SetSubject(recordID, body, identity)
    marauth.lootable:OpenSession(recordID, body)
end)
