---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

--- Returns the surface data table for a named physics surface material, as defined in `scripts/surfaceproperties.txt` (e.g. `"concrete"`, `"metal"`, `"wood"`). Returns nil when the name is not registered or `surfaceName` is nil.
---@realm shared
---@param surfaceName string The physics surface material name to look up.
---@return table|nil data The surface data table, or nil if the name is unknown.
function marauth.util:GetSurfaceDataViaName(surfaceName)
    if ( !surfaceName ) then return nil end

    local idx = util.GetSurfaceIndex(surfaceName)
    if ( idx == 0 ) then return nil end

    return util.GetSurfaceData(idx)
end

--- Returns the surface data table for the surface a trace hit, read from `tr.SurfaceProps`. Returns nil when the trace is nil, missed, or hit no valid surface.
---@realm shared
---@param tr table A trace result as returned by `util.TraceLine` or similar.
---@return table|nil data The surface data table, or nil if the trace missed or has no valid surface properties.
function marauth.util:GetSurfaceDataViaTrace(tr)
    if ( !tr or !tr.Hit ) then return nil end
    if ( !tr.SurfaceProps or tr.SurfaceProps == 0 ) then return nil end

    return util.GetSurfaceData(tr.SurfaceProps)
end

--- Registers a named sound script through `sound.Add` and precaches it, so it can be played with `Entity:EmitSound(name)`. `path` may be a table of files, one picked at random per emission, and `pitch` may be a `{ min, max }` range. Prints an error and returns false when `name` or `path` is invalid.
---@realm shared
---@param name string The sound script identifier (e.g. `"marauth.ui.click"`). Use namespaced names to avoid collisions with other addons.
---@param path string|table The sound file path(s) relative to `sound/` (e.g. `"buttons/button14.wav"`).
---@param volume? number Volume scalar from 0 to 1. Default: 1.
---@param pitch? number|table Fixed pitch percent, or a `{ min, max }` range. Default: 100.
---@param channel? number Sound channel constant (`CHAN_*`). Default: `CHAN_AUTO`.
---@param level? number Sound propagation level in dB. Default: 75.
---@return boolean bRegistered True on successful registration, false on invalid input.
function marauth.util:AddSound(name, path, volume, pitch, channel, level)
    if ( !isstring(name) or name == "" ) then
        self:PrintError("AddSound: invalid name")
        return false
    end

    if ( !( isstring(path) or istable(path) ) ) then
        self:PrintError("AddSound: invalid path for sound '" .. name .. "'")
        return false
    end

    volume = tonumber(volume) or 1.0
    channel = channel or CHAN_AUTO
    level = tonumber(level) or 75
    pitch = pitch or 100

    sound.Add({
        name = name,
        channel = channel,
        volume = volume,
        level = level,
        pitch = pitch,
        sound = path
    })

    util.PrecacheSound(name)

    return true
end


--- Scores how well `needle` matches `haystack`, returning a higher number for a better match or `nil` when there is no match at all.
---
--- The match is case-insensitive and progressively looser: an exact hit beats a contiguous substring (earlier and prefix positions score highest), which in turn beats a scattered subsequence (every needle character appearing in order, rewarding adjacency and penalising gaps). An empty needle matches everything with a neutral score so callers can use it for "show all". Intended for fuzzy autocomplete / search lists (commands, items, players) where a strict prefix filter would feel too rigid.
---@realm shared
---@param needle string The text the user typed.
---@param haystack string The candidate string to score against.
---@return number|nil score Relative match quality (higher is better), or nil when `needle` is not a subsequence of `haystack`.
function marauth.util:FuzzyMatch(needle, haystack)
    if ( !isstring(needle) or !isstring(haystack) ) then return nil end

    needle = string.lower(needle)
    haystack = string.lower(haystack)

    if ( needle == "" ) then return 0 end
    if ( needle == haystack ) then return 1000 end

    local startPos = string.find(haystack, needle, 1, true)
    if ( startPos ) then
        local score = 500 - (startPos - 1) * 10
        if ( startPos == 1 ) then score = score + 200 end
        return score
    end

    local hIndex = 1
    local score = 0
    local lastMatch = 0
    for i = 1, #needle do
        local ch = string.sub(needle, i, i)
        local found = string.find(haystack, ch, hIndex, true)
        if ( !found ) then return nil end

        if ( lastMatch != 0 and found == lastMatch + 1 ) then
            score = score + 15
        end

        score = score - (found - hIndex)
        lastMatch = found
        hIndex = found + 1
    end

    return score
end
