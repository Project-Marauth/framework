
--- Writes a balance through the stored sync var, naming why it moved for `OnCharacterCurrencyChanged`.
---@realm server
---@param character table The character whose balance moves.
---@param currencyType string The currency being written.
---@param value number The new balance.
---@param reason? string Why it moved, for logs.
local function writeBalance(character, currencyType, value, reason)
    character.currencyReason = isstring(reason) and reason or nil
    character:SetLocalStoredSyncVar("currency_" .. currencyType, value)
    character.currencyReason = nil
end

--- Gives the specified amount of currency to the character. Fires `CanCharacterGiveCurrency(character, amount, currencyType, reason)` before writing, return false to refuse.
---@realm server
---@param amount number The amount of currency to give.
---@param currencyType? string The type of currency to give; defaults to "default".
---@param reason? string Why it was given, passed to `OnCharacterCurrencyChanged`.
---@return boolean True if the currency was given successfully.
function marauth.character.meta:GiveCurrency(amount, currencyType, reason)
    if ( self.bAtomicCurrency ) then return false end

    currencyType = currencyType or "default"
    if ( !isstring(currencyType) or currencyType == "" ) then return false end
    if ( !marauth.currency.stored[currencyType] ) then return false end
    if ( type(amount) != "number" or amount != amount or math.abs(amount) == math.huge ) then return false end

    if ( hook.Run("CanCharacterGiveCurrency", self, amount, currencyType, reason) == false ) then return false end

    amount = math.abs(amount)
    writeBalance(self, currencyType, self:GetStoredSyncVar("currency_" .. currencyType, 0) + amount, reason)

    return true
end

--- Takes the specified amount of currency from the character. Fires `CanCharacterTakeCurrency(character, amount, currencyType, reason)` before writing, return false to refuse.
---@realm server
---@param amount number The amount of currency to take.
---@param currencyType? string The type of currency to take; defaults to "default".
---@param reason? string Why it was taken, passed to `OnCharacterCurrencyChanged`.
---@return boolean True if the currency was taken successfully.
function marauth.character.meta:TakeCurrency(amount, currencyType, reason)
    if ( self.bAtomicCurrency ) then return false end

    currencyType = currencyType or "default"
    if ( !isstring(currencyType) or currencyType == "" ) then return false end
    if ( !marauth.currency.stored[currencyType] ) then return false end
    if ( type(amount) != "number" or amount != amount or math.abs(amount) == math.huge ) then return false end

    if ( hook.Run("CanCharacterTakeCurrency", self, amount, currencyType, reason) == false ) then return false end

    amount = math.abs(amount)
    writeBalance(self, currencyType, math.max(0, self:GetStoredSyncVar("currency_" .. currencyType, 0) - amount), reason)

    return true
end

--- Sets the character's currency of the specified type to an exact amount.
---@realm server
---@param amount number The amount of currency to set.
---@param currencyType? string The type of currency to set; defaults to "default".
---@param reason? string Why it was set, passed to `OnCharacterCurrencyChanged`.
---@return boolean True if the currency was set successfully.
function marauth.character.meta:SetCurrency(amount, currencyType, reason)
    if ( self.bAtomicCurrency ) then return false end

    currencyType = currencyType or "default"
    if ( !isstring(currencyType) or currencyType == "" ) then return false end
    if ( !marauth.currency.stored[currencyType] ) then return false end
    if ( type(amount) != "number" or amount != amount or math.abs(amount) == math.huge ) then return false end

    amount = math.abs(amount)
    writeBalance(self, currencyType, amount, reason)

    return true
end
