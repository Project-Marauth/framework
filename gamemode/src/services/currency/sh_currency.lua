---@class marauth.currency
--- Currency service: formatting helpers and the registry of currency types.
marauth.currency = marauth.currency or {}
marauth.currency.stored = marauth.currency.stored or {
    ["default"] = {
        singular = "@currency.default.singular",
        plural = "@currency.default.plural",
        symbol = "$"
    }
}

--- Balances are owner-only: a character's own player is told about every `currency_*` key, nobody else ever receives one.
marauth.character:RegisterPrivateData("currency_", true)

--- Formats a numeric amount as a currency string, optionally with the symbol.
---@realm shared
---@param num number The amount to format.
---@param bSymbol boolean Whether to prefix the symbol instead of appending the singular/plural name. Without it, a currency whose `singular` is a phrase reference `@<stem>.singular` reads from the counted family `<stem>.amount` when one exists, so languages with several plural forms read right.
---@param currencyType? string The currency type key; defaults to "default".
---@return string The formatted currency string.
function marauth.currency:Format(num, bSymbol, currencyType)
    currencyType = currencyType or "default"
    local currency = self.stored[currencyType] or self.stored["default"]

    if ( bSymbol ) then return marauth.language:Get("currency.format.symbol", currency.symbol or "", num) end

    local singular = currency.singular
    local stem = isstring(singular) and string.match(singular, "^@(.+)%.singular$")
    if ( stem and marauth.language:Exists(stem .. ".amount.other") ) then
        return marauth.language:GetPlural(stem .. ".amount", num)
    end

    local unit = marauth.language:Translate(num != 1 and currency.plural or currency.singular)

    return marauth.language:Get("currency.format.unit", num, unit)
end
