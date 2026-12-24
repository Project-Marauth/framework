if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["currency.default.singular"] = "美元",
    ["currency.default.plural"] = "美元",
    ["currency.default.amount.one"] = "{1} 美元",
    ["currency.default.amount.other"] = "{1} 美元",
    ["currency.format.symbol"] = "{1}{2}",
    ["currency.format.unit"] = "{1} {2}",
    ["currency.transfer.invalidAmount"] = "请输入一个正整数的信用点数量。",
    ["currency.transfer.invalidRecipient"] = "该角色无法接收信用点。",
    ["currency.transfer.busy"] = "已有一笔转账正在进行。",
    ["currency.transfer.blocked"] = "你目前无法转移信用点。",
    ["currency.transfer.balances"] = "余额不允许进行该笔转账。",
    ["currency.transfer.sent"] = "已发送 {1}。",
    ["currency.transfer.failed"] = "无法保存该笔转账。没有任何信用点被转移。",
})
