--- Records money: every balance a character's currency moves to, money handed between characters, and requisition orders paid for.
---@realm server

local logs = marauth.admin.logs

--- Records a balance moving, with the reason the framework gave for it.
---@realm server
---@param character table
---@param currency string
---@param value number
---@param previous number
---@param reason? string
function logs:OnBalanceLogged(character, currency, value, previous, reason)
    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.currency = currency
    payload.from = previous
    payload.to = value
    payload.amount = ( tonumber(value) or 0 ) - ( tonumber(previous) or 0 )
    payload.reason = isstring(reason) and self:ScrubText(reason) or "Character balance changed"
    self:Add("money_transaction", payload)
end

--- Records money handed from one character to another.
---@realm server
---@param sender table
---@param recipient table
---@param amount number
function logs:OnMoneyTransferLogged(sender, recipient, amount)
    if ( !self:IsTrackedCharacter(sender) or !self:IsTrackedCharacter(recipient) ) then return end

    local payload = self:AddCharacterTarget(self:CharacterRecord(sender), recipient)
    payload.amount = amount
    self:Add("money_transfer", payload)
end

--- Records a requisition order placed at a station.
---@realm server
---@param client Player
---@param entry table Catalogue entry.
function logs:OnRequisitionOrderedLogged(client, entry)
    if ( !self:IsHuman(client) or !istable(entry) ) then return end

    local payload = self:Snapshot(client)
    payload.itemId = entry.item
    payload.count = entry.count or 1
    payload.cost = entry.cost or 0
    self:Add("requisition_ordered", payload)
end

logs:Listen("OnCharacterCurrencyChanged", "economy.balance", function(character, currency, value, previous, reason)
    logs:OnBalanceLogged(character, currency, value, previous, reason)
end)

logs:Listen("OnCurrencyTransferred", "economy.transfer", function(sender, recipient, amount)
    logs:OnMoneyTransferLogged(sender, recipient, amount)
end)

logs:Listen("OnRequisitionStarted", "economy.requisition", function(client, station, entry)
    logs:OnRequisitionOrderedLogged(client, entry)
end)
