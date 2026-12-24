--- Client net receivers for the group system. The client is a pure mirror: it applies the records the server pushes and re-runs `OnGroupsUpdated` so any open UI rebuilds. It never decides state.
---@realm client

net.Receive("marauth.groups.detail", function()
    local payload = net.ReadTable()
    if ( !istable(payload) ) then return end

    marauth.groups:ApplyPayload(payload)
    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.created", function()
    local payload = net.ReadTable()

    local group = marauth.groups:ApplyPayload(payload)
    if ( !istable(group) or !group:IsMember(marauth.groups:LocalCharID()) ) then return end

    hook.Run("OnGroupCreated", group:GetID())
    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.detailList", function()
    local bCompressed = net.ReadBool()
    local payloads = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payloads = util.Decompress(payloads)
    end

    payloads = sfs.decode(payloads)
    if ( !istable(payloads) ) then return end

    for i = 1, #payloads do
        marauth.groups:ApplyPayload(payloads[i])
    end

    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.customized", function()
    local payload = net.ReadTable()

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    local group = marauth.groups:ApplyPayload(payload)
    if ( !istable(group) ) then return end

    hook.Run("OnGroupAppearanceSaved", group:GetID(), requestID)
    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.left", function()
    local groupID = net.ReadUInt(32)

    marauth.groups:Remove(tonumber(groupID))
    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.rankSaved", function()
    local payload = net.ReadTable()

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    local group = marauth.groups:ApplyPayload(payload)
    if ( !istable(group) ) then return end

    hook.Run("OnGroupRankSaved", group:GetID(), requestID)
    hook.Run("OnGroupsUpdated")
end)

net.Receive("marauth.groups.inviteReceived", function()
    local payload = net.ReadTable()
    if ( !istable(payload) ) then return end

    marauth.groups:AddInvitation(payload)
    marauth.groups:OpenInvitePopup(payload)
end)

-- The invite died on the server (revoked, lapsed, the group filled up or disbanded). Drop it from the queue so the tab stops advertising it.
net.Receive("marauth.groups.inviteRevoked", function()
    local groupID = net.ReadUInt(32)

    marauth.groups:ClearInvitation(tonumber(groupID))
end)

-- State the client already has replicated by other means changed (the active-group selection). Just re-run the rebuild.
net.Receive("marauth.groups.refresh", function()
    hook.Run("OnGroupsUpdated")
end)
