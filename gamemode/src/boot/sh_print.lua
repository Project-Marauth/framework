---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

local PREFIX = "[MARAUTH]"

-- Central palette for each print severity. Exposed as legacy globals below so that addons that reference the old names keep working.
local PRINT_COLORS = {
    info    = Color(100, 150, 255),
    warning = Color(255, 200, 100),
    success = Color(100, 255, 100),
    debug   = Color(150, 150, 150),
}

color_print   = PRINT_COLORS.info
color_warning = PRINT_COLORS.warning
color_success = PRINT_COLORS.success
color_debug   = PRINT_COLORS.debug

--- Converts a list of values into a flat array suitable for `MsgC` output. Iterates the arguments and converts each one as follows: Valid entities are converted to their `tostring` representation. Valid player entities additionally get `[SteamID64]` appended as a separate element so the output clearly identifies who was involved. All other values are included as-is. A newline string is always appended as the last element so that each call to a Print* function ends on its own line. The returned table can be unpacked directly into `MsgC` or used with `table.concat`.
---@realm shared
---@param ... any Any number of values to prepare.
---@return table # Flat array of values ready to unpack into `MsgC` or similar.
function marauth.util:PreparePackage(...)
    local arguments = {...}
    local package = {}
    local count = 0

    for i = 1, #arguments do
        local arg = arguments[i]

        if ( isentity(arg) and IsValid(arg) ) then
            count = count + 1
            package[count] = tostring(arg)

            if ( self:IsValidPlayer(arg) ) then
                count = count + 1
                package[count] = "[" .. arg:SteamID64() .. "]"
            end
        else
            count = count + 1
            package[count] = arg
        end
    end

    package[count + 1] = "\n"

    return package
end

-- Shared emitter. All informational Print* functions funnel through here so that the prefix/format only lives in one place.
local function Emit(color, tag, args)
    if ( tag == "" ) then
        MsgC(color, PREFIX .. " ", unpack(args))
    else
        MsgC(color, PREFIX .. " " .. tag .. " ", unpack(args))
    end
end

--- Prints an informational message prefixed with `[MARAUTH]`. Uses `MsgC` with `color_print` (blue-ish `Color(100, 150, 255)`). Visible on both server and client consoles. All arguments are processed through `PreparePackage`: entities are converted to strings and players get their SteamID64 appended. A trailing newline is included automatically.
---@realm shared
---@param ... any Values to print.
---@return table # The prepared argument array that was printed.
function marauth.util:Print(...)
    local args = self:PreparePackage(...)
    Emit(PRINT_COLORS.info, "", args)

    return args
end

--- Prints a warning message prefixed with `[MARAUTH] [WARNING]`. Uses `MsgC` with `color_warning` (orange `Color(255, 200, 100)`). No stack trace is included: use `PrintError` when a stack trace is needed. Suitable for recoverable conditions that should be visible in the console without alarming users or halting execution.
---@realm shared
---@param ... any Values to include in the warning.
---@return table # The prepared argument array that was printed.
function marauth.util:PrintWarning(...)
    local args = self:PreparePackage(...)
    Emit(PRINT_COLORS.warning, "[WARNING]", args)

    return args
end

--- Prints a success message prefixed with `[MARAUTH] [SUCCESS]`. Uses `MsgC` with `color_success` (green `Color(100, 255, 100)`). Use to confirm that an operation completed as expected: addon loads, database connections established, configuration saved successfully, etc.
---@realm shared
---@param ... any Values to include in the success message.
---@return table # The prepared argument array that was printed.
function marauth.util:PrintSuccess(...)
    local args = self:PreparePackage(...)
    Emit(PRINT_COLORS.success, "[SUCCESS]", args)

    return args
end

--- Prints an error message prefixed with `[MARAUTH] [ERROR]`, with a stack trace. Uses `ErrorNoHaltWithStack`, so the full call stack is included in the console output. Execution continues after the call: this does NOT throw. Use this for non-fatal errors where you want clear diagnostics without stopping the current execution path. Arguments are joined with spaces via `table.concat` after `PreparePackage` processing.
---@realm shared
---@param ... any Values to include in the error message.
---@return table # The prepared argument array that was printed.
function marauth.util:PrintError(...)
    local args = self:PreparePackage(...)

    local parts = {}
    for i = 1, #args do
        parts[i] = tostring(args[i])
    end

    ErrorNoHaltWithStack(PREFIX .. " [ERROR] " .. string.Trim(table.concat(parts, " ")))

    return args
end

-- Debug plumbing: convars + rate-limit tracker.
local developer = GetConVar("developer")
local debugRealm = CreateConVar("marauth_debug_realm", "0", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Set to 1 to enable debug messages on the client, 2 for server, 3 for both.")
local debugFilter = CreateConVar("marauth_debug_filter", "", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Optional comma-separated filter for debug messages. Only messages containing any of the specified keywords will be printed.")
local debugRateLimit = CreateConVar("marauth_debug_rate_limit", "0", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Set to a positive number to enable rate limiting for debug messages (in seconds).")

--- Returns true when the `developer` convar is set to a value that enables debug output. Does NOT check realm or filter convars: use `GetDeveloperRealm` and `PrintDebug` for that.
---@realm shared
---@return boolean
function marauth.util:GetDeveloperMode()
    return developer:GetInt() >= 1
end

--- Returns the current debug realm mode, as set by the `marauth_debug_realm` convar.
---@realm shared
---@return string # "client", "server", "both", or "none"
function marauth.util:GetDeveloperRealm()
    local mode = debugRealm:GetInt()
    if ( mode == 3 ) then return "both" end
    if ( mode == 1 ) then return "client" end
    if ( mode == 2 ) then return "server" end

    return "none"
end

-- Joins a package into a single string for filter/rate-limit matching.
local function JoinArgs(args)
    local parts = {}
    for i = 1, #args do
        parts[i] = tostring(args[i])
    end

    return table.concat(parts, " ")
end

-- Filter gate: empty filter is always allowed; otherwise requires a substring match on at least one comma-separated keyword.
local function PassesDebugFilter(joined)
    local filterText = debugFilter:GetString()
    if ( filterText == "" ) then return true end

    local lowerJoined = string.lower(joined)
    local filters = string.Split(filterText, ",")
    for i = 1, #filters do
        local filter = string.Trim(filters[i])
        if ( filter != "" and string.find(lowerJoined, string.lower(filter), 1, true) ) then
            return true
        end
    end

    return false
end

local rateLimitTracker = {}

-- Rate-limit gate: returns true if the message should print and updates the tracker. A window of 0 disables the limiter.
local function PassesRateLimit(joined)
    local window = debugRateLimit:GetFloat()
    if ( window <= 0 ) then return true end

    local now = CurTime()
    local last = rateLimitTracker[joined]
    if ( last and ( now - last ) < window ) then
        return false
    end

    rateLimitTracker[joined] = now

    return true
end

--- Prints a debug message, gated behind developer mode and realm convars. Output is only produced when ALL of the following conditions are true: 1. The `developer` convar is ≥ 1 (set with `developer 1` in console). 2. `marauth_debug_realm` matches the current realm: `1` → client only, `2` → server only, `3` → both sides. 3. If `marauth_debug_filter` is non-empty, the message must contain at least one of its comma-separated keywords (case-insensitive substring match). 4. If `marauth_debug_rate_limit` is positive, the same message (by content key) can only be printed once within that many seconds: prevents log spam from code running every frame. Uses `MsgC` with `color_debug` (grey `Color(150, 150, 150)`). Returns nil silently when any gate condition prevents output.
---@realm shared
---@param ... any Values to include in the debug message.
---@return table|nil # The prepared argument array when printed, nil when gated.
function marauth.util:PrintDebug(...)
    if ( !self:GetDeveloperMode() ) then return end
    if ( self:GetDeveloperRealm() == "none" ) then return end

    local args = self:PreparePackage(...)
    local joined = JoinArgs(args)

    if ( !PassesDebugFilter(joined) ) then return end
    if ( !PassesRateLimit(joined) ) then return end

    Emit(PRINT_COLORS.debug, "[DEBUG]", args)

    return args
end
