if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["currency.default.singular"] = "доллар",
    ["currency.default.plural"] = "долларов",
    ["currency.default.amount.one"] = "{1} доллар",
    ["currency.default.amount.other"] = "{1} доллара",
    ["currency.default.amount.few"] = "{1} доллара",
    ["currency.default.amount.many"] = "{1} долларов",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Введите целое положительное количество кредитов.",
    ["currency.transfer.invalidRecipient"] = "Этот персонаж не может получать кредиты.",
    ["currency.transfer.busy"] = "Перевод уже выполняется.",
    ["currency.transfer.blocked"] = "Сейчас нельзя переводить кредиты.",
    ["currency.transfer.balances"] = "Балансы не позволяют выполнить этот перевод.",
    ["currency.transfer.sent"] = "Отправлено: {1}.",
    ["currency.transfer.failed"] = "Не удалось сохранить перевод. Кредиты не были переведены.",
})
