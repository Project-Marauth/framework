--- Draw pending notifications every frame, above all VGUI and routed through the player's chosen HUD shader.
---@realm client
hook.Add("PostRenderShaded", "marauth.notifications.PostRenderShaded", function()
    marauth.notifications:Paint()
end)
