--- Net handlers for `marauth.option`. Server-side hook accepts client-driven option changes (gated by the option's `networked` flag); client-side hook applies broadcast option changes to the local store. Both treat a value equal to the option's default as a clear rather than a write, since the `changed` tables only ever hold non-default values. Lives alongside `sh_option.lua` in the option subsystem so the registry + accessors and its network surface stay in one folder.
---@realm shared

if ( CLIENT ) then
    net.Receive("marauth.option.changed", function()
        local optionID = net.ReadString()
        local value = net.ReadType()

        local stored = marauth.option.stored[optionID]
        if ( !stored ) then return end

        if ( stored.default == value ) then
            marauth.option.changed[optionID] = nil
            return
        end

        marauth.option.changed[optionID] = value
    end)
else
    -- Applies one client-driven option change. Shared by `option.changed` and the batched `option.replay` so neither path can skip the networked gate or the type check.
    local function applyChange(client, optionID, value)
        if ( !isstring(optionID) ) then return end

        local stored = marauth.option.stored[optionID]
        if ( !stored ) then return end

        if ( !stored.data or !stored.data.networked ) then return end

        value = marauth.option:Coerce(stored, value)
        if ( value == nil ) then return end

        local steamID64 = client:SteamID64()

        if ( stored.default == value ) then
            if ( marauth.option.changed[steamID64] ) then
                marauth.option.changed[steamID64][optionID] = nil
            end

            return
        end

        marauth.option.changed[steamID64] = marauth.option.changed[steamID64] or {}
        marauth.option.changed[steamID64][optionID] = value
    end

    net.Receive("marauth.option.changed", function(len, client)
        local optionID = net.ReadString()
        local value = net.ReadType()

        applyChange(client, optionID, value)
    end)

    -- Ceiling on how many entries one replay may carry. A legitimate replay holds at most the registry's networked options; a crafted one can hold as many keys as fit in the packet, and every one of them costs a registry lookup.
    local MAX_REPLAY_ENTRIES = 256

    --- Accepts the client's whole set of non-default networked options in one message, sent once as it finishes joining. Every entry goes through the same validation as a single change: an unregistered or non-networked id is dropped rather than trusted because it arrived in a batch.
    ---@realm server
    ---@param client Player The reporting player.
    ---@param values table Map of option id to value.
    net.Receive("marauth.option.replay", function(len, client)
        local values = net.ReadTable()
        if ( !istable(values) ) then return end

        local applied = 0

        for optionID, value in pairs(values) do
            if ( applied >= MAX_REPLAY_ENTRIES ) then break end

            applied = applied + 1
            if ( isstring(optionID) ) then applyChange(client, optionID, value) end
        end
    end)
end
