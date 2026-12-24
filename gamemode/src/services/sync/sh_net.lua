--- Net handlers for `marauth.sync`. Client-side: applies inbound SyncVar updates to the local store, rebuilds the whole map from `sync_all`, drops invalidated keys, and accepts the one-shot `marauth.player.data.restore` payload after PlayerReady. Lives alongside `sh_sync.lua` in the sync subsystem so the storage/dispatch API and its network surface stay in one folder.
---@realm shared

if ( CLIENT ) then
    -- Turns the uid an update is addressed to back into the entity it came from, so the client-side notification carries the same first argument as the server-side one. Players are keyed by SteamID64 and everything else by entity index, which is what the length test distinguishes.
    local function resolveEntity(uid)
        local key = tostring(uid)

        if ( #key > 8 ) then return marauth.util:GetPlayerBySteamID64(key) end

        return Entity(tonumber(key) or 0)
    end

    net.Receive("marauth.entity.syncvar", function()
        local uid = net.ReadType()
        local var = net.ReadString()
        local value = net.ReadType()

        marauth.sync.stored[uid] = marauth.sync.stored[uid] or {}
        marauth.sync.stored[uid][var] = value

        local entity = resolveEntity(uid)
        if ( !IsValid(entity) ) then return end

        hook.Run("EntitySyncVarChanged", entity, var, value)
    end)

    net.Receive("marauth.entity.sync_all", function()
        if ( net.ReadBool() ) then
            marauth.sync.stored = {}
        end

        local names = {}

        while ( net.ReadBool() ) do
            local uid = net.ReadBool() and net.ReadUInt64() or net.ReadUInt(16)
            local vars = marauth.sync.stored[uid] or {}
            marauth.sync.stored[uid] = vars

            while ( net.ReadBool() ) do
                local index = net.ReadUInt(12)
                local var = names[index]

                if ( index == 0 ) then
                    var = net.ReadString()
                    names[#names + 1] = var
                end

                vars[var] = net.ReadType()
            end
        end
    end)

    net.Receive("marauth.entity.sync.invalidate", function()
        local uids = net.ReadTable(true)
        if ( !istable(uids) ) then return end

        for i = 1, #uids do
            marauth.sync.stored[uids[i]] = nil
        end
    end)

    net.Receive("marauth.player.data.restore", function()
        local bCompressed = net.ReadBool()
        local data = net.ReadData(net.ReadUInt(16))

        if ( bCompressed ) then
            data = util.Decompress(data)
        end

        data = sfs.decode(data)

        local clientTable = marauth.client:GetTable()
        clientTable.marauth = clientTable.marauth or {}
        clientTable.marauth.data = data
    end)
end
