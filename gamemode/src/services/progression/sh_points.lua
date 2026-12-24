--- Point-pool registry and the shared read API. A pool is a clamped integer balance with optional named tiers: a loyalty rating, a rank currency and an augmentation budget are the same object with different numbers on it, so they share one implementation. Writes are server-only and live in `sv_progression.lua`.
---@realm shared

local POINTS = marauth.progression.points

-- Sorts the display array by `order`, falling back to id so the result is stable across boots rather than depending on `pairs` iteration.
local function rebuildOrder()
    local sorted = {}
    for _, pool in pairs(POINTS.stored) do
        sorted[#sorted + 1] = pool
    end

    table.sort(sorted, function(a, b)
        if ( a.order == b.order ) then return a.id < b.id end

        return a.order < b.order
    end)

    POINTS.sorted = sorted
end

-- Normalizes a tier list: drops malformed entries, defaults the threshold to zero and sorts ascending so a lookup can walk backwards and take the first match.
local function normalizeTiers(tiers)
    local results = {}
    if ( !istable(tiers) ) then return results end

    for i = 1, #tiers do
        local tier = tiers[i]
        if ( !istable(tier) ) then continue end

        tier.id = isstring(tier.id) and tier.id or ("tier" .. i)
        tier.name = isstring(tier.name) and tier.name or tier.id
        tier.threshold = math.max(0, math.floor(tonumber(tier.threshold) or 0))
        results[#results + 1] = tier
    end

    table.sort(results, function(a, b) return a.threshold < b.threshold end)

    for i = 1, #results do
        results[i].index = i
    end

    return results
end

--- Registers a point pool. Re-registering an existing id replaces it wholesale, so a reloaded config file takes effect without duplicating the entry. Tiers are optional: a pool without them is a plain counter, which is all a rank currency needs.
---@realm shared
---@param id string Pool id (lower_snake_case; this is what the staff commands and `CHARACTER:GetPoints` take).
---@param data table `{ name?, label?, description?, order?, max?, default?, icon?, color?, tiers? }` where each tier is `{ id, name, threshold, color?, ... }` and may carry any extra fields the schema wants to read back through `GetTier`.
---@return boolean success
function POINTS:Register(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[PROGRESSION] Points Register: missing or invalid id")
        return false
    end

    if ( !istable(data) ) then data = {} end

    self.stored[id] = {
        id          = id,
        name        = isstring(data.name) and data.name or id,
        label       = isstring(data.label) and data.label or "@progression.points.label",
        description = isstring(data.description) and data.description or "",
        order       = tonumber(data.order) or 50,
        max         = math.max(0, math.floor(tonumber(data.max) or 0)),
        default     = math.max(0, math.floor(tonumber(data.default) or 0)),
        icon        = data.icon,
        color       = IsColor(data.color) and data.color or MARAUTH_COLOR_GRAY_LIGHT,
        tiers       = normalizeTiers(data.tiers),
    }

    rebuildOrder()

    return true
end

--- Resolves a pool definition by id.
---@realm shared
---@param id string
---@return table|nil pool
function POINTS:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.stored[id]
end

--- Returns every registered pool in display order.
---@realm shared
---@return table pools
function POINTS:GetAll()
    return self.sorted
end

--- Reads a character's balance in a pool, clamped into range. Unset values use the pool's configured default. A pool registered with `max = 0` is uncapped.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number value
function POINTS:GetValue(character, id)
    local pool = self:Get(id)
    if ( !pool or !istable(character) ) then return 0 end

    local stored = math.max(0, math.floor(tonumber(character:GetStoredSyncVar(MARAUTH_DATA_POINTS_PREFIX .. id, pool.default)) or pool.default))
    if ( pool.max > 0 ) then return math.min(stored, pool.max) end

    return stored
end

--- Resolves a raw balance to the tier it falls in: the highest tier whose threshold it has reached. Returns nil for a pool with no tiers, or when the balance sits below even the first threshold.
---@realm shared
---@param id string
---@param value number
---@return table|nil tier
function POINTS:GetTierFor(id, value)
    local pool = self:Get(id)
    if ( !pool ) then return nil end

    value = math.max(0, tonumber(value) or 0)

    local match = nil
    for i = 1, #pool.tiers do
        if ( pool.tiers[i].threshold > value ) then break end

        match = pool.tiers[i]
    end

    return match
end

--- The character's current tier in a pool. This is the table the schema registered, so any extra fields it hung on the tier (a pay bonus, a ration item) come back with it.
---@realm shared
---@param character CHARACTER
---@param id string
---@return table|nil tier
function POINTS:GetTier(character, id)
    return self:GetTierFor(id, self:GetValue(character, id))
end

--- The tier above the character's current one, which is what a bar fills toward. Nil at the top tier or on a pool with no tiers.
---@realm shared
---@param character CHARACTER
---@param id string
---@return table|nil tier
function POINTS:GetNextTier(character, id)
    local pool = self:Get(id)
    if ( !pool ) then return nil end

    local value = self:GetValue(character, id)
    for i = 1, #pool.tiers do
        if ( pool.tiers[i].threshold > value ) then return pool.tiers[i] end
    end

    return nil
end

--- Progress from the current tier's threshold to the next one, as the 0-1 fraction a bar draws. Reads 1 at the top tier and on a pool with no tiers, where there is nothing left to fill toward.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number fraction
function POINTS:GetTierFraction(character, id)
    local nextTier = self:GetNextTier(character, id)
    if ( !nextTier ) then return 1 end

    local value = self:GetValue(character, id)
    local current = self:GetTier(character, id)
    local floor = current and current.threshold or 0

    local span = nextTier.threshold - floor
    if ( span <= 0 ) then return 1 end

    return math.Clamp((value - floor) / span, 0, 1)
end
