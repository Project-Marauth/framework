--- Records listings going up, coming down, selling, being stolen and being confiscated, when the admin logs are installed. Only staff can read the logs, so none of this reaches the people a seller is hiding from.
---@realm server

--- Records one listing event with the actor, the item and, when there is one, the other party.
---@realm server
---@param id string Log type id.
---@param client Player Player who acted.
---@param definition table|nil Item definition of the lot.
---@param count number Items in the lot.
---@param other? Player The seller, for a sale, a theft or a confiscation.
---@param price? number Price of the lot.
---@param currency? string Currency the price was in.
---@param bDisplay? boolean The lot went up on show only, not for sale.
function marauth.marketing:RecordLog(id, client, definition, count, other, price, currency, bDisplay)
    local logs = marauth.admin and marauth.admin.logs
    if ( !istable(logs) or !logs:IsHuman(client) or !istable(definition) ) then return end

    local payload = logs:AddItem(logs:Snapshot(client), definition, count)
    payload.price = price
    payload.currency = currency
    payload.bDisplay = bDisplay == true or nil

    logs:AddTarget(payload, other)
    logs:Add(id, payload)
end

--- Installs the log listeners when the admin logs are installed. `admin` loads before this addon, so they install straight away; `OnSchemaLoaded` installs them again in case the logs only arrive with the schema.
---@realm server
function marauth.marketing:ListenForLogs()
    local logs = marauth.admin and marauth.admin.logs
    if ( !istable(logs) or !isfunction(logs.Listen) ) then return end

    logs:Listen("OnMarketingItemPlaced", "marketing.listed", function(client, _, definition, count, price, currency, bDisplay)
        marauth.marketing:RecordLog("market_listed", client, definition, count, nil, price, currency, bDisplay)
    end)

    logs:Listen("OnMarketingItemWithdrawn", "marketing.withdrawn", function(client, definition, count)
        marauth.marketing:RecordLog("market_withdrawn", client, definition, count)
    end)

    logs:Listen("OnMarketingItemPurchased", "marketing.sold", function(client, seller, definition, count, price, currency)
        marauth.marketing:RecordLog("market_sold", client, definition, count, seller, price, currency)
    end)

    logs:Listen("OnMarketingItemStolen", "marketing.stolen", function(client, seller, definition, count)
        marauth.marketing:RecordLog("market_stolen", client, definition, count, seller)
    end)

    logs:Listen("OnMarketingItemConfiscated", "marketing.confiscated", function(client, seller, definition, rows)
        marauth.marketing:RecordLog("market_confiscated", client, definition, #rows, seller)
    end)
end

hook.Add("OnSchemaLoaded", "marauth.marketing.logs", function()
    marauth.marketing:ListenForLogs()
end)

marauth.marketing:ListenForLogs()
