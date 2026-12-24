local ADDON = ADDON

--- Takes a leaving player's listings down before the framework saves their inventory, and forgets a steal cooldown that has already run out.
---@realm server
---@param client Player Disconnecting player.
function ADDON:PlayerDisconnected(client)
    marauth.marketing:TakeDownAll(client:GetCharacter())
    marauth.marketing:GetStealCooldown(client)
end

--- Takes a character's listings down before it is put away and its inventory saved.
---@realm server
---@param client Player Player returning to character selection.
---@param character table Character being put away.
function ADDON:PreCharacterUnloaded(client, character)
    marauth.marketing:TakeDownAll(character)
end
