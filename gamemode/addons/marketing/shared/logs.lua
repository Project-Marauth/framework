--- In-game log types for listings, registered when the admin logs are installed. They belong to this addon and have no counterpart in the website's catalogue yet. Money changing hands in a sale is recorded on its own as a balance change, with the sale as its reason.
---@realm shared

--- The price on a record as players read it.
---@param payload table Log record payload.
---@return string price
local function formatPrice(payload)
    return marauth.marketing:FormatPrice(payload.price, payload.currency)
end

--- Registers the listing log types under Economy, replacing earlier copies on a reload. `admin` loads before this addon, so they register straight away; `OnSchemaLoaded` registers them again in case the logs only arrive with the schema.
---@realm shared
function marauth.marketing:RegisterLogTypes()
    local logs = marauth.admin and marauth.admin.logs
    if ( !istable(logs) or !isfunction(logs.RegisterType) ) then return end

    logs:RegisterType("market_listed", {
        category = "economy",
        label = "@marketing.log.listed.label",
        summary = function(p)
            if ( p.bDisplay ) then return logs:Actor(p) .. " put " .. logs:Items(p) .. " on show, not for sale" end

            return logs:Actor(p) .. " put " .. logs:Items(p) .. " up for sale for " .. formatPrice(p)
        end,
    })

    logs:RegisterType("market_withdrawn", {
        category = "economy",
        label = "@marketing.log.withdrawn.label",
        summary = function(p)
            return logs:Actor(p) .. " took " .. logs:Items(p) .. " off sale"
        end,
    })

    logs:RegisterType("market_sold", {
        category = "economy",
        label = "@marketing.log.sold.label",
        summary = function(p)
            return logs:Actor(p) .. " bought " .. logs:Items(p) .. " from " .. logs:Target(p) .. " for " .. formatPrice(p)
        end,
    })

    logs:RegisterType("market_stolen", {
        category = "economy",
        label = "@marketing.log.stolen.label",
        summary = function(p)
            return logs:Actor(p) .. " stole " .. logs:Items(p) .. " from a listing belonging to " .. logs:Target(p)
        end,
    })

    logs:RegisterType("market_confiscated", {
        category = "economy",
        label = "@marketing.log.confiscated.label",
        summary = function(p)
            return logs:Actor(p) .. " confiscated " .. logs:Items(p) .. " from a listing belonging to " .. logs:Target(p)
        end,
    })
end

hook.Add("OnSchemaLoaded", "marauth.marketing.logTypes", function()
    marauth.marketing:RegisterLogTypes()
end)

marauth.marketing:RegisterLogTypes()
