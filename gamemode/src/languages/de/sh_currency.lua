if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["currency.default.singular"] = "Dollar",
    ["currency.default.plural"] = "Dollar",
    ["currency.default.amount.one"] = "{1} Dollar",
    ["currency.default.amount.other"] = "{1} Dollar",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Gib einen positiven ganzzahligen Betrag an Credits ein.",
    ["currency.transfer.invalidRecipient"] = "Dieser Charakter kann keine Credits empfangen.",
    ["currency.transfer.busy"] = "Eine Überweisung läuft bereits.",
    ["currency.transfer.blocked"] = "Du kannst gerade keine Credits überweisen.",
    ["currency.transfer.balances"] = "Die Kontostände erlauben diese Überweisung nicht.",
    ["currency.transfer.sent"] = "{1} gesendet.",
    ["currency.transfer.failed"] = "Die Überweisung konnte nicht gespeichert werden. Es wurden keine Credits bewegt.",
})
