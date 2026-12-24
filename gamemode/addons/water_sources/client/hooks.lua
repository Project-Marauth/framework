local ADDON = ADDON
local SOURCES = marauth.waterSources

--- Puts the source under the crosshair behind the use prompt, since the prompt's trace passes straight through it.
---@realm client
---@param client Player
---@return Entity|nil source
function ADDON:GetAimedUseEntity(client)
    return SOURCES:GetAimedSource(client)
end

--- Offers the fill key under the drink prompt when the player carries something to fill.
---@realm client
---@param entity Entity
---@return string|nil bind
---@return string|nil phrase
function ADDON:GetEntityUseHint(entity)
    if ( !IsValid(entity) or entity:GetClass() != "marauth_water_source" ) then return end

    local _, filledClass = SOURCES:GetFillTarget(marauth.client, entity)
    if ( !filledClass ) then return end

    return "+reload", marauth.language:Get("watersources.use.fill")
end
