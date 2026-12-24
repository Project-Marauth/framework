if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["currency.default.singular"] = "dollar",
    ["currency.default.plural"] = "dollars",
    ["currency.default.amount.one"] = "{1} dollar",
    ["currency.default.amount.other"] = "{1} dollars",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Enter a positive whole amount of credits.",
    ["currency.transfer.invalidRecipient"] = "That character cannot receive credits.",
    ["currency.transfer.busy"] = "A transfer is already in progress.",
    ["currency.transfer.blocked"] = "You cannot transfer credits right now.",
    ["currency.transfer.balances"] = "The balances do not permit that transfer.",
    ["currency.transfer.sent"] = "Sent {1}.",
    ["currency.transfer.failed"] = "The transfer could not be saved. No credits were moved.",
})
