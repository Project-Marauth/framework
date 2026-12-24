local ADDON = ADDON

--- Checks every hold and pulls the bodies being dragged.
---@realm server
function ADDON:Tick()
    marauth.drag:Tick()
end

--- Reload lets go. Use stays free so the dragger can still open doors on the way.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( key == IN_RELOAD ) then marauth.drag:Stop(client) end
end
