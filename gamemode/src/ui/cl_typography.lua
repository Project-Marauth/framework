---@class marauth.typography
--- Shared text treatments for the framework's cinematic-mono presentation: letterspaced headers and the staggered reveal cascade panels fade in with. Kept here rather than duplicated per panel so the credits tab, the character selection screen and anything else using the treatment stay visually identical.
marauth.typography = marauth.typography or {}

-- Seconds each panel's reveal takes, and the delay added per index so a column of panels cascades rather than popping in at once.
local REVEAL_DURATION = 0.35
local REVEAL_STAGGER = 0.04

--- Returns the uppercase codepoint for `code`, covering ASCII, Latin-1, Latin Extended-A, Greek and Cyrillic (including Ukrainian ґ). Codepoints without a simple uppercase form come back unchanged.
---@realm client
---@param code number Unicode codepoint.
---@return number upper Uppercase codepoint.
local function UpperCodepoint(code)
    if ( code < 0x80 ) then
        return ( code >= 0x61 and code <= 0x7A ) and code - 0x20 or code
    end

    if ( code >= 0xE0 and code <= 0xFE and code != 0xF7 ) then return code - 0x20 end
    if ( code == 0xFF ) then return 0x178 end

    if ( code >= 0x100 and code <= 0x17F ) then
        if ( code == 0x131 or code == 0x138 or code == 0x149 or code == 0x17F ) then return code end

        local bOddLower = ( code >= 0x139 and code <= 0x148 ) or ( code >= 0x179 and code <= 0x17E )
        if ( bOddLower ) then
            return code % 2 == 0 and code - 1 or code
        end

        return code % 2 == 1 and code - 1 or code
    end

    if ( code == 0x3C2 ) then return 0x3A3 end
    if ( code >= 0x3B1 and code <= 0x3CB ) then return code - 0x20 end
    if ( code >= 0x430 and code <= 0x44F ) then return code - 0x20 end
    if ( code >= 0x450 and code <= 0x45F ) then return code - 0x50 end
    if ( code >= 0x490 and code <= 0x4BF and code % 2 == 1 ) then return code - 1 end

    return code
end

--- Uppercases `text` per UTF-8 codepoint, so translated labels turn "öffnen" into "ÖFFNEN" where `string.upper` would leave the "ö". Invalid UTF-8 falls back to `string.upper`.
---@realm client
---@param text string
---@return string upper
function marauth.typography.Upper(text)
    if ( !utf8.len(text) ) then return string.upper(text) end

    local characters = {}

    for _, code in utf8.codes(text) do
        characters[#characters + 1] = utf8.char(UpperCodepoint(code))
    end

    return table.concat(characters)
end

--- Uppercases `text` and spreads its characters with single spaces (words end up double-spaced), the letterspacing treatment used by section headers, wordmarks and boxed-invert buttons. Works per UTF-8 codepoint so accented letters such as "ñ" stay whole; invalid UTF-8 falls back to the byte-wise treatment.
---@realm client
---@param text string The text to letterspace.
---@return string spaced The letterspaced text.
function marauth.typography.LetterSpace(text)
    if ( !utf8.len(text) ) then
        return string.Trim((string.gsub(string.upper(text), "(.)", "%1 ")))
    end

    local characters = {}

    for _, code in utf8.codes(text) do
        characters[#characters + 1] = utf8.char(UpperCodepoint(code))
    end

    return string.Trim(table.concat(characters, " "))
end

--- Stamps the panel's reveal start time from its position in the build order, staggering the fade-in cascade. Call once per panel as it is built, passing a zero-based counter.
---@realm client
---@param panel Panel The panel to stamp.
---@param index number Zero-based build-order index.
function marauth.typography.SetRevealIndex(panel, index)
    panel.fRevealStart = SysTime() + index * REVEAL_STAGGER
end

--- Returns the panel's smoothstepped reveal fraction in [0, 1]. Panels that were never stamped read as fully revealed, so a Paint guarded on this works whether or not the caller opted into the cascade.
---@realm client
---@param panel Panel The panel to query.
---@return number frac Reveal fraction.
function marauth.typography.GetRevealFrac(panel)
    if ( !panel.fRevealStart ) then return 1 end

    local frac = math.Clamp(( SysTime() - panel.fRevealStart ) / REVEAL_DURATION, 0, 1)

    return frac * frac * ( 3 - 2 * frac )
end
