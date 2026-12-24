--- Offers treatment of a downed casualty through the entity action menu, next to anything else a body supports such as a search. Registered once every addon has loaded, because `entity_menu` loads after `near_death` alphabetically and does not exist yet when this file runs; a Lua refresh, where it already exists, registers straight away.
---@realm shared

--- Registers the treat action when the entity menu is installed.
---@realm shared
local function registerActions()
    local menu = marauth.entityMenu
    if ( !istable(menu) or !isfunction(menu.RegisterAction) ) then return end

    menu:RegisterAction("nearDeath.treat", {
        Label = function(client, target)
            local _, _, bRaise = marauth.nearDeath.revive:ResolveItem(client, marauth.nearDeath:GetBodyOwner(target))
            return bRaise and "@neardeath.action.revive" or "@neardeath.action.stabilise"
        end,
        description = "@neardeath.action.treat.description",
        order = 5,
        Supports = function(_, target)
            return IsValid(marauth.nearDeath:GetBodyOwner(target))
        end,
        CanRun = function(client, target)
            return marauth.nearDeath.revive:CanOffer(client, marauth.nearDeath:GetBodyOwner(target))
        end,
        OnRun = function(client, target)
            net.Start("marauth.entityMenu.close")
            net.Send(client)

            local owner = marauth.nearDeath:GetBodyOwner(target)
            if ( !IsValid(owner) ) then return end

            marauth.nearDeath.revive:Begin(client, owner)
        end,
    })
end

hook.Add("OnSchemaLoaded", "marauth.nearDeath.entityActions", registerActions)
registerActions()
