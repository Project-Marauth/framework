local menu = marauth.entityMenu

--- Returns whether the target is another player character.
local function supportsPlayer(client, target)
    return target:IsPlayer() and target != client
end

--- Returns whether the target is a dropped item.
local function supportsItem(_, target)
    return target:GetClass() == "marauth_base_item"
end

menu:RegisterAction("introduce", {
    Label = "@entitymenu.action.introduce",
    description = "@entitymenu.action.introduce.description",
    order = 10,
    Supports = supportsPlayer,
    CanRun = function(client, target)
        return marauth.recognition and !marauth.recognition:IsConcealed(client, target) and !marauth.recognition:Knows(target, client)
    end,
    OnRun = function(client, target, _, context)
        marauth.recognition:Introduce(client, target, context.token)
    end,
})

menu:RegisterAction("pickup", {
    Label = "@entitymenu.action.pickup",
    description = "@entitymenu.action.pickup.description",
    order = 10,
    Supports = supportsItem,
    CanRun = function(_, target) return istable(target:GetItemDefinition()) end,
    OnRun = function(client, target, _, context)
        local bSuccess = marauth.item.world:PickUp(target, client)
        if ( IsValid(target) and bSuccess == false ) then
            menu:Result(client, "@entitymenu.pickup.failed.title", "@entitymenu.pickup.failed.body", context.token)
            return
        end

        net.Start("marauth.entityMenu.close")
        net.Send(client)
    end,
})

menu:RegisterAction("transfer", {
    Label = "@entitymenu.action.transfer",
    description = "@entitymenu.action.transfer.description",
    order = 30,
    Supports = supportsPlayer,
    CanRun = function(client, target)
        return istable(client:GetCharacter()) and istable(target:GetCharacter()) and !client:GetCharacter().bAtomicCurrency and !target:GetCharacter().bAtomicCurrency
    end,
    OnRun = function(client, target, input, context)
        marauth.currency:Transfer(client:GetCharacter(), target:GetCharacter(), input, function(bSuccess, reason)
            menu:Result(client, bSuccess and "@entitymenu.transfer.done" or "@entitymenu.transfer.failed", reason, context.token)
        end)
    end,
    BuildInput = function(panel, choice)
        panel:ShowAmount(choice)
    end,
})

--- Builds the eligible invitation choices using authoritative membership and permissions.
local function inviteChoices(client, target)
    local choices = {}
    if ( !marauth.groups ) then return choices end

    local character = client:GetCharacter()
    local targetCharacter = target:GetCharacter()
    if ( !istable(character) or !istable(targetCharacter) ) then return choices end

    for _, group in ipairs(character:GetGroups()) do
        if ( !group:HasPermission(character:GetID(), MARAUTH_GROUP_PERM_INVITE) or group:IsFull() ) then continue end
        if ( group:IsMember(targetCharacter:GetID()) or group:HasInvite(targetCharacter:GetID()) ) then continue end

        choices[#choices + 1] = {id = group:GetID(), label = group:GetName()}
    end

    table.sort(choices, function(first, second) return first.id < second.id end)

    return choices
end

menu:RegisterAction("invite", {
    Label = "@entitymenu.action.invite",
    description = "@entitymenu.action.invite.description",
    order = 20,
    Supports = supportsPlayer,
    CanRun = function(client, target, input)
        local choices = inviteChoices(client, target)
        if ( input == nil ) then return #choices > 0 end

        for i = 1, #choices do
            if ( choices[i].id == input ) then return true end
        end

        return false
    end,
    GetData = inviteChoices,
    OnRun = function(client, target, input)
        marauth.groups:Invite(client, input, target:SteamID64())

        net.Start("marauth.entityMenu.close")
        net.Send(client)
    end,
    BuildInput = function(panel, choice)
        panel:ShowChoices(choice)
    end,
})

menu:RegisterAction("condition", {
    Label = "@entitymenu.action.condition",
    description = "@entitymenu.action.condition.description",
    order = 40,
    Supports = function(client, target) return supportsPlayer(client, target) or supportsItem(client, target) end,
    CanRun = function(_, target)
        return target:IsPlayer() or (marauth.durability and marauth.durability:IsTracked(target:GetItemDefinition()))
    end,
    OnRun = function(client, target, _, context)
        if ( target:IsPlayer() ) then
            local fraction = target:Health() / math.max(1, target:GetMaxHealth())
            local condition = fraction >= 0.9 and "@entitymenu.condition.healthy" or fraction >= 0.6 and "@entitymenu.condition.light" or fraction >= 0.3 and "@entitymenu.condition.injured" or "@entitymenu.condition.badly"
            menu:Result(client, "@entitymenu.condition.title", marauth.language:Pack("entitymenu.condition.person", target:GetDisplayName(client), condition), context.token)
            return
        end

        local lines = {}
        local rows = target:GetItemRows()
        for i = 1, #rows do
            local value, maximum = marauth.durability:Resolve(rows[i].id, target:GetItemDefinition())
            if ( value == nil ) then continue end

            if ( !marauth.item.row:Get(rows[i].id) and istable(rows[i].data) ) then
                value = math.Clamp(tonumber(rows[i].data[MARAUTH_DATA_DURABILITY]) or maximum, MARAUTH_DURABILITY_BROKEN, maximum)
            end

            lines[#lines + 1] = marauth.language:Pack("entitymenu.condition.item", i, value <= 0 and "@entitymenu.condition.broken" or string.format("%g / %g", value, maximum))
        end

        menu:Result(client, "@entitymenu.condition.title", table.concat(lines, "\n"), context.token)
    end,
})
