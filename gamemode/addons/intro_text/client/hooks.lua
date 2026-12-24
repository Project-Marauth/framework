local ADDON = ADDON

local INTRO_DELAY = 0.75

--- Trigger the map intro text after character creation finalises. Delays briefly so the main menu has time to dismiss before the intro plays.
---@realm client
---@param selection table Pending character data passed by the create UI.
function ADDON:CharacterCreationFinalized(selection)
    if ( marauth.client.bIntroTextShown ) then return end

    if ( marauth.client:GetCharacter() ) then return end

    marauth.client.bIntroTextShown = true

    timer.Simple(INTRO_DELAY, function()
        if ( !IsValid(marauth.client) ) then return end

        marauth.introText:Show()
    end)
end
