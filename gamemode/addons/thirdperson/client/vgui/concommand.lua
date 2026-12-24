--- Console command that flips the `thirdperson.enabled` option and fires `ThirdPersonToggled`. Fires `CanToggleThirdPerson(client, bWas, bNow)` first, return false to keep the current view.
---@realm client
concommand.Add("marauth_thirdperson_toggle", function()
    local bWas = marauth.option:Get("thirdperson.enabled", false)
    if ( hook.Run("CanToggleThirdPerson", marauth.client, bWas, !bWas) == false ) then return end

    marauth.option:Set("thirdperson.enabled", !bWas)
    hook.Run("ThirdPersonToggled", bWas, !bWas)
end)
