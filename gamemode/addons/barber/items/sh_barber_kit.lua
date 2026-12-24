ITEM.name        = "@barber.item.kit.name"
ITEM.description = "@barber.item.kit.description"

ITEM.category = MARAUTH_ITEM_GEAR

ITEM.model = "models/props_junk/cardboard_box004a.mdl"

ITEM.stackable = false
ITEM.dropOnDeath = false

ITEM.level = 1
ITEM.store = -1
ITEM.worth = 12

-- Reusable: the kit stays in the inventory and the styling itself is what takes the time.
ITEM.consumeOnUse = false

ITEM.breakdownResult = {
    mat_steel = 1,
    mat_fabric = 1,
}
ITEM.breakdownSound = "physics/cardboard/cardboard_box_break1.wav"
ITEM.scavengeXP = 96

--- Opens the styling panel on the user's own head. Returning false keeps the kit, since the framework's use path would otherwise consume it.
---@realm server
---@param client Player The user.
---@return boolean
function ITEM:OnUse(client)
    net.Start("marauth.barber.open")
        net.WritePlayer(client)
        net.WriteBool(false)
    net.Send(client)

    return false
end

ITEM.actions = {
    {
        name = "Style Someone",
        label = "@barber.action.style",
        order = 10,
        OnCanRun = function(item, origin)
            return origin == nil or origin.kind != "container"
        end,
        OnRun = function(item, origin, ctx)
            marauth.inventory:RequestAction(ctx and ctx.rowID or item.rowID, "Style Someone")

            return false
        end,
        --- Asks whoever the user is looking at for permission. Nothing is applied and no panel opens until they answer, so this action cannot touch another character on its own.
        ---@realm server
        OnReceived = function(item, client)
            local bAsked, reason = marauth.barber:BeginRequest(client)
            if ( !bAsked ) then
                net.Start("marauth.barber.refused")
                    net.WriteString(reason)
                net.Send(client)
            end
        end,
    },
}
