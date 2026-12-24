--- CHARACTER accessors for needs. Thin wrappers over `marauth.needs` so call sites read `character:GetNeed(MARAUTH_NEED_HUNGER)` rather than threading the service through, matching how the quiz and faction accessors are exposed in `services/character/sh_meta.lua`.
---@realm shared

local CHARACTER = marauth.character.meta

--- Returns the character's current level for `needID`, clamped into the need's range. Unset needs read as full.
---@realm shared
---@param needID string
---@return number level
function CHARACTER:GetNeed(needID)
    return marauth.needs:GetLevel(self, needID)
end

--- Returns the character's level for `needID` as a 0-1 fraction of its max.
---@realm shared
---@param needID string
---@return number fraction
function CHARACTER:GetNeedFraction(needID)
    return marauth.needs:GetFraction(self, needID)
end

--- Returns the character's severity tier for `needID`, one of the `MARAUTH_NEED_TIER_*` constants.
---@realm shared
---@param needID string
---@return string tier
function CHARACTER:GetNeedTier(needID)
    return marauth.needs:GetTier(self, needID)
end

if ( SERVER ) then
    --- Sets the character's level for `needID` outright. See `marauth.needs:SetLevel` for the persistence and networking behaviour.
    ---@realm server
    ---@param needID string
    ---@param value number
    ---@return boolean success
    function CHARACTER:SetNeed(needID, value)
        return marauth.needs:SetLevel(self, needID, value)
    end

    --- Adds `delta` to the character's level for `needID`. Negative values drain. This is what food and drink items call.
    ---@realm server
    ---@param needID string
    ---@param delta number
    ---@return boolean success
    function CHARACTER:ModifyNeed(needID, delta)
        return marauth.needs:Modify(self, needID, delta)
    end
end
