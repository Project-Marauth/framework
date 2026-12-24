---@class marauth.util
--- Duration parsing and deadline formatting, shared by every system that stores an expiry: the access roster, the ban service, blacklists. Declared at boot level rather than inside whichever system needed it first, so a framework service can reach it without depending on an addon.
marauth.util = marauth.util or {}

-- Suffix multipliers accepted by `ParseDuration`.
local DURATION_UNITS = {
    s = 1,
    m = 60,
    h = 3600,
    d = 86400,
    w = 604800,
}

--- Parses an admin-supplied duration into seconds. Accepts `0`, `perm` and `permanent` for a non-expiring entry, or a number with a `s`/`m`/`h`/`d`/`w` suffix. A bare number is rejected rather than guessed at, so nobody types `7` expecting days and gets seconds.
---@realm shared
---@param text? string Duration text. An empty or missing value means permanent.
---@return number|nil seconds Seconds from now, 0 for permanent, or nil when the text is not a valid duration.
function marauth.util:ParseDuration(text)
    if ( !isstring(text) or string.Trim(text) == "" ) then return 0 end

    text = string.lower(string.Trim(text))
    if ( text == "0" or text == "perm" or text == "permanent" ) then return 0 end

    local amount, unit = string.match(text, "^(%d+)([smhdw])$")
    if ( !amount ) then return nil end

    local seconds = tonumber(amount) * DURATION_UNITS[unit]
    if ( seconds <= 0 ) then return 0 end

    return seconds
end

--- Formats a span of seconds as a coarse "3d 4h" / "45m" label.
---@realm shared
---@param seconds number Span in seconds.
---@return string label
function marauth.util:FormatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    if ( seconds <= 0 ) then return marauth.language:Get("time.short.minutes", 0) end

    local days = math.floor(seconds / 86400)
    local hours = math.floor(( seconds % 86400 ) / 3600)
    local minutes = math.floor(( seconds % 3600 ) / 60)

    if ( days > 0 ) then return marauth.language:Get("time.short.days_hours", days, hours) end
    if ( hours > 0 ) then return marauth.language:Get("time.short.hours_minutes", hours, minutes) end

    return marauth.language:Get("time.short.minutes", math.max(1, minutes))
end

--- Formats a unix deadline for display, reading 0 or nil as "never" so a permanent entry never renders as an epoch date.
---@realm shared
---@param deadline? number Unix timestamp, 0 for permanent.
---@return string label
function marauth.util:FormatTimestamp(deadline)
    deadline = tonumber(deadline) or 0
    if ( deadline <= 0 ) then return marauth.language:Get("time.never") end

    return os.date("%Y-%m-%d %H:%M", deadline)
end

--- Whether a unix deadline has yet to pass. 0 means permanent, which is always live. Deadlines are pruned lazily across the framework, so a lapsed value routinely outlives its sweep and every reader has to ask rather than assume.
---@realm shared
---@param deadline? number Unix timestamp, 0 for permanent.
---@return boolean bLive
function marauth.util:IsDeadlineLive(deadline)
    deadline = tonumber(deadline) or 0
    if ( deadline <= 0 ) then return true end

    return deadline > os.time()
end
