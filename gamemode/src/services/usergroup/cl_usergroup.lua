--- Client mirror of the usergroup registry. The whole registry is pushed after every mutation rather than diffed: it is a handful of rows, and having the complete picture locally is what lets `USERGROUP:HasPrivilege` answer synchronously on the client, which the command service depends on.
---
--- Unlike the access roster this sync goes to every player, not only staff, because the scoreboard paints group names and colours for everyone.
---
--- Privileges are merged over the local registry rather than replacing it, because the chat service mirrors every `/prefix` chat class as a command on the client only, and those privileges never reach the server. Dropping them made a mirror like `/r` read as admin-level, so it vanished from autocomplete for anyone resolving below the top tier, including off-duty staff.
---@realm client

local usergroup = marauth.usergroup

usergroup.bReady = usergroup.bReady or false

-- Assignment browser page, filled by the panel's own request rather than pushed.
usergroup.playerPage = usergroup.playerPage or { rows = {}, offset = 0, bMore = false }

--- Asks the server for the current registry. Called when the panel opens; the join-time push means this is usually just a refresh.
---@realm client
function usergroup:RequestAll()
    net.Start("marauth.usergroup.request")
    net.SendToServer()
end

--- Asks for a page of known accounts for the assignment browser.
---@realm client
---@param search string
---@param offset number
function usergroup:RequestPlayers(search, offset)
    net.Start("marauth.usergroup.players")
        net.WriteString(isstring(search) and search or "")
        net.WriteDouble(math.max(0, math.floor(tonumber(offset) or 0)))
    net.SendToServer()
end

net.Receive("marauth.usergroup.sync", function()
    local bReady = net.ReadBool()
    local groups = net.ReadTable(true)

    usergroup.stored = {}

    for i = 1, #groups do
        usergroup:Register(groups[i])
    end

    if ( net.ReadBool() ) then
        local privileges = sfs.decode(util.Decompress(net.ReadData(net.ReadUInt(16))))

        for privilegeID, privilege in pairs(istable(privileges) and privileges or {}) do
            usergroup.privileges[privilegeID] = privilege
        end
    end

    usergroup.bReady = bReady
    usergroup:RebuildLegacyTable()

    hook.Run("OnUsergroupsUpdated")
end)

net.Receive("marauth.usergroup.playerList", function()
    local rows = net.ReadTable(true)
    local offset = net.ReadDouble()
    local bMore = net.ReadBool()

    usergroup.playerPage = {
        rows   = istable(rows) and rows or {},
        offset = tonumber(offset) or 0,
        bMore  = bMore == true,
    }

    hook.Run("OnUsergroupPlayersUpdated")
end)

net.Receive("marauth.usergroup.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    local token
    if ( net.ReadBool() ) then
        token = net.ReadUInt(32)
    end

    if ( isnumber(token) ) then
        hook.Run("OnUsergroupEditAnswered", token, bSuccess == true)
    end

    if ( !isstring(message) or message == "" ) then return end

    marauth.notifications:Add(message, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
end)
