local ADDON = ADDON
local WHEEL = marauth.actionwheel

--- Swaps the standing idle for the player's weapon stance. Only the standing idle is touched, so walking, running, crouching and every other activity keep the hold type's own sequences.
---@realm shared
---@param client Player Player being animated.
---@param activity number Untranslated `ACT_*` the animation service asked for.
---@return string|nil sequence Stance idle sequence, or nil to leave the activity alone.
function ADDON:OverrideActivity(client, activity)
    if ( activity != ACT_MP_STAND_IDLE ) then return end

    return WHEEL:ResolveStance(client)
end
