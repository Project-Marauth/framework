--- Receives need levels for the local character. Needs are private, so the server only ever sends these to their owner; the payload is a flat `{ needID = level }` table carrying whichever levels actually moved, which is usually just one.
---@realm client

net.Receive("marauth.needs.set", function()
    local levels = net.ReadTable()
    if ( !istable(levels) ) then return end

    local client = LocalPlayer()
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    character.data = character.data or {}

    for id, value in pairs(levels) do
        character.data[MARAUTH_DATA_NEED_PREFIX .. id] = tonumber(value) or 0
        hook.Run("OnNeedChanged", character, id, character.data[MARAUTH_DATA_NEED_PREFIX .. id])
    end
end)
