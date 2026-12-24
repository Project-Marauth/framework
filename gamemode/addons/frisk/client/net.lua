--- Client receivers for searching restrained people.
---@realm client

-- Server push after a finished search. The storage session arrived just before on the same ordered channel, so the detainee only needs anchoring and remembering for the character side.
net.Receive("marauth.frisk.open", function()
    local recordID = net.ReadInt(32)
    local entIndex = net.ReadUInt(32)
    local identity = net.ReadTable()

    recordID = tonumber(recordID)
    local body = ents.GetByIndex(tonumber(entIndex) or 0)
    if ( !recordID or !IsValid(body) or !istable(identity) ) then return end

    marauth.frisk:SetSubject(recordID, body, identity)
    marauth.lootable:OpenSession(recordID, body)
end)
