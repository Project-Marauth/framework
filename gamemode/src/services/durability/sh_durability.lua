--- Item condition, resolved. The registry half of durability: which items wear, how much condition they hold, what a given wear context costs them, and how a stored number reads back as a tier, a label and a colour. Every answer here is realm-agnostic so the inventory UI and the server-side mutators cannot disagree about what a row is worth; the mutators live in `sv_durability.lua` and the client's mirror of the stored values in `cl_durability.lua`.
---@realm shared

-- Tier to colour, resolved through `GetColor`. Kept beside the tier vocabulary rather than in the panels that draw it, so the inventory grid, the inspect panel and anything a schema adds later cannot drift apart on what "worn" looks like.
local TIER_COLORS = {
    [MARAUTH_DURABILITY_TIER_BROKEN]   = MARAUTH_COLOR_DURABILITY_BROKEN,
    [MARAUTH_DURABILITY_TIER_RUINED]   = MARAUTH_COLOR_DURABILITY_RUINED,
    [MARAUTH_DURABILITY_TIER_WORN]     = MARAUTH_COLOR_DURABILITY_WORN,
    [MARAUTH_DURABILITY_TIER_USED]     = MARAUTH_COLOR_DURABILITY_USED,
    [MARAUTH_DURABILITY_TIER_PRISTINE] = MARAUTH_COLOR_DURABILITY_PRISTINE,
}

--- Whether item condition is switched on for this server. Everything else in the service answers as though nothing wears when this is false, so one flag disables the mechanic without any call site having to check for it.
---@realm shared
---@return boolean bEnabled
function marauth.durability:IsEnabled()
    return MARAUTH_CONFIG_DURABILITY != false
end

--- Whether rows of this item definition carry a condition at all. An item opts out outright with `ITEM.noDurability = true` (inherited, so a base can opt out a whole family); otherwise it is tracked when it either states something about durability or is the kind of thing that can be worked: equipment, apparel, or a Use verb whose item survives being used. Everything else (food, materials, documents, currency, anything consumed on use) never gets a condition, because a number that only ever reads full is noise on the panel and a column in the database nobody reads.
---@realm shared
---@param definition table|nil An item registry definition.
---@return boolean bTracked
function marauth.durability:IsTracked(definition)
    if ( !self:IsEnabled() ) then return false end
    if ( !istable(definition) ) then return false end
    if ( definition.noDurability == true ) then return false end

    if ( rawget(definition, "isBase") == true ) then return false end

    if ( tonumber(definition.maxDurability) ) then return true end
    if ( istable(definition.durabilityCosts) ) then return true end
    if ( isfunction(definition.GetDurabilityCost) ) then return true end

    for _, field in pairs(MARAUTH_DURABILITY_COST_FIELDS) do
        if ( tonumber(definition[field]) ) then return true end
    end

    if ( isstring(definition.equipSlot) ) then return true end
    if ( isstring(definition.apparelSlot) ) then return true end
    if ( isfunction(definition.OnUse) and definition.consumeOnUse == false ) then return true end

    return false
end

--- Returns the condition an untouched row of this item starts at, which is also its ceiling. Defaults to `MARAUTH_DURABILITY_MAX`; an item declaring `ITEM.maxDurability` simply holds more of the same points, so every fraction in the system is still `value / max`.
---@realm shared
---@param definition table|nil An item registry definition.
---@return number max Always at least 1.
function marauth.durability:GetMax(definition)
    local max = tonumber(istable(definition) and definition.maxDurability or nil)
    if ( !max or max <= 0 ) then return MARAUTH_DURABILITY_MAX end

    return max
end

--- Resolves what one unit of work in `context` costs this item, in condition points. Four sources are consulted in order, first answer winning: a `function ITEM:GetDurabilityCost(context, client, rowID)` on the definition (return nil to fall through to the declarations below), the `ITEM.durabilityCosts` map, the single-context shorthand field named by `MARAUTH_DURABILITY_COST_FIELDS` (e.g. `ITEM.durabilityLossOnUse`), and finally the framework default for that context. An untracked item costs nothing in every context, so callers never need to test both.
---@realm shared
---@param definition table|nil An item registry definition.
---@param context string A `MARAUTH_DURABILITY_CONTEXT_*` value, or any string a schema has invented.
---@param client? Player The player doing the work, when there is one. Passed through to the item's own resolver.
---@param rowID? number The row being worked. Passed through to the item's own resolver.
---@return number cost Condition points, never negative.
function marauth.durability:GetCost(definition, context, client, rowID)
    if ( !self:IsTracked(definition) ) then return 0 end
    if ( !isstring(context) or context == "" ) then return 0 end

    if ( isfunction(definition.GetDurabilityCost) ) then
        local resolved = definition:GetDurabilityCost(context, client, rowID)
        if ( resolved != nil ) then return math.max(0, tonumber(resolved) or 0) end
    end

    local costs = definition.durabilityCosts
    if ( istable(costs) ) then
        local declared = tonumber(costs[context])
        if ( declared ) then return math.max(0, declared) end
    end

    local field = MARAUTH_DURABILITY_COST_FIELDS[context]
    if ( field ) then
        local shorthand = tonumber(definition[field])
        if ( shorthand ) then return math.max(0, shorthand) end
    end

    return math.max(0, tonumber(MARAUTH_DURABILITY_DEFAULT_COSTS[context]) or 0)
end

--- Returns the wear context an item's Use verb charges. Defaults to `MARAUTH_DURABILITY_CONTEXT_USE`; a lockpick or a welder declares `ITEM.durabilityContext = MARAUTH_DURABILITY_CONTEXT_TOOL` so its uses are priced as tool work without the item having to resolve its own costs.
---@realm shared
---@param definition table|nil An item registry definition.
---@return string context
function marauth.durability:GetUseContext(definition)
    local context = istable(definition) and definition.durabilityContext or nil
    if ( !isstring(context) or context == "" ) then return MARAUTH_DURABILITY_CONTEXT_USE end

    return context
end

--- Reads the condition stored against a row, or nil when the row holds none. Nil is the normal state for the great majority of rows: the value is only written once something has actually worn the row down, so nil means "untouched or untracked" and never "missing". Realm-aware: the server reads the authoritative row cache, the client reads the mirror the server pushed it.
---@realm shared
---@param rowID number marauth_items.id of the row.
---@return number|nil condition
function marauth.durability:Get(rowID)
    rowID = tonumber(rowID)
    if ( !rowID or rowID <= 0 ) then return nil end

    if ( SERVER ) then
        return tonumber(marauth.item.row:GetData(rowID)[MARAUTH_DATA_DURABILITY])
    end

    return tonumber(self.values[rowID])
end

--- Whether a row is broken. Zero is the only broken state and only `:Break` ever writes it, so this needs neither the item definition nor the owning character to answer, and answers the same on both realms.
---@realm shared
---@param rowID number marauth_items.id of the row.
---@return boolean bBroken
function marauth.durability:IsBroken(rowID)
    local value = self:Get(rowID)
    if ( value == nil ) then return false end

    return value <= MARAUTH_DURABILITY_BROKEN
end

--- Resolves a row's condition against its item's ceiling, filling in a full bar for a row that has never been worn. Returns nil for anything the system does not track, which is what callers should branch on before drawing or charging.
---@realm shared
---@param rowID number marauth_items.id of the row.
---@param definition table The row's item definition. Required on the client, where there is no row cache to resolve it from; optional on the server.
---@return number|nil condition Current points, clamped into range.
---@return number|nil max The item's ceiling.
---@return number|nil fraction `condition / max`, in `[0, 1]`.
function marauth.durability:Resolve(rowID, definition)
    if ( !istable(definition) and SERVER ) then
        definition = marauth.item.row:GetDefinition(rowID)
    end

    if ( !self:IsTracked(definition) ) then return nil, nil, nil end

    local max = self:GetMax(definition)
    local value = math.Clamp(self:Get(rowID) or max, MARAUTH_DURABILITY_BROKEN, max)

    return value, max, value / max
end

--- Returns the `MARAUTH_DURABILITY_TIER_*` band a condition fraction falls in. Zero and below is always broken; everything else is banded by `MARAUTH_DURABILITY_TIER_BANDS`.
---@realm shared
---@param fraction number Condition as a fraction of the item's maximum.
---@return string tier
function marauth.durability:GetTier(fraction)
    fraction = tonumber(fraction) or 0
    if ( fraction <= 0 ) then return MARAUTH_DURABILITY_TIER_BROKEN end

    for i = 1, #MARAUTH_DURABILITY_TIER_BANDS do
        local band = MARAUTH_DURABILITY_TIER_BANDS[i]
        if ( fraction >= band.floor ) then return band.tier end
    end

    return MARAUTH_DURABILITY_TIER_RUINED
end

--- Returns the display name for a tier, e.g. `"Worn"`. Falls back to the raw tier id so a schema band that never registered a label still reads as words rather than as nothing.
---@realm shared
---@param tier string A `MARAUTH_DURABILITY_TIER_*` value.
---@return string label
function marauth.durability:GetTierLabel(tier)
    local label = MARAUTH_DURABILITY_TIER_LABELS[tier]
    if ( isstring(label) and label != "" ) then return marauth.language:Translate(label) end

    return tostring(tier)
end

--- Returns the colour a condition fraction is drawn in.
---@realm shared
---@param fraction number Condition as a fraction of the item's maximum.
---@return Color color
function marauth.durability:GetColor(fraction)
    return TIER_COLORS[self:GetTier(fraction)] or MARAUTH_COLOR_DURABILITY_PRISTINE
end

--- Whether an item contributes any protection for `hitgroup`, under either of the two ways a definition may phrase it (`damageReduction` / `hitGroupReduction` as an additive share removed, `hitGroupMultiplier` as the share that still lands), or, given a row on the server, through `GetItemRowDamageReduction` for that row alone. Used to decide which worn and equipped pieces a hit is actually charged against, so a helmet is not worn down by a shot to the leg.
---@realm shared
---@param definition table|nil An item registry definition.
---@param hitgroup number HITGROUP_* enum.
---@param rowID? number The worn or equipped row, to ask about protection stored on it.
---@return boolean bProtects
function marauth.durability:ProtectsHitgroup(definition, hitgroup, rowID)
    if ( !istable(definition) ) then return false end

    if ( SERVER and rowID and ( tonumber(hook.Run("GetItemRowDamageReduction", definition, rowID, hitgroup)) or 0 ) > 0 ) then return true end

    local apparel = definition.damageReduction
    if ( istable(apparel) and tonumber(apparel[hitgroup]) ) then return true end

    local armor = definition.hitGroupReduction
    if ( istable(armor) and tonumber(armor[hitgroup]) ) then return true end

    local scales = definition.hitGroupMultiplier
    if ( istable(scales) and tonumber(scales[hitgroup]) ) then return true end

    return false
end
