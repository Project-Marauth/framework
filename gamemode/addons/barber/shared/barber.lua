--- Shared validation for a styling submission, so the panel and the server agree on what a legal restyle is.
---@realm shared

--- True when the actor is holding a barber kit. Checked when the panel opens and again when a style lands, because the kit can be dropped, traded or confiscated in between.
---@realm shared
---@param client Player Actor to test.
---@return boolean
function marauth.barber:HasKit(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local inventory = character:GetInventory()
    if ( !istable(inventory) ) then return false end

    return inventory:CountItem(MARAUTH_BARBER_KIT_CLASS) > 0
end

--- Validates a proposed style against what the target's own model offers. Everything is re-derived from the target rather than trusted from the payload: the model decides which styles exist, the palette decides which colours do, and a value outside either is a refusal rather than something to clamp. Shared so the panel can grey out an impossible choice and the server can reject a crafted one with the same rules.
---@realm shared
---@param character CHARACTER The character being restyled.
---@param style table Proposed `{ hair, beard, hairColor }`.
---@return boolean bValid
---@return string|nil reason `MARAUTH_BARBER_FAIL_*` when invalid.
function marauth.barber:IsValidStyle(character, style)
    if ( !istable(character) or !istable(style) ) then return false, MARAUTH_BARBER_FAIL_INVALID end

    local model = character:GetModel()
    local appearance = marauth.appearance

    if ( appearance:GetHairStyles(model)[1] != nil ) then
        if ( !appearance:HasHairStyle(model, style.hair) ) then return false, MARAUTH_BARBER_FAIL_INVALID end
    elseif ( style.hair != nil ) then
        return false, MARAUTH_BARBER_FAIL_INVALID
    end

    if ( appearance:GetBeardStyles(model)[1] != nil ) then
        if ( !appearance:HasBeardStyle(model, style.beard) ) then return false, MARAUTH_BARBER_FAIL_INVALID end
    elseif ( style.beard != nil ) then
        return false, MARAUTH_BARBER_FAIL_INVALID
    end

    local bHasAny = appearance:GetHairStyles(model)[1] != nil or appearance:GetBeardStyles(model)[1] != nil
    if ( bHasAny and appearance:GetHairColorGroups()[1] != nil and !appearance:HasHairColor(style.hairColor) ) then
        return false, MARAUTH_BARBER_FAIL_INVALID
    end

    return true
end

--- True when two players are close enough to style one another. Applied when the request is made and again when the action completes, so walking away cancels rather than merely delaying.
---@realm shared
---@param actor Player The stylist.
---@param target Player The subject.
---@return boolean
function marauth.barber:InRange(actor, target)
    if ( !marauth.util:IsValidPlayer(actor) or !marauth.util:IsValidPlayer(target) ) then return false end
    if ( actor == target ) then return true end

    return actor:GetPos():DistToSqr(target:GetPos()) <= ( MARAUTH_BARBER_RANGE * MARAUTH_BARBER_RANGE )
end
