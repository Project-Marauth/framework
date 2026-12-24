---@class marauth.util
--- Utility helpers used across the Marauth framework (printing, file handling, text utilities, etc.).

local DEFAULT_ENCODE_FALLBACK = "{}"

--- Serialises a Lua value to a JSON string. Wraps `util.TableToJSON` in `pcall` so a malformed input never propagates an error to the caller. Any failure mode (non-table input, encode error, empty result) returns `fallback` if supplied, otherwise the literal empty-object `"{}"`. Downstream callers can therefore rely on the result being a valid JSON string in all cases.
---@realm shared
---@param value any The value to encode. Non-table inputs always return `fallback`.
---@param fallback? string Value returned when encoding fails. Defaults to `"{}"`.
---@return string json The JSON-encoded string, or `fallback` on any failure.
function marauth.util:EncodeJSON(value, fallback)
    if ( fallback == nil ) then fallback = DEFAULT_ENCODE_FALLBACK end
    if ( !istable(value) ) then return fallback end

    local ok, encoded = pcall(util.TableToJSON, value)
    if ( !ok or !isstring(encoded) or encoded == "" ) then
        return fallback
    end

    return encoded
end

--- Parses a JSON string into a Lua table. Wraps `util.JSONToTable` in `pcall`. Returns `fallback` on any decode failure (nil/empty input, malformed JSON, non-table result). Pass an explicit `fallback` to choose the empty-state shape; omit to receive `nil`.
---@realm shared
---@param raw? string The JSON string to decode.
---@param fallback? any Value returned when decoding fails. Defaults to `nil`.
---@param bIgnoreLimits? boolean Lift the engine's 15,000-key parsing ceiling. Defaults to false.
---@param bIgnoreConversions? boolean Preserve numeric-looking string keys and authored values without engine conversions. Defaults to false.
---@return any decoded The decoded table, or `fallback` on failure.
function marauth.util:DecodeJSON(raw, fallback, bIgnoreLimits, bIgnoreConversions)
    if ( !isstring(raw) or raw == "" ) then
        return fallback
    end

    local ok, decoded = pcall(util.JSONToTable, raw, bIgnoreLimits == true, bIgnoreConversions == true)
    if ( !ok or !istable(decoded) ) then
        return fallback
    end

    return decoded
end
