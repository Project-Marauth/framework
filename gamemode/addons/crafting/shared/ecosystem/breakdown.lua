local ACTION_NAME = "Break Down"

--- Whether the selected backpack or container item has salvage outputs.
---@param item table Item definition.
---@param origin table Selection origin.
---@return boolean bAvailable Whether breakdown can be requested.
local function canBreakDown(item, origin)
    if ( !origin or next(item.breakdownResult or {}) == nil ) then return false end
    if ( origin.kind == "backpack" ) then return true end

    return origin.kind == "container" and istable(marauth.storage) and isfunction(marauth.storage.RequestTransfer)
end

--- Requests breakdown, taking a container row before the server runs its salvage exchange.
---@param item table Item definition.
---@param origin table Selection origin.
---@param context table Inspect action context.
local function requestBreakDown(item, origin, context)
    if ( origin.kind == "container" ) then
        return marauth.storage:RequestTransfer("toBackpack", context.rowID, nil, nil, ACTION_NAME)
    end

    marauth.inventory:RequestAction(context.rowID, ACTION_NAME)
end

--- Runs the backpack salvage exchange and returns whether it was accepted.
---@param item table Inventory row entry.
---@param client Player Requesting player.
---@param rowID number Selected item row.
---@return boolean bSuccess Whether the exchange was accepted.
local function receiveBreakDown(item, client, rowID)
    return marauth.breakdown:BreakDown(client, rowID)
end

--- Adds the generic salvage action to an item that declares a valid yield.
---@param definition table
function marauth.breakdown:Apply(definition)
    if ( !istable(definition) or !istable(definition.breakdownResult) or rawget(definition, "isBase") ) then
        return
    end

    definition.actions = rawget(definition, "actions") or {}
    for _, action in ipairs(definition.actions) do
        if ( action.name == ACTION_NAME ) then
            action.bAllowContainer = true
            action.OnCanRun = canBreakDown
            action.OnRun = requestBreakDown
            action.OnReceived = receiveBreakDown
            return
        end
    end

    definition.actions[#definition.actions + 1] = {
        name = ACTION_NAME,
        label = "@crafting.action.breakdown",
        order = 35,
        bAllowContainer = true,
        OnCanRun = canBreakDown,
        OnRun = requestBreakDown,
        OnReceived = receiveBreakDown,
    }
end

--- Refreshes declared salvage actions after schema item registration.
function marauth.breakdown:Refresh()
    for _, definition in pairs(marauth.item.stored) do
        self:Apply(definition)
    end
end

marauth.breakdown:Refresh()
