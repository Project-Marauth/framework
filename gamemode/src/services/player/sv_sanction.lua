---@class marauth.player
--- Player namespace. This file adds the sanction-reporting seam; the player meta extensions live alongside it in `sh_meta.lua` / `sv_meta.lua`.
marauth.player = marauth.player or {}

-- The sanction kinds the panel understands. Anything else is rejected before it can reach a listener.
local VALID_SANCTIONS = {
    ban = true,
    kick = true,
    warn = true,
    note = true,
    mute = true,
    gag = true,
    ooc_timeout = true,
}

--- Reports a staff sanction by firing `OnPlayerSanctioned(targetID64, type, reason, staffID64, duration)`. This is the single seam an admin mod or staff command calls after it applies a punishment, and the ban service and access gate report through it as well; integrations observe the hook rather than each command wiring its own reporting. A listener that needs where a ban came from wants `OnBanIssued` instead. Inputs are validated and normalised, so a malformed call returns false and never reaches a listener.
---@realm server
---@param targetID64 string SteamID64 of the punished player.
---@param sanctionType string One of `ban`, `kick`, `warn`, `note`, `mute`, `gag`, `ooc_timeout`.
---@param reason? string Human-readable reason. Defaults to an empty string.
---@param staffID64? string SteamID64 of the issuing staff member. Defaults to `"CONSOLE"`.
---@param duration? number Duration in seconds; 0 or nil means permanent / not applicable.
---@return boolean bSuccess Whether the sanction was valid and dispatched.
function marauth.player:ReportSanction(targetID64, sanctionType, reason, staffID64, duration)
    if ( !isstring(targetID64) or targetID64 == "" ) then return false end

    sanctionType = isstring(sanctionType) and string.lower(sanctionType) or ""
    if ( !VALID_SANCTIONS[sanctionType] ) then return false end

    reason = isstring(reason) and reason or ""
    staffID64 = ( isstring(staffID64) and staffID64 != "" ) and staffID64 or "CONSOLE"
    duration = math.max(0, math.floor(tonumber(duration) or 0))

    hook.Run("OnPlayerSanctioned", targetID64, sanctionType, reason, staffID64, duration)

    return true
end
