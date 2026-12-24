--- Client mirror of the anti-cheat state, kept only so the panel has something to render. Nothing here is authoritative: the server re-checks every privilege on the way in and decides everything from its own tables.
---@realm client

local anticheat = marauth.anticheat

anticheat.bEnforce = anticheat.bEnforce or false
anticheat.bReady = anticheat.bReady or false

net.Receive("marauth.anticheat.sync", function()
    local bCompressed = net.ReadBool()
    local payload = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payload = util.Decompress(payload)
    end

    payload = sfs.decode(payload)
    if ( !istable(payload) ) then return end

    anticheat.bReady = payload.bReady == true
    anticheat.bEnforce = payload.bEnforce == true
    anticheat.flags = istable(payload.flags) and payload.flags or {}

    hook.Run("OnAnticheatUpdated")
end)

net.Receive("marauth.anticheat.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    if ( !isstring(message) or message == "" ) then return end

    marauth.notifications:Add(message, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
end)

--- Asks the server for the current flags and enforcement state.
---@realm client
function anticheat:RequestAll()
    net.Start("marauth.anticheat.request")
    net.SendToServer()
end
