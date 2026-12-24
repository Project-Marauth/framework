--- Returns whether the character has at least the specified amount of currency.
---@realm shared
---@param amount number The amount of currency to check for.
---@param currencyType? string The type of currency to check; defaults to "default".
---@return boolean True if the character has the specified amount of currency.
function marauth.character.meta:HasCurrency(amount, currencyType)
    if ( self.bAtomicCurrency ) then return false end

    currencyType = currencyType or "default"
    if ( !isstring(currencyType) or currencyType == "" ) then return false end
    if ( !marauth.currency.stored[currencyType] ) then return false end
    if ( type(amount) != "number" ) then return false end

    amount = math.abs(amount)

    return self:GetStoredSyncVar("currency_" .. currencyType, 0) >= amount
end

--- Gets the amount of the specified currency the character has.
---@realm shared
---@param currencyType? string The type of currency to get; defaults to "default".
---@return number|nil The amount of currency the character has, or nil if the type is invalid.
function marauth.character.meta:GetCurrency(currencyType)
    currencyType = currencyType or "default"
    if ( !isstring(currencyType) or currencyType == "" ) then return nil end
    if ( !marauth.currency.stored[currencyType] ) then return nil end

    return self:GetStoredSyncVar("currency_" .. currencyType, 0)
end
