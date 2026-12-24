if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["currency.default.singular"] = "dolar",
    ["currency.default.plural"] = "dolar",
    ["currency.default.amount.one"] = "{1} dolar",
    ["currency.default.amount.other"] = "{1} dolar",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "Pozitif, tam bir kredi miktarı girin.",
    ["currency.transfer.invalidRecipient"] = "Bu karakter kredi alamaz.",
    ["currency.transfer.busy"] = "Zaten devam eden bir aktarım var.",
    ["currency.transfer.blocked"] = "Şu anda kredi aktaramazsınız.",
    ["currency.transfer.balances"] = "Bakiyeler bu aktarıma izin vermiyor.",
    ["currency.transfer.sent"] = "{1} gönderildi.",
    ["currency.transfer.failed"] = "Aktarım kaydedilemedi. Hiçbir kredi taşınmadı.",
})
