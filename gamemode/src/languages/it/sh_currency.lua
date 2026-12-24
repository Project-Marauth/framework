if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["currency.default.singular"] = "dollaro",
    ["currency.default.plural"] = "dollari",
    ["currency.default.amount.one"] = "{1} dollaro",
    ["currency.default.amount.other"] = "{1} dollari",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Inserisci un importo intero positivo di crediti.",
    ["currency.transfer.invalidRecipient"] = "Quel personaggio non può ricevere crediti.",
    ["currency.transfer.busy"] = "Un trasferimento è già in corso.",
    ["currency.transfer.blocked"] = "Al momento non puoi trasferire crediti.",
    ["currency.transfer.balances"] = "I saldi non consentono quel trasferimento.",
    ["currency.transfer.sent"] = "Inviati {1}.",
    ["currency.transfer.failed"] = "Impossibile salvare il trasferimento. Nessun credito è stato spostato.",
})
