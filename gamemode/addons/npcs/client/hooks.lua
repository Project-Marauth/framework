local ADDON = ADDON

--- Supplies the `+use` prompt text for marauth NPC entities.
---@realm client
---@param entity Entity Entity the player is looking at.
---@return string|nil key Use-key hint, or nil to skip.
---@return string|nil text Display phrase shown in the prompt.
function ADDON:GetEntityUseText(entity)
    if ( !IsValid(entity) ) then return end
    if ( entity:GetClass() != "marauth_npc" ) then return end

    return "+use", entity:GetDisplayPhrase()
end
