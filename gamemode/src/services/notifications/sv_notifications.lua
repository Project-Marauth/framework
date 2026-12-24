--- Send a notification to one or more players.
---@realm server
---@param target Player|table|nil Single player, table of players, or nil to broadcast.
---@param text string Body text, or a phrase reference (`"@key"` or `marauth.language:Pack(key, ...)`) the client resolves in its own language.
---@param typeId? number Registered type id; defaults to `MARAUTH_TYPE_NOTICE`.
---@param duration? number Seconds the popup stays visible; defaults to 7.
function marauth.notifications:Send(target, text, typeId, duration)
    if ( !isstring(text) or text == "" ) then return end

    typeId = isnumber(typeId) and typeId or MARAUTH_TYPE_NOTICE
    duration = isnumber(duration) and duration or 7

    net.Start("marauth.notifications.add")
        net.WriteString(text)
        net.WriteDouble(typeId)
        net.WriteFloat(duration)

    if ( target ) then
        net.Send(target)
    else
        net.Broadcast()
    end
end
