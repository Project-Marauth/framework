--- Releases currency mutation locks and flushes character saves deferred during the transaction.
---@param character table Locked character.
local function releaseCharacter(character)
    character.bAtomicCurrency = nil
    local callbacks = character.currencySaveCallbacks or {}
    character.currencySaveCallbacks = nil

    for i = 1, #callbacks do callbacks[i]() end
end

--- Atomically persists default-currency balances for two characters, publishing only after commit. Fires `CanPlayerTransferCurrency(client, sender, recipient, amount)` before anything is locked (client is nil when the sender is offline; return false and a reason to refuse). Both balances report through `OnCharacterCurrencyChanged`, then the pair fires `OnCurrencyTransferred(sender, recipient, amount)`.
---@param sender table Sending character.
---@param recipient table Receiving character.
---@param amount number Positive finite integer, bounded to the signed integer range.
---@param callback function Receives success and a player-facing result.
function marauth.currency:Transfer(sender, recipient, amount, callback)
    if ( !isnumber(amount) or amount != amount or amount < 1 or amount > 2147483647 or amount != math.floor(amount) ) then
        callback(false, "@currency.transfer.invalidAmount")
        return
    end

    if ( !istable(sender) or !istable(recipient) or sender == recipient or sender:GetID() <= 0 or recipient:GetID() <= 0 or sender.bBot or recipient.bBot ) then
        callback(false, "@currency.transfer.invalidRecipient")
        return
    end

    if ( sender.bAtomicCurrency or recipient.bAtomicCurrency ) then callback(false, "@currency.transfer.busy") return end

    local bAllowed, hookReason = hook.Run("CanPlayerTransferCurrency", sender:GetPlayer(), sender, recipient, amount)
    if ( bAllowed == false ) then
        callback(false, isstring(hookReason) and hookReason or "@currency.transfer.blocked")
        return
    end

    local balance = sender:GetCurrency()
    local otherBalance = recipient:GetCurrency()
    if ( !isnumber(balance) or !isnumber(otherBalance) or balance != balance or otherBalance != otherBalance or balance < amount or otherBalance < 0 or balance > 2147483647 or otherBalance > 2147483647 - amount ) then
        callback(false, "@currency.transfer.balances")
        return
    end

    sender.bAtomicCurrency = true
    recipient.bAtomicCurrency = true
    local senderData = table.Copy(sender.data or {})
    local recipientData = table.Copy(recipient.data or {})
    senderData.currency_default = balance - amount
    recipientData.currency_default = otherBalance + amount

    local tableName = marauth.database:Table("characters")
    marauth.database:Batch({
        {sql = "UPDATE `" .. tableName .. "` SET data = ? WHERE id = ?", parameters = {marauth.util:EncodeJSON(senderData), sender:GetID()}},
        {sql = "UPDATE `" .. tableName .. "` SET data = ? WHERE id = ?", parameters = {marauth.util:EncodeJSON(recipientData), recipient:GetID()}},
    }, function(_, bSuccess)
        if ( bSuccess ) then
            sender.currencyReason = "Transfer"
            recipient.currencyReason = "Transfer"
            sender:SetLocalStoredSyncVar("currency_default", balance - amount)
            recipient:SetLocalStoredSyncVar("currency_default", otherBalance + amount)
            sender.currencyReason = nil
            recipient.currencyReason = nil

            hook.Run("OnCurrencyTransferred", sender, recipient, amount)
        end

        releaseCharacter(sender)
        releaseCharacter(recipient)
        marauth.character:Save(sender)
        marauth.character:Save(recipient)
        callback(bSuccess, bSuccess and marauth.language:Pack("currency.transfer.sent", marauth.currency:Format(amount, true)) or "@currency.transfer.failed")
    end)
end
