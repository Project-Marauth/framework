--- Client mirror of the ban list, kept only so the admin panel has something to render. Nothing here is authoritative: the server re-checks every privilege on the way in and enforces from its own cache.
---@realm client

local ban = marauth.ban

net.Receive("marauth.ban.sync", function()
    local bCompressed = net.ReadBool()
    local payload = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payload = util.Decompress(payload)
    end

    payload = sfs.decode(payload)
    if ( !istable(payload) ) then return end

    ban.bReady = payload.bReady == true
    ban.stored = istable(payload.active) and payload.active or {}

    hook.Run("OnBanListUpdated")
end)

net.Receive("marauth.ban.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    if ( !isstring(message) or message == "" ) then return end

    marauth.notifications:Add(message, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
end)
