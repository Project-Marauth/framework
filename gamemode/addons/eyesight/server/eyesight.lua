local ADDON = ADDON

--- Hands a freshly created character their starting pair of glasses when they opted into corrective eyewear. Auto-bound by the addon loader as an `OnCharacterCreated` hook. Runs only on the server, inside the create flow's post-inventory callback, so `character:GetInventory()` is ready.
---@realm server
---@param client Player The owning player.
---@param character CHARACTER The newly created character.
function ADDON:OnCharacterCreated(client, character)
    if ( !marauth.eyesight.bGrantStartingPair ) then return end
    if ( !marauth.eyesight:CharacterNeedsGlasses(character) ) then return end

    marauth.eyesight:GrantStartingPair(character)
end
