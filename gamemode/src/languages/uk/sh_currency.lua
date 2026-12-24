if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["currency.default.singular"] = "долар",
    ["currency.default.plural"] = "доларів",
    ["currency.default.amount.one"] = "{1} долар",
    ["currency.default.amount.other"] = "{1} долара",
    ["currency.default.amount.few"] = "{1} долари",
    ["currency.default.amount.many"] = "{1} доларів",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Введіть додатне ціле число кредитів.",
    ["currency.transfer.invalidRecipient"] = "Цей персонаж не може отримувати кредити.",
    ["currency.transfer.busy"] = "Переказ уже виконується.",
    ["currency.transfer.blocked"] = "Зараз ви не можете переказувати кредити.",
    ["currency.transfer.balances"] = "Баланси не дозволяють такий переказ.",
    ["currency.transfer.sent"] = "Надіслано {1}.",
    ["currency.transfer.failed"] = "Не вдалося зберегти переказ. Кредити не переміщено.",
})
