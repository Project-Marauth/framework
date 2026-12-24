if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["currency.default.singular"] = "dollar",
    ["currency.default.plural"] = "dollars",
    ["currency.default.amount.one"] = "{1} dollar",
    ["currency.default.amount.other"] = "{1} dollars",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Saisissez un montant entier positif de crédits.",
    ["currency.transfer.invalidRecipient"] = "Ce personnage ne peut pas recevoir de crédits.",
    ["currency.transfer.busy"] = "Un transfert est déjà en cours.",
    ["currency.transfer.blocked"] = "Vous ne pouvez pas transférer de crédits pour le moment.",
    ["currency.transfer.balances"] = "Les soldes ne permettent pas ce transfert.",
    ["currency.transfer.sent"] = "{1} envoyés.",
    ["currency.transfer.failed"] = "Le transfert n'a pas pu être enregistré. Aucun crédit n'a été déplacé.",
})
