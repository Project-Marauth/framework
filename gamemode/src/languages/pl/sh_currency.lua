if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["currency.default.singular"] = "dolar",
    ["currency.default.plural"] = "dolarów",
    ["currency.default.amount.one"] = "{1} dolar",
    ["currency.default.amount.other"] = "{1} dolara",
    ["currency.default.amount.few"] = "{1} dolary",
    ["currency.default.amount.many"] = "{1} dolarów",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Wpisz dodatnią liczbę całkowitą kredytów.",
    ["currency.transfer.invalidRecipient"] = "Ta postać nie może otrzymać kredytów.",
    ["currency.transfer.busy"] = "Przelew jest już w toku.",
    ["currency.transfer.blocked"] = "Nie możesz teraz przelewać kredytów.",
    ["currency.transfer.balances"] = "Stan kont nie pozwala na ten przelew.",
    ["currency.transfer.sent"] = "Wysłano {1}.",
    ["currency.transfer.failed"] = "Nie udało się zapisać przelewu. Żadne kredyty nie zostały przeniesione.",
})
