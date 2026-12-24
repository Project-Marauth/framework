--- Engine glue for the staff player physgun: the clicks that start and end a hold, the per-tick carry, the scroll wheel, and the cleanup paths.
---
--- Plain `hook.Add` rather than `ADDON:` members, for the reason `server/observer/hooks.lua` gives: the admin addon already owns function members with some of these names, and a second one on the same ADDON table would silently replace the first.
---@realm server

local physgun = marauth.admin.physgun

hook.Add("KeyPress", "marauth.admin.physgun.press", function(client, key)
    if ( key == IN_ATTACK ) then
        physgun:TryPickup(client)
    elseif ( key == IN_ATTACK2 ) then
        physgun:TryFreeze(client)
    end
end)

hook.Add("KeyRelease", "marauth.admin.physgun.release", function(client, key)
    if ( key != IN_ATTACK ) then return end

    physgun:Drop(client)
end)

hook.Add("StartCommand", "marauth.admin.physgun.wheel", function(client, userCmd)
    physgun:Scroll(client, userCmd:GetMouseWheel())
end)

hook.Add("Tick", "marauth.admin.physgun.carry", function()
    physgun:Think()
end)

hook.Add("OnPhysgunReload", "marauth.admin.physgun.unfreeze", function(weapon, client)
    physgun:UnfreezeAll(client)
end)

hook.Add("PlayerDeath", "marauth.admin.physgun.death", function(client)
    physgun:Abandon(client)
end)

hook.Add("PlayerSilentDeath", "marauth.admin.physgun.silentDeath", function(client)
    physgun:Abandon(client)
end)

hook.Add("PlayerDisconnected", "marauth.admin.physgun.cleanup", function(client)
    physgun:Abandon(client)
end)
