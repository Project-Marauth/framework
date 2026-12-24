local ACTION_NAME = "Place Cookware"

--- Adds portable station placement to the exact registered cookware item.
---@param definition table
function marauth.crafting.cooking:ApplyCookware(definition)
    if ( !istable(definition) or rawget(definition, "isBase") ) then
        return
    end

    local stationID

    for id, cookware in pairs(self.cookware) do
        if ( cookware.item == definition.id ) then
            stationID = id
            break
        end
    end

    if ( !stationID ) then
        return
    end

    definition.actions = rawget(definition, "actions") or {}
    for _, action in ipairs(definition.actions) do
        if ( action.name == ACTION_NAME ) then
            return
        end
    end

    definition.actions[#definition.actions + 1] = {
        name = ACTION_NAME,
        label = "@crafting.action.cookware",
        order = 30,
        OnCanRun = function(item, origin)
            return origin and origin.kind == "backpack"
        end,
        OnRun = function(item, origin, context)
            marauth.inventory:RequestAction(context.rowID, ACTION_NAME)
        end,
        OnReceived = function(item, client, rowID)
            marauth.crafting.cooking:DeployCookware(client, rowID)
        end,
    }
end
