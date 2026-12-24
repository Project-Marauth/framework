local PLAYER = marauth.player.meta

--- Send a notification to this player.
---@realm server
---@param text string Body text, or a phrase reference (`"@key"` or `marauth.language:Pack(key, ...)`) the client resolves in its own language.
---@param typeId? number Registered type id; defaults to `MARAUTH_TYPE_NOTICE`.
---@param duration? number Seconds the popup stays visible; defaults to 7.
function PLAYER:Notify(text, typeId, duration)
    if ( !IsValid(self) ) then return end

    marauth.notifications:Send(self, text, typeId, duration)
end
