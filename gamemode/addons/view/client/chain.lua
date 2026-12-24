local rawOrigin = Vector()
local rawAngles = Angle()

local HOOK_PREFIX = "marauth_addon_hook_view_"

local viewOutcome = "CalcView has not run yet"
local viewFrame = -1

--- Records the view the engine handed in, before the weapon in hand has had a chance to rewrite it. The comparison that follows is only meaningful against a copy taken at this exact point.
---@realm client
---@param origin Vector The engine's view position.
---@param angles Angle The engine's view angles.
function marauth.view:SnapshotView(origin, angles)
    rawOrigin:Set(origin)
    rawAngles:Set(angles)
end

--- True when the view handed back sits far enough from the one that went in to have been taken over rather than merely nudged. The distance is the reliable half: everything that genuinely takes the camera moves the eye somewhere else, and nothing that merely decorates it moves the eye at all. The angle is a backstop set far past any recoil a weapon could apply and still be playable, because a base landing fifteen degrees of kick on a heavy round is decorating the view rather than claiming it, and dropping out for those frames would flicker the stride off in the middle of every burst. The angles go through `AngleDifference` rather than a subtraction so a view sitting either side of the wrap does not read as a takeover by 359 degrees.
---@realm client
---@param view table The view after the weapon in hand has run.
---@return boolean bOwned
function marauth.view:IsViewOwned(view)
    if ( view.origin:DistToSqr(rawOrigin) > MARAUTH_CONFIG_VIEW_OWNERSHIP_DISTANCE * MARAUTH_CONFIG_VIEW_OWNERSHIP_DISTANCE ) then return true end

    local angles = view.angles
    local limit = MARAUTH_CONFIG_VIEW_OWNERSHIP_ANGLE

    if ( math.abs(math.AngleDifference(angles.p, rawAngles.p)) > limit ) then return true end
    if ( math.abs(math.AngleDifference(angles.y, rawAngles.y)) > limit ) then return true end

    return math.abs(math.AngleDifference(angles.r, rawAngles.r)) > limit
end

--- Records why the camera hook did what it did this frame, so the console report can say rather than guess.
---@realm client
---@param outcome string One line describing the decision.
function marauth.view:SetViewOutcome(outcome)
    viewOutcome = outcome
    viewFrame = FrameNumber()
end

--- Returns what the camera hook last did, and how long ago. A hook that has not run for several frames has been shut out by something upstream rather than having decided anything, which is the one failure this addon cannot see from the inside and the first thing worth knowing when the camera is still.
---@realm client
---@return string outcome
function marauth.view:DescribeView()
    local age = FrameNumber() - viewFrame

    if ( viewFrame < 0 ) then return "never ran - the CalcView hook is not being reached at all" end
    if ( age > 5 ) then return "not reached for " .. age .. " frames - another addon is claiming CalcView and returning a view before us" end

    return viewOutcome
end

--- Reports whether this addon's listener is actually on a hook, and what else is on it beside us. Being shut out is the one failure invisible from the inside, but the table itself is readable, so whatever sits in it alongside us is the only place the answer can be.
---@realm client
---@param name string Hook name.
---@return string listeners
function marauth.view:DescribeListeners(name)
    local listeners = hook.GetTable()[name]
    if ( !istable(listeners) ) then return "the hook has no listeners at all, which should be impossible" end

    local identifier = HOOK_PREFIX .. name
    local bRegistered = listeners[identifier] != nil
    local names = {}

    for key in pairs(listeners) do
        if ( key != identifier ) then
            names[#names + 1] = tostring(key)
        end
    end

    table.sort(names)

    return ( bRegistered and "ours is registered" or "OURS IS NOT REGISTERED" ) .. "; also listening: " .. ( #names > 0 and table.concat(names, ", ") or "nothing" )
end

--- Prints every listener on a hook in the order `hook.Call` will reach them, with the file each one came from. The order is the whole point: the listener that shuts this addon out is the earliest one in this list that returns a view. Workshop addons mount from `.gma` archives and have no files on disk, so asking the function where it was defined is the only way to put a name to one.
---@realm client
---@param name string Hook name.
function marauth.view:ReportListeners(name)
    local listeners = hook.GetTable()[name]
    if ( !istable(listeners) ) then
        marauth.util:Print(name .. " has no listeners at all.")
        return
    end

    marauth.util:Print(name .. " listeners, in the order hook.Call reaches them:")

    local index = 0

    for key, callback in pairs(listeners) do
        index = index + 1

        local info = isfunction(callback) and debug.getinfo(callback, "S") or nil
        local source = istable(info) and ( info.short_src .. ":" .. tostring(info.linedefined) ) or "unknown source"

        marauth.util:Print(string.format("  %2d. %-40s %s%s", index, tostring(key), source, key == HOOK_PREFIX .. name and "   <- ours" or ""))
    end
end
