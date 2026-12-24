local BUILDER = marauth.builder
local STRING_KEY_PREFIX = "__buildKey:"

--- Converts supported authored values into a lossless JSON representation.
---@param value any
---@param seen? table
---@return any
function BUILDER:EncodeValue(value, seen)
    if ( isvector(value) ) then
        return { __buildType = "vector", value.x, value.y, value.z }
    end

    if ( isangle(value) ) then
        return { __buildType = "angle", value.p, value.y, value.r }
    end

    if ( IsColor(value) ) then
        return { __buildType = "color", value.r, value.g, value.b, value.a }
    end

    if ( isnumber(value) ) then
        return value == value and math.abs(value) < math.huge and value or nil
    end

    if ( isstring(value) or isbool(value) ) then
        return value
    end

    if ( !istable(value) ) then
        return nil
    end

    seen = seen or {}
    if ( seen[value] ) then
        return nil
    end

    seen[value] = true

    local encoded = {}

    for key, child in pairs(value) do
        if ( isstring(key) or isnumber(key) ) then
            local encodedKey = key
            if ( isstring(key) and (tonumber(key) or string.StartWith(key, STRING_KEY_PREFIX)) ) then
                encodedKey = STRING_KEY_PREFIX .. key
            end

            encoded[encodedKey] = self:EncodeValue(child, seen)
        end
    end

    seen[value] = nil

    return encoded
end

--- Restores authored typed values after a JSON round trip.
---@param value any
---@return any
function BUILDER:DecodeValue(value)
    if ( !istable(value) ) then
        return value
    end

    if ( value.__buildType == "vector" ) then
        return Vector(value[1], value[2], value[3])
    end

    if ( value.__buildType == "angle" ) then
        return Angle(value[1], value[2], value[3])
    end

    if ( value.__buildType == "color" ) then
        return Color(value[1], value[2], value[3], value[4])
    end

    local decoded = {}

    for key, child in pairs(value) do
        local decodedKey = isstring(key) and string.StartWith(key, STRING_KEY_PREFIX) and string.sub(key, #STRING_KEY_PREFIX + 1) or key
        decoded[decodedKey] = self:DecodeValue(child)
    end

    return decoded
end

--- Returns whether two numbers are equal within the codec's relative tolerance.
---@param left number
---@param right number
---@return boolean
local function NumbersEqual(left, right)
    return left == right or math.abs(left - right) <= 1e-12 * math.max(1, math.abs(left), math.abs(right))
end

--- Returns whether two authored values are identical, including nested typed values. Vectors and angles are compared component by component, which matches comparing their encoded forms without building them: a whole-layout comparison used to allocate two tables for every position and angle in it.
---@param left any
---@param right any
---@return boolean
function BUILDER:ValuesEqual(left, right)
    if ( rawequal(left, right) ) then
        return true
    end

    if ( isnumber(left) and isnumber(right) ) then
        return NumbersEqual(left, right)
    end

    if ( isvector(left) and isvector(right) ) then
        return NumbersEqual(left.x, right.x) and NumbersEqual(left.y, right.y) and NumbersEqual(left.z, right.z)
    end

    if ( isangle(left) and isangle(right) ) then
        return NumbersEqual(left.p, right.p) and NumbersEqual(left.y, right.y) and NumbersEqual(left.r, right.r)
    end

    if ( isvector(left) or isangle(left) or IsColor(left) ) then
        return self:ValuesEqual(self:EncodeValue(left), self:EncodeValue(right))
    end

    if ( !istable(left) or !istable(right) ) then
        return left == right
    end

    for key, value in pairs(left) do
        if ( !self:ValuesEqual(value, right[key]) ) then
            return false
        end
    end

    for key in pairs(right) do
        if ( left[key] == nil ) then
            return false
        end
    end

    return true
end
