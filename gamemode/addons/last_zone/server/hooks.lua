local ADDON = ADDON

--- Remembers the zone of a disconnecting character. Hook listeners run before `GM:PlayerDisconnected`, whose final save persists it.
---@realm server
---@param client Player Player that disconnected.
function ADDON:PlayerDisconnected(client)
    marauth.lastZone:Remember(client, client:GetCharacter())
end

--- Remembers the zone of a character going back to the menu, so loading it again never offers an older zone.
---@realm server
---@param client Player Player unloading the character.
---@param character table The character being put down.
function ADDON:PreCharacterUnloaded(client, character)
    marauth.lastZone:Remember(client, character)
end

--- Remembers the zone a character went on duty from, when its faction changes into a role that does not return to its last zone.
---@realm server
---@param character table Character whose faction changed.
---@param factionIndex number Faction it joined.
---@param previousIndex number Faction it left.
function ADDON:OnCharacterFactionChanged(character, factionIndex, previousIndex)
    marauth.lastZone:RememberDeparture(character, marauth.faction:GetByIndex(previousIndex))
end

--- Offers the remembered zone when a character loads, or returns to the default role from a faction that moves its leavers.
---@realm server
---@param client Player Player the character is loading on.
---@param character table Character being loaded.
---@param options table[] Options collected so far.
function ADDON:CollectLoadSpawnOptions(client, character, options)
    options[#options + 1] = marauth.lastZone:BuildOption(client, character)
end
