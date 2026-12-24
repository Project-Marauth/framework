--- Need registry plus the shared read API. Registration and every getter live here so both realms resolve a need the same way; the drain tick, the mutators and the depletion effects are server-only and live in `sv_needs.lua`.
---@realm shared

-- Tier boundaries as a fraction of the need's max, ordered worst to best. `empty` is special-cased to an exact zero so a need sitting at a single point still reads as `critical` rather than `empty`: the difference matters, because `empty` is what the depletion effects key off.
local TIER_THRESHOLDS = {
    { tier = MARAUTH_NEED_TIER_CRITICAL, fraction = 0.15 },
    { tier = MARAUTH_NEED_TIER_LOW,      fraction = 0.35 },
    { tier = MARAUTH_NEED_TIER_FINE,     fraction = 1.00 },
}

-- Sorts the display array by `order`, falling back to id so the result is stable across boots rather than depending on `pairs` iteration.
local function rebuildOrder()
    local sorted = {}
    for _, need in pairs(marauth.needs.stored) do
        sorted[#sorted + 1] = need
    end

    table.sort(sorted, function(a, b)
        if ( a.order == b.order ) then return a.id < b.id end

        return a.order < b.order
    end)

    marauth.needs.sorted = sorted
end

--- Registers a need. Re-registering an existing id replaces it wholesale, so a reloaded file takes effect without duplicating the entry. Note that `decay` is expressed per real-time minute and is scaled to the tick interval by the server, so tuning a need never means knowing how often the tick runs.
---@realm shared
---@param id string Need id (lower_snake_case; the `MARAUTH_NEED_*` constants cover the shipped three).
---@param data table `{ name?, order?, max?, decay?, color?, icon?, labels?, OnDepleted? }`, `icon` being the line glyph its dial shows (see `marauth.glyph`).
---@return boolean success
function marauth.needs:Register(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[NEEDS] Register: missing or invalid id")
        return false
    end

    if ( !istable(data) ) then data = {} end

    self.stored[id] = {
        id          = id,
        name        = isstring(data.name) and data.name or id,
        order       = tonumber(data.order) or 50,
        max         = math.max(1, tonumber(data.max) or MARAUTH_NEED_DEFAULT_MAX),
        decay       = math.max(0, tonumber(data.decay) or 0),
        color       = IsColor(data.color) and data.color or MARAUTH_COLOR_GRAY_LIGHT,
        icon        = isstring(data.icon) and data.icon or nil,
        labels      = istable(data.labels) and data.labels or {},
        OnDepleted  = isfunction(data.OnDepleted) and data.OnDepleted or nil,
    }

    rebuildOrder()

    return true
end

--- Resolves a need definition by id.
---@realm shared
---@param id string
---@return table|nil need
function marauth.needs:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.stored[id]
end

--- Returns every registered need in display order. The array is rebuilt on registration, so callers may hold onto it for a frame but should not cache it across reloads.
---@realm shared
---@return table needs Array of need definitions.
function marauth.needs:GetAll()
    return self.sorted
end

--- True when the character's faction opts out of needs entirely: their meters never drain, depletion effects never fire, and food and drink do nothing for them. A faction opts out by setting `FACTION.bIgnoreNeeds = true` in its definition, which is what the non-human factions use.
---@realm shared
---@param character CHARACTER|nil
---@return boolean bIgnores
function marauth.needs:IsIgnored(character)
    if ( !istable(character) ) then return false end

    local faction = character:GetFactionTable()

    return istable(faction) and faction.bIgnoreNeeds == true
end

--- Reads a character's current level for `id`, clamped into range. An unset need reads as full rather than empty, so a character created before the need existed does not spawn starving.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number level
function marauth.needs:GetLevel(character, id)
    local need = self:Get(id)
    if ( !need or !istable(character) ) then return 0 end

    local stored = tonumber(character:GetStoredSyncVar(MARAUTH_DATA_NEED_PREFIX .. id, need.max)) or need.max

    return math.Clamp(stored, 0, need.max)
end

--- Reads a character's level as a 0-1 fraction of the need's max, which is what a bar wants to draw.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number fraction
function marauth.needs:GetFraction(character, id)
    local need = self:Get(id)
    if ( !need ) then return 0 end

    return self:GetLevel(character, id) / need.max
end

--- Maps a 0-1 fraction onto one of the `MARAUTH_NEED_TIER_*` severities.
---@realm shared
---@param fraction number
---@return string tier
function marauth.needs:GetTierForFraction(fraction)
    fraction = tonumber(fraction) or 0
    if ( fraction <= 0 ) then return MARAUTH_NEED_TIER_EMPTY end

    for i = 1, #TIER_THRESHOLDS do
        local threshold = TIER_THRESHOLDS[i]
        if ( fraction <= threshold.fraction ) then return threshold.tier end
    end

    return MARAUTH_NEED_TIER_FINE
end

--- Returns the character's current severity tier for `id`.
---@realm shared
---@param character CHARACTER
---@param id string
---@return string tier
function marauth.needs:GetTier(character, id)
    return self:GetTierForFraction(self:GetFraction(character, id))
end

--- Returns the display label for a need at a given tier, falling back to the need's name when the registration did not supply one.
---@realm shared
---@param id string
---@param tier string One of the `MARAUTH_NEED_TIER_*` constants.
---@return string label
function marauth.needs:GetLabel(id, tier)
    local need = self:Get(id)
    if ( !need ) then return "" end

    local label = need.labels[tier]
    if ( isstring(label) and label != "" ) then return marauth.language:Translate(label) end

    return marauth.language:Translate(need.name)
end

-- ---------------------------------------------------------------------------
-- Shipped needs
-- ---------------------------------------------------------------------------
--- Framework defaults drain in points per real-time minute while the character is alive and loaded; schemas can re-register a need to override its pacing.

--- A full hunger meter lasts six hours without food.
marauth.needs:Register(MARAUTH_NEED_HUNGER, {
    name  = "@needs.hunger",
    order = 10,
    color = MARAUTH_COLOR_HUNGER,
    icon  = "utensils",
    decay = 100 / 360,
    labels = {
        [MARAUTH_NEED_TIER_FINE]     = "@needs.hunger.fine",
        [MARAUTH_NEED_TIER_LOW]      = "@needs.hunger.low",
        [MARAUTH_NEED_TIER_CRITICAL] = "@needs.hunger.critical",
        [MARAUTH_NEED_TIER_EMPTY]    = "@needs.hunger.empty",
    },
})

--- A full thirst meter lasts five hours; drinks restoring 15-20 points cover 45-60 minutes of drain.
marauth.needs:Register(MARAUTH_NEED_THIRST, {
    name  = "@needs.thirst",
    order = 20,
    color = MARAUTH_COLOR_THIRST,
    icon  = "droplets",
    decay = 100 / 300,
    labels = {
        [MARAUTH_NEED_TIER_FINE]     = "@needs.thirst.fine",
        [MARAUTH_NEED_TIER_LOW]      = "@needs.thirst.low",
        [MARAUTH_NEED_TIER_CRITICAL] = "@needs.thirst.critical",
        [MARAUTH_NEED_TIER_EMPTY]    = "@needs.thirst.empty",
    },
})

--- Rest represents sleep rather than stamina; a full meter lasts six hours without recovery, and depletion never deals damage.
marauth.needs:Register(MARAUTH_NEED_ENERGY, {
    name  = "@needs.rest",
    order = 30,
    color = MARAUTH_COLOR_ENERGY,
    icon  = "moon",
    decay = 100 / 360,
    labels = {
        [MARAUTH_NEED_TIER_FINE]     = "@needs.rest.fine",
        [MARAUTH_NEED_TIER_LOW]      = "@needs.rest.low",
        [MARAUTH_NEED_TIER_CRITICAL] = "@needs.rest.critical",
        [MARAUTH_NEED_TIER_EMPTY]    = "@needs.rest.empty",
    },
})
