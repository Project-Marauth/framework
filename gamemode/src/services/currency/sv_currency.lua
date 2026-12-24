---@class marauth.currency
--- Currency service: server-side helpers for spawning physical currency entities.
marauth.currency = marauth.currency or {}

--- Spawns a physical currency entity carrying the given amount at a position.
---@realm server
---@param amount number The amount of currency the entity holds; must be at least 1.
---@param pos Vector The world position to spawn the entity at.
---@param currencyClass string The currency class/type assigned to the entity.
---@param angs? Angle The spawn angles; defaults to angle_zero.
---@return Entity|nil The spawned currency entity, or nil on failure.
function marauth.currency:Spawn(amount, pos, currencyClass, angs)
    if ( !isnumber(amount) or amount < 1 ) then return end

    local currency = ents.Create("marauth_base_currency")
    if ( !IsValid(currency) ) then return end

    angs = angs or angle_zero

    currency:SetCurrencyClass(currencyClass)
    currency:SetCurrencyAmount(amount)
    currency:SetPos(pos)
    currency:SetAngles(angs)
    currency:Spawn()
    currency:Activate()

    return currency
end

--- Fires `OnCharacterCurrencyChanged(character, currencyType, value, previous, reason)` for a balance write. Watches the stored write rather than the mutators above it, so a balance moved by `/setchardata` or by a schema writing the key directly is reported exactly like one moved through `GiveCurrency`. `reason` is nil for those.
---@realm server
---@param character table The character whose data changed.
---@param key string Stored key that was written.
---@param value any The new value.
---@param previous any The value before the write.
function marauth.currency:OnStoredSyncVarChanged(character, key, value, previous)
    if ( !isstring(key) or string.sub(key, 1, 9) != "currency_" or !isnumber(value) ) then return end

    previous = tonumber(previous) or 0
    if ( previous == value ) then return end

    hook.Run("OnCharacterCurrencyChanged", character, string.sub(key, 10), value, previous, character.currencyReason)
end

hook.Add("CharacterStoredSyncVarChanged", "marauth.currency.changed", function(character, key, value, previous)
    marauth.currency:OnStoredSyncVarChanged(character, key, value, previous)
end)
