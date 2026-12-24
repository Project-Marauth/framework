--- Server-side appearance mutators and the proxy-colour publisher.
---@realm server

-- Merges a definition's `proxyColors` into an accumulating map, normalising each entry into the 0-1 Vector the material proxies want. Later calls win, which is what gives equipment precedence over apparel.
local function mergeDefinitionColors(colors, definition)
    if ( !istable(definition) or !istable(definition.proxyColors) ) then return end

    for proxy, value in pairs(definition.proxyColors) do
        local vector = marauth.appearance:ToProxyVector(value)
        if ( vector ) then
            colors[proxy] = vector
        end
    end
end

--- Builds the character's full proxy-colour map from their hair colour and every worn / equipped item that declares `ITEM.proxyColors`. Apparel is merged before equipment so a full-body suit's colours win over a garment's, matching the bodygroup layering in `CHARACTER:ApplyApparel`.
---@realm server
---@param character table Character to resolve.
---@return table colors Map of proxy name to 0-1 Vector.
function marauth.appearance:BuildProxyColors(character)
    local colors = {}
    if ( !istable(character) ) then return colors end

    if ( isfunction(character.GetHairColor) ) then
        local hair = self:ToProxyVector(character:GetHairColor())
        if ( hair ) then
            colors[MARAUTH_APPEARANCE_PROXY_HAIR] = hair
        end
    end

    if ( isfunction(character.IterApparel) ) then
        for _, definition in character:IterApparel() do
            mergeDefinitionColors(colors, definition)
        end
    end

    if ( isfunction(character.IterEquipment) ) then
        for _, _, definition in character:IterEquipment() do
            mergeDefinitionColors(colors, definition)
        end
    end

    return colors
end

--- Recomputes the character's proxy colours and replicates them on the embodying player. This is the only path by which a client learns anyone's hair or clothing colour: resolving it needs the worn item definitions, and item rows are server-only while `CHARACTER:GetNetworked` deliberately omits the equipment and apparel maps, so the resolved map travels instead of the inputs. Cheap and idempotent, called from the appearance recompute.
---@realm server
---@param character table Character to publish.
function marauth.appearance:PublishProxyColors(character)
    if ( !istable(character) ) then return end

    local client = isfunction(character.GetPlayer) and character:GetPlayer() or nil
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    client:SetSyncVar(MARAUTH_APPEARANCE_SYNCVAR_PROXY_COLORS, self:BuildProxyColors(character))
end

-- Writes one appearance key and persists it. `SetStoredSyncVar` already replicates the key and re-syncs the character projection, so this only adds the database write that it deliberately leaves to the caller, then fires `OnCharacterAppearanceChanged(character, key, value, previous)` when the key really moved.
local function commit(character, key, value)
    local previous = character:GetStoredSyncVar(key, nil)

    character:SetStoredSyncVar(key, value)
    marauth.character:Save(character)

    if ( value != previous ) then
        hook.Run("OnCharacterAppearanceChanged", character, key, value, previous)
    end
end

--- Sets the character's hair style, validated against what their current model offers, and re-applies their appearance so the change is visible immediately. Rejects a style the model does not have rather than clamping into range, so a bad value is a no-op instead of a silent substitution.
---@realm server
---@param character table Character to restyle.
---@param value number Hair submodel value.
---@return boolean success
function marauth.appearance:SetHairStyle(character, value)
    if ( !istable(character) ) then return false end

    value = tonumber(value)
    if ( !self:HasHairStyle(character:GetModel(), value) ) then return false end

    commit(character, MARAUTH_DATA_HAIR, value)
    character:ApplyApparel()

    return true
end

--- Sets the character's beard style, validated against what their current model offers. Models with no `beard` bodygroup offer no styles, so this always fails on them rather than storing a value that can never render.
---@realm server
---@param character table Character to restyle.
---@param value number Beard submodel value.
---@return boolean success
function marauth.appearance:SetBeardStyle(character, value)
    if ( !istable(character) ) then return false end

    value = tonumber(value)
    if ( !self:HasBeardStyle(character:GetModel(), value) ) then return false end

    commit(character, MARAUTH_DATA_BEARD, value)
    character:ApplyApparel()

    return true
end

--- Sets the character's hair colour, validated against the palette. Hair and beard share the colour because they share a material proxy. Republishes the proxy map rather than re-applying bodygroups, since nothing about the model's geometry changes.
---@realm server
---@param character table Character to recolour.
---@param value Color Palette colour.
---@return boolean success
function marauth.appearance:SetHairColor(character, value)
    if ( !istable(character) ) then return false end
    if ( !self:HasHairColor(value) ) then return false end

    commit(character, MARAUTH_DATA_HAIR_COLOR, self:ToColor(value))
    self:PublishProxyColors(character)

    return true
end

--- Sets the character's bust size, from -1 (smallest) to 1 (largest), snapped to `MARAUTH_APPEARANCE_BUST_STEP`, and reshapes the embodying player at once. Rejects a value outside that range rather than clamping it. Stored whatever model the character wears right now, because the size belongs to the character: a citizen who later puts on a uniform carrying the controllers shows it then, and every other model ignores it. Only the flexes are rewritten, since no bodygroup moves.
---@realm server
---@param character table Character to reshape.
---@param value number Bust size.
---@return boolean success
function marauth.appearance:SetBustSize(character, value)
    if ( !istable(character) ) then return false end
    if ( !self:IsValidBustSize(value) ) then return false end

    commit(character, MARAUTH_DATA_BUST, self:SnapBustSize(value))

    local client = character:GetPlayer()
    if ( marauth.util:IsValidPlayer(client) ) then
        self:ApplyBust(client, character)
    end

    return true
end

--- Sets the character's eye colour, carrying their face across to the matching position in the new colour's band. A face id only means an eye colour by virtue of which band it sits in, and the bands are parallel, so the same position in each one is the same face wearing different eyes: moving to the band's first entry instead would silently change the character's face as a side effect of changing their eyes.
---@realm server
---@param character table Character to change.
---@param id string Eye-colour id.
---@return boolean success
function marauth.appearance:SetEyeColor(character, id)
    if ( !istable(character) ) then return false end
    if ( !self:GetEyeColor(id) ) then return false end

    local model = character:GetModel()
    local position = self:GetFacePosition(model, character:GetSkin())

    commit(character, MARAUTH_DATA_EYE_COLOR, id)

    if ( !self:HasSkinForEyeColor(model, id, character:GetSkin()) ) then
        local band = self:GetSkinsForEyeColor(model, id)
        local target = band[position or 1] or band[1]

        if ( target != nil ) then
            character:SetSkin(target)
        end
    end

    return true
end
