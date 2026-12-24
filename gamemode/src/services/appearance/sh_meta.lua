--- CHARACTER accessors for appearance. Thin wrappers over `marauth.appearance` so call sites read `character:GetHairStyle()` rather than threading the service through, matching how the needs and quiz accessors are exposed.
---@realm shared

local CHARACTER = marauth.character.meta

--- Returns the character's chosen hair submodel value, or 0 when unset. 0 is a real hairstyle on these models rather than a bald option, so an unset character reads as their model's default hair rather than as having none.
---@realm shared
---@return number style
function CHARACTER:GetHairStyle()
    return tonumber(self:GetStoredSyncVar(MARAUTH_DATA_HAIR, 0)) or 0
end

--- Returns the character's chosen beard submodel value, or 0 (clean-shaven) when unset.
---@realm shared
---@return number style
function CHARACTER:GetBeardStyle()
    return tonumber(self:GetStoredSyncVar(MARAUTH_DATA_BEARD, 0)) or 0
end

--- Returns the character's hair colour as a `Color`, or nil when unset. Rebuilt on every read because the JSON round-trip through `character.data` drops the metatable.
---@realm shared
---@return Color|nil
function CHARACTER:GetHairColor()
    return marauth.appearance:ToColor(self:GetStoredSyncVar(MARAUTH_DATA_HAIR_COLOR, nil))
end

--- Returns the character's eye-colour id, or nil when unset. The id selects which band of the model's face skins their `skin` is drawn from; it carries no appearance of its own.
---@realm shared
---@return string|nil
function CHARACTER:GetEyeColor()
    local id = self:GetStoredSyncVar(MARAUTH_DATA_EYE_COLOR, nil)

    return isstring(id) and id or nil
end

--- Returns the character's bust size, from -1 to 1, or 0 (the model's default shape) when unset.
---@realm shared
---@return number size
function CHARACTER:GetBustSize()
    return tonumber(self:GetStoredSyncVar(MARAUTH_DATA_BUST, 0)) or 0
end

if ( SERVER ) then
    --- Sets the character's hair style. See `marauth.appearance:SetHairStyle` for validation and persistence behaviour.
    ---@realm server
    ---@param value number
    ---@return boolean success
    function CHARACTER:SetHairStyle(value)
        return marauth.appearance:SetHairStyle(self, value)
    end

    --- Sets the character's beard style. Always fails on a model with no `beard` bodygroup.
    ---@realm server
    ---@param value number
    ---@return boolean success
    function CHARACTER:SetBeardStyle(value)
        return marauth.appearance:SetBeardStyle(self, value)
    end

    --- Sets the character's hair colour, which also tints their beard.
    ---@realm server
    ---@param value Color
    ---@return boolean success
    function CHARACTER:SetHairColor(value)
        return marauth.appearance:SetHairColor(self, value)
    end

    --- Sets the character's eye colour, moving their face skin into the matching band when needed.
    ---@realm server
    ---@param id string
    ---@return boolean success
    function CHARACTER:SetEyeColor(id)
        return marauth.appearance:SetEyeColor(self, id)
    end

    --- Sets the character's bust size. See `marauth.appearance:SetBustSize` for validation and persistence behaviour.
    ---@realm server
    ---@param value number
    ---@return boolean success
    function CHARACTER:SetBustSize(value)
        return marauth.appearance:SetBustSize(self, value)
    end
end
