local PROPERTY_TRACE_LENGTH = 1024

if ( !istable(properties) or !isfunction(properties.GetHovered) ) then return end

--- The stock hover lookup, kept across reloads so the wrapper below never wraps itself.
marauth.thirdperson.baseGetHovered = marauth.thirdperson.baseGetHovered or properties.GetHovered

local baseGetHovered = marauth.thirdperson.baseGetHovered

--- Traces the context menu's hover ray without filtering the local player, so their own body can be highlighted and right clicked while the camera is behind them. Falls back to the stock lookup in first person, and when the camera sits inside the player's own bounds (head mode), where an unfiltered ray would always start on the player.
---@realm client
---@param eyepos Vector Origin of the ray, the main view's position.
---@param eyevec Vector Direction of the ray.
---@return Entity|nil entity The hovered entity, or nil when the ray hit none.
---@return table|nil trace The trace that found it.
function properties.GetHovered(eyepos, eyevec)
    local client = marauth.client
    if ( !IsValid(client) or !marauth.thirdperson:IsActive() ) then
        return baseGetHovered(eyepos, eyevec)
    end

    local mins, maxs = client:WorldSpaceAABB()
    if ( eyepos:WithinAABox(mins, maxs) ) then
        return baseGetHovered(eyepos, eyevec)
    end

    if ( vgui.CursorVisible() ) then
        eyevec = gui.ScreenToVector(input.GetCursorPos())
    end

    local endpos = eyepos + eyevec * PROPERTY_TRACE_LENGTH
    local trace = util.TraceLine({ start = eyepos, endpos = endpos })

    if ( !trace.Hit or !IsValid(trace.Entity) ) then
        trace = util.TraceLine({ start = eyepos, endpos = endpos, mask = MASK_ALL })
    end

    if ( !trace.Hit or !IsValid(trace.Entity) ) then return end

    return trace.Entity, trace
end
