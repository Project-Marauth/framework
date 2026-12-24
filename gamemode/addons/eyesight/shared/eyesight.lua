---@class marauth.eyesight
--- Corrective-eyewear subsystem. Decides whether a player's vision is currently impaired (opted into glasses, but none worn) and owns the tunables the blur effect and the grant-on-create hook share.
---@field state table Client-side per-frame effect state (the ramped blur intensity).
marauth.eyesight = marauth.eyesight or {}
marauth.eyesight.state = marauth.eyesight.state or { blur = 0 }

-- Item class granted (and auto-worn) to characters who opt into glasses at creation, and the class `CorrectsVision` treats as vision-correcting whether or not the registered definition sets `correctsVision`.
marauth.eyesight.glassesClass = "glasses"

-- Whether opting in at creation hands the character a starting, pre-equipped pair of glasses. Disable to make players source eyewear elsewhere (vendor / admin / schema).
marauth.eyesight.bGrantStartingPair = true

-- Peak RNDX blur intensity applied while fully impaired. The on-screen effect ramps toward this; higher is a stronger blur.
marauth.eyesight.blurIntensity = 4

-- Seconds the blur takes to ramp fully in or out when glasses are removed or put back on. 0 snaps instantly.
marauth.eyesight.blurFadeTime = 0.6

--- True when the character opted into corrective eyewear at creation. Reads the persisted `character.data` flag, so it works on either realm once the character has loaded.
---@realm shared
---@param character CHARACTER|nil A character object.
---@return boolean bNeedsGlasses
function marauth.eyesight:CharacterNeedsGlasses(character)
    if ( !istable(character) ) then return false end

    return character:GetStoredSyncVar(MARAUTH_DATA_GLASSES_REQUIRED, false) == true
end

--- True when the character's faction opts out of vision impairment entirely. Members of such a faction never blur, regardless of the glasses trait. A faction opts out by setting `FACTION.bIgnoreEyesight = true` in its definition.
---@realm shared
---@param character CHARACTER|nil A character object.
---@return boolean bIgnores
function marauth.eyesight:FactionIgnoresEyesight(character)
    if ( !istable(character) ) then return false end

    local faction = marauth.faction:GetByIndex(character:GetFaction())

    return istable(faction) and faction.bIgnoreEyesight == true
end

--- True when an item definition restores sight. Either the definition opts in with `correctsVision`, or it is the class named by `glassesClass`: the pair the addon itself hands out. The class fallback is what keeps the addon working when a schema registers its own item under that id: item ids are unique, so the schema definition supersedes the addon's outright and takes `correctsVision` with it.
---@realm shared
---@param definition table|nil A registered item definition.
---@return boolean bCorrects
function marauth.eyesight:CorrectsVision(definition)
    if ( !istable(definition) ) then return false end
    if ( definition.correctsVision ) then return true end

    return definition.id == self.glassesClass
end

--- True when the player's vision should currently be impaired: their character opted into glasses, their faction does not opt out of impairment, and no vision-correcting item is worn in the EYES apparel slot. Any worn item that satisfies `CorrectsVision` clears the impairment, so schemas can add other corrective eyewear without touching this addon.
---@realm shared
---@param client Player|nil The player to test.
---@return boolean bImpaired
function marauth.eyesight:IsImpaired(client)
    if ( !IsValid(client) ) then return false end

    local character = client:GetCharacter()
    if ( !self:CharacterNeedsGlasses(character) ) then return false end
    if ( self:FactionIgnoresEyesight(character) ) then return false end

    return !self:CorrectsVision(character:GetWornItem(MARAUTH_APPAREL_EYES))
end

if ( SERVER ) then
    --- Grants and equips one starting pair of glasses into the character's EYES slot. No-ops when the slot is already occupied (e.g. a loadout refresh) so the player never accumulates duplicates.
    ---@realm server
    ---@param character CHARACTER The character to outfit.
    function marauth.eyesight:GrantStartingPair(character)
        if ( !istable(character) ) then return end
        if ( character:GetApparel(MARAUTH_APPAREL_EYES) ) then return end

        local inventory = character:GetInventory()
        if ( !istable(inventory) ) then
            marauth.util:PrintWarning("[eyesight] Cannot grant starting glasses: character " .. character:GetID() .. " has no inventory")
            return
        end

        local bSuccess, _, code = inventory:GrantWorn(character, self.glassesClass, MARAUTH_APPAREL_EYES)
        if ( !bSuccess ) then
            marauth.util:PrintWarning("[eyesight] Failed to grant starting glasses to character " .. character:GetID() .. ": " .. tostring(code))
        end
    end
end
