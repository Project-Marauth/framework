local PLAYER = marauth.player.meta

--- Send a notification to this player.
---@realm client
---@param text string Body text.
---@param typeId? number Registered type id; defaults to `MARAUTH_TYPE_NOTICE`.
---@param duration? number Seconds the popup stays visible; defaults to 7.
function PLAYER:Notify(text, typeId, duration)
    if ( !IsValid(self) ) then return end

    marauth.notifications:Add(text, duration, typeId)
end
