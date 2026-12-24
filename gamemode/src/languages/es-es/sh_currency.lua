if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["currency.default.singular"] = "dólar",
    ["currency.default.plural"] = "dólares",
    ["currency.default.amount.one"] = "{1} dólar",
    ["currency.default.amount.other"] = "{1} dólares",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Introduce una cantidad entera y positiva de créditos.",
    ["currency.transfer.invalidRecipient"] = "Ese personaje no puede recibir créditos.",
    ["currency.transfer.busy"] = "Ya hay una transferencia en curso.",
    ["currency.transfer.blocked"] = "No puedes transferir créditos en este momento.",
    ["currency.transfer.balances"] = "Los saldos no permiten esa transferencia.",
    ["currency.transfer.sent"] = "Enviado {1}.",
    ["currency.transfer.failed"] = "No se ha podido guardar la transferencia. No se ha movido ningún crédito.",
})
