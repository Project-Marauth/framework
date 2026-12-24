if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["currency.default.singular"] = "dólar",
    ["currency.default.plural"] = "dólares",
    ["currency.default.amount.one"] = "{1} dólar",
    ["currency.default.amount.other"] = "{1} dólares",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Digite um valor inteiro positivo de créditos.",
    ["currency.transfer.invalidRecipient"] = "Esse personagem não pode receber créditos.",
    ["currency.transfer.busy"] = "Já há uma transferência em andamento.",
    ["currency.transfer.blocked"] = "Você não pode transferir créditos agora.",
    ["currency.transfer.balances"] = "Os saldos não permitem essa transferência.",
    ["currency.transfer.sent"] = "Enviado {1}.",
    ["currency.transfer.failed"] = "Não foi possível salvar a transferência. Nenhum crédito foi movido.",
})
