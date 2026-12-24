local ADDON = ADDON

--- Replace the framework's `player.spawn.initial` net listener so the intro panel plays before the main menu is ever created. Once the intro closes (or is skipped because it already played this session) the callback creates the main menu, matching the framework's original behaviour. The re-registration relies on `net.Receive` keeping a single receiver per name: addons are loaded after the framework, so this entry supersedes the default.
---@realm client
---@param client Player Local player that spawned.
net.Receive("marauth.player.spawn.initial", function()
    local client
    if ( net.ReadBool() ) then
        client = net.ReadPlayer()
    end

    marauth.boot:WhenReady(function()
        if ( cookie.GetNumber("marauth_intro_played", 0) == 1 ) then
            vgui.Create("marauth.main")
            return
        end

        marauth.intro:Show(function()
            if ( IsValid(marauth.ui.main) ) then return end

            vgui.Create("marauth.main")

            cookie.Set("marauth_intro_played", "1")
        end)
    end)
end)
