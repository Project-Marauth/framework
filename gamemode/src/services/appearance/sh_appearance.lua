--- Appearance registry and resolvers: what hair / beard / eye-colour choices a model offers, and how a character's stored choices turn into bodygroup values and material-proxy colours.
---@realm shared

-- Proxy names are fixed by the shipped VMTs, which declare blocks like `Proxies { HairColor { resultVar $color2 } }` and chain stock Clamp / Equals / Multiply proxies after them. The name here has to match the block in the material exactly or that material simply stops tinting, so this list mirrors the assets rather than the other way round. Hair and beard share `HairColor` because the beard material (`facialhair02.vmt`) carries the same proxy.
MARAUTH_APPEARANCE_PROXY_HAIR     = "HairColor"
MARAUTH_APPEARANCE_PROXY_HEADGEAR = "HeadGearColor"
MARAUTH_APPEARANCE_PROXY_TORSO    = "TorsoColor"
MARAUTH_APPEARANCE_PROXY_SHIRT    = "ShirtColor"
MARAUTH_APPEARANCE_PROXY_PANTS    = "PantsColor"
MARAUTH_APPEARANCE_PROXY_SHOES    = "ShoesColor"

MARAUTH_APPEARANCE_PROXIES = {
    MARAUTH_APPEARANCE_PROXY_HAIR,
    MARAUTH_APPEARANCE_PROXY_HEADGEAR,
    MARAUTH_APPEARANCE_PROXY_TORSO,
    MARAUTH_APPEARANCE_PROXY_SHIRT,
    MARAUTH_APPEARANCE_PROXY_PANTS,
    MARAUTH_APPEARANCE_PROXY_SHOES,
}

-- SyncVar carrying the resolved proxy-colour map on a player (and, once copied, on their corpse). Resolving it needs the worn item definitions, and item rows are server-only while `CHARACTER:GetNetworked` deliberately omits the equipment and apparel maps, so the server computes the map once per appearance change and replicates the result rather than the inputs.
MARAUTH_APPEARANCE_SYNCVAR_PROXY_COLORS = "appearance.proxyColors"

-- Face skins on the citizen models are laid out as this many equal eye-colour bands, in the order `MARAUTH_CONFIG_EYE_COLORS` declares. Every model's skin count divides evenly by it, which is what lets the band be derived from the skin list's length instead of stored per model.
MARAUTH_APPEARANCE_EYE_COLOR_BANDS = 3

-- Bodygroup names the appearance layer drives. Resolved by name against the live model, so a model without one is skipped rather than mis-stamped.
MARAUTH_APPEARANCE_BODYGROUP_HAIR  = "hair"
MARAUTH_APPEARANCE_BODYGROUP_BEARD = "beard"
MARAUTH_APPEARANCE_BODYGROUP_HAT   = "headwear"

-- Flex controllers the bust size drives, resolved by name against the live model. The size runs from -1 to 1 and sets only one of them at a time: the positive half drives the large morph, the negative half the small one. Both rest at 0, the model's default shape, so an entity whose flexes were never set or were reset shows the default rather than an extreme.
MARAUTH_APPEARANCE_FLEX_BUST_LARGE = "bust_large"
MARAUTH_APPEARANCE_FLEX_BUST_SMALL = "bust_small"

-- Bounds of the bust size, and the step the creator slider and the stored value snap to.
MARAUTH_APPEARANCE_BUST_MIN  = -1
MARAUTH_APPEARANCE_BUST_MAX  = 1
MARAUTH_APPEARANCE_BUST_STEP = 0.05

--- Normalises a colour into the 0-1 `Vector` a material proxy expects. Accepts a `Color`, a `Vector` already in 0-1 space, or the plain `{ r, g, b }` table a `Color` decodes back into after a JSON round-trip through `character.data`. Returns nil for anything else.
---@realm shared
---@param value any Colour-ish value.
---@return Vector|nil
function marauth.appearance:ToProxyVector(value)
    if ( isvector(value) ) then return value end

    if ( istable(value) and isnumber(value.r) and isnumber(value.g) and isnumber(value.b) ) then
        return Vector(value.r / 255, value.g / 255, value.b / 255)
    end

    return nil
end

--- Rebuilds a `Color` from a stored colour value. Values written as a `Color` come back out of `character.data` as a plain `{ r, g, b, a }` table because the JSON round-trip drops the metatable, so every read goes through here.
---@realm shared
---@param value any Stored colour value.
---@return Color|nil
function marauth.appearance:ToColor(value)
    if ( IsColor(value) ) then return value end

    if ( istable(value) and isnumber(value.r) and isnumber(value.g) and isnumber(value.b) ) then
        return Color(value.r, value.g, value.b)
    end

    return nil
end

--- Returns the ordered list of hair submodel values `model` offers for selection. The flattened under-hat variants are deliberately not in this list: they are a rendering detail, not a style. An unconfigured model returns an empty list, which is how a model carrying no `hair` bodygroup opts out.
---@realm shared
---@param model string Model path.
---@return table styles Ordered array of hair submodel values.
function marauth.appearance:GetHairStyles(model)
    if ( !istable(MARAUTH_CONFIG_HAIR_STYLES) or !isstring(model) ) then return {} end

    return MARAUTH_CONFIG_HAIR_STYLES[model] or {}
end

--- True when `value` is one of the hair styles `model` offers. Shared so the creator UI and the server-side validator agree on what is legal.
---@realm shared
---@param model string Model path.
---@param value any Hair submodel value to test.
---@return boolean
function marauth.appearance:HasHairStyle(model, value)
    value = tonumber(value)
    if ( !value ) then return false end

    local styles = self:GetHairStyles(model)
    for i = 1, #styles do
        if ( styles[i] == value ) then return true end
    end

    return false
end

--- Returns the ordered list of beard submodel values `model` offers. Empty for every female and non-citizen model, none of which carry a `beard` bodygroup.
---@realm shared
---@param model string Model path.
---@return table styles Ordered array of beard submodel values.
function marauth.appearance:GetBeardStyles(model)
    if ( !istable(MARAUTH_CONFIG_BEARD_STYLES) or !isstring(model) ) then return {} end

    return MARAUTH_CONFIG_BEARD_STYLES[model] or {}
end

--- True when `value` is one of the beard styles `model` offers.
---@realm shared
---@param model string Model path.
---@param value any Beard submodel value to test.
---@return boolean
function marauth.appearance:HasBeardStyle(model, value)
    value = tonumber(value)
    if ( !value ) then return false end

    local styles = self:GetBeardStyles(model)
    for i = 1, #styles do
        if ( styles[i] == value ) then return true end
    end

    return false
end

--- Returns the hair submodel to show while headwear is on, for a model wearing hair style `style`. Most models have a single flattened variant and answer the same value for every style; female_03 and female_05 ship two (one for the default hair, one for the rest), which is why this is a per-style map rather than "the last submodel".
---@realm shared
---@param model string Model path.
---@param style number Hair style the character has chosen.
---@return number|nil value Flattened submodel value, or nil when the model declares none.
function marauth.appearance:GetFlattenedHair(model, style)
    if ( !istable(MARAUTH_CONFIG_HAIR_FLATTENED) or !isstring(model) ) then return nil end

    local map = MARAUTH_CONFIG_HAIR_FLATTENED[model]
    if ( !istable(map) ) then return nil end

    local value = map[tonumber(style)]
    if ( isnumber(value) ) then return value end

    return isnumber(map.default) and map.default or nil
end

--- Returns the ordered eye-colour definitions, each `{ id, name, band }` where `band` is the 1-based face-skin band the colour maps onto. Several labels may share a band: the models ship three bands but the fiction wants more names than that.
---@realm shared
---@return table colors Ordered array of eye-colour definitions.
function marauth.appearance:GetEyeColors()
    return istable(MARAUTH_CONFIG_EYE_COLORS) and MARAUTH_CONFIG_EYE_COLORS or {}
end

--- Returns the eye-colour definition matching `id`, or nil when unknown.
---@realm shared
---@param id string Eye-colour id.
---@return table|nil
function marauth.appearance:GetEyeColor(id)
    if ( !isstring(id) ) then return nil end

    local colors = self:GetEyeColors()
    for i = 1, #colors do
        if ( colors[i].id == id ) then return colors[i] end
    end

    return nil
end

--- Returns the face-skin ids `model` offers for eye colour `id`, by slicing its skin list into `MARAUTH_APPEARANCE_EYE_COLOR_BANDS` equal bands and taking the one that colour maps to. Falls back to the model's whole skin list when the colour is unknown or the list does not divide into bands, so a misconfigured schema degrades to "every face" rather than to none.
---@realm shared
---@param model string Model path.
---@param id string Eye-colour id.
---@return table skins Ordered array of face-skin ids.
function marauth.appearance:GetSkinsForEyeColor(model, id)
    local skins = marauth.character:GetModelSkins(model)
    local definition = self:GetEyeColor(id)
    if ( !istable(definition) or !isnumber(definition.band) ) then return skins end

    local size = math.floor(#skins / MARAUTH_APPEARANCE_EYE_COLOR_BANDS)
    if ( size < 1 ) then return skins end

    local band = math.Clamp(definition.band, 1, MARAUTH_APPEARANCE_EYE_COLOR_BANDS)
    local first = ( band - 1 ) * size + 1

    local out = {}
    for i = first, first + size - 1 do
        out[#out + 1] = skins[i]
    end

    return out
end

--- True when `skin` is one of the faces `model` offers for eye colour `id`.
---@realm shared
---@param model string Model path.
---@param id string Eye-colour id.
---@param skin any Skin id to test.
---@return boolean
function marauth.appearance:HasSkinForEyeColor(model, id, skin)
    skin = tonumber(skin)
    if ( !skin ) then return false end

    local skins = self:GetSkinsForEyeColor(model, id)
    for i = 1, #skins do
        if ( tonumber(skins[i]) == skin ) then return true end
    end

    return false
end

--- Returns the position a skin occupies inside whichever eye-colour band contains it, or nil when it sits in none. The bands run parallel across a model's skin list, so this position is what identifies the *face* independently of the eye colour painted on it.
---@realm shared
---@param model string Model path.
---@param skin number Skin id to locate.
---@return number|nil position 1-based index within its band.
function marauth.appearance:GetFacePosition(model, skin)
    local colors = self:GetEyeColors()

    for i = 1, #colors do
        local band = self:GetSkinsForEyeColor(model, colors[i].id)
        for j = 1, #band do
            if ( band[j] == skin ) then return j end
        end
    end

    return nil
end

--- Returns the ordered hair-colour groups, each `{ name, colors }`, so a picker can render them under their group heading.
---@realm shared
---@return table groups Ordered array of hair-colour groups.
function marauth.appearance:GetHairColorGroups()
    return istable(MARAUTH_CONFIG_HAIR_COLORS) and MARAUTH_CONFIG_HAIR_COLORS or {}
end

--- True when `value` matches a colour in the palette, compared by component rather than by table identity: the value arrives from a client payload or a JSON round-trip and is never the same table the palette holds.
---@realm shared
---@param value any Colour-ish value to test.
---@return boolean
function marauth.appearance:HasHairColor(value)
    local color = self:ToColor(value)
    if ( !color ) then return false end

    local groups = self:GetHairColorGroups()
    for i = 1, #groups do
        local colors = groups[i].colors
        if ( !istable(colors) ) then continue end

        for j = 1, #colors do
            local entry = colors[j]
            if ( entry.r == color.r and entry.g == color.g and entry.b == color.b ) then return true end
        end
    end

    return false
end

--- Resolves the hair submodel value to show on `entity` for `character`, honouring the hat rule: with headwear on, hair swaps to the model's flattened variant so it sits under the hat instead of clipping through it. Returns nil when the character's stored style is not one this model offers, which leaves the bodygroup untouched.
---@realm shared
---@param entity Entity Entity wearing the hair; its current model and headwear state are read.
---@param character table Character whose stored style is resolved.
---@return number|nil value Hair submodel value, or nil to leave the bodygroup alone.
function marauth.appearance:ResolveHairValue(entity, character)
    if ( !IsValid(entity) or !istable(character) ) then return nil end
    if ( !isfunction(character.GetHairStyle) ) then return nil end

    local model = entity:GetModel()
    local style = character:GetHairStyle()
    if ( !self:HasHairStyle(model, style) ) then return nil end

    local hatIndex = entity:FindBodygroupByName(MARAUTH_APPEARANCE_BODYGROUP_HAT)
    if ( isnumber(hatIndex) and hatIndex >= 0 and entity:GetBodygroup(hatIndex) != 0 ) then
        return self:GetFlattenedHair(model, style) or style
    end

    return style
end

--- Stamps a character's hair and beard onto `entity`. Both bodygroups are resolved by name, so this is a no-op on any model that lacks them, and each is skipped individually when the stored style is not one the model offers. Called last in the server-side appearance recompute (the hat rule needs the final headwear state) and directly by preview panels.
---@realm shared
---@param entity Entity Player or preview entity to dress.
---@param character table Character whose stored styles are applied.
function marauth.appearance:ApplyHair(entity, character)
    if ( !IsValid(entity) or !istable(character) ) then return end

    local hairIndex = entity:FindBodygroupByName(MARAUTH_APPEARANCE_BODYGROUP_HAIR)
    if ( isnumber(hairIndex) and hairIndex >= 0 ) then
        local value = self:ResolveHairValue(entity, character)
        if ( value ) then
            entity:SetBodygroup(hairIndex, value)
        end
    end

    local beardIndex = entity:FindBodygroupByName(MARAUTH_APPEARANCE_BODYGROUP_BEARD)
    if ( isnumber(beardIndex) and beardIndex >= 0 and isfunction(character.GetBeardStyle) ) then
        local beard = character:GetBeardStyle()
        if ( self:HasBeardStyle(entity:GetModel(), beard) ) then
            entity:SetBodygroup(beardIndex, beard)
        end
    end
end

--- True when `model` offers an adjustable bust, per `MARAUTH_CONFIG_BUST_MODELS`. The config is the truth, as it is for hair, because the server validates a creation payload without an entity to inspect; `ApplyBust` still resolves the controllers on the live model, so a listed model compiled without them is left alone.
---@realm shared
---@param model string Model path.
---@return boolean
function marauth.appearance:HasBustSize(model)
    return istable(MARAUTH_CONFIG_BUST_MODELS) and isstring(model) and MARAUTH_CONFIG_BUST_MODELS[model] == true
end

--- True when `value` is a legal bust size: a number within `MARAUTH_APPEARANCE_BUST_MIN` and `MARAUTH_APPEARANCE_BUST_MAX`. Shared so the creator UI and the server-side validator agree on what is legal.
---@realm shared
---@param value any Bust size to test.
---@return boolean
function marauth.appearance:IsValidBustSize(value)
    value = tonumber(value)
    if ( !value ) then return false end

    return value >= MARAUTH_APPEARANCE_BUST_MIN and value <= MARAUTH_APPEARANCE_BUST_MAX
end

--- Snaps a legal bust size to `MARAUTH_APPEARANCE_BUST_STEP` and rounds away the float error the snap leaves, so the stored value reads as typed.
---@realm shared
---@param value number Bust size already accepted by `IsValidBustSize`.
---@return number size
function marauth.appearance:SnapBustSize(value)
    return math.Round(math.Round(tonumber(value) / MARAUTH_APPEARANCE_BUST_STEP) * MARAUTH_APPEARANCE_BUST_STEP, 2)
end

--- Stamps a character's bust size onto `entity`. The controllers are resolved by name against the live model, so this is a no-op on any model that lacks them. Both controllers run from 0 to 1, which is the same range whether or not the entity carries a flex manipulator, so the weights are written as they are. Flex weights outlive a model swap and are kept by index, so when the entity's new model lacks the controllers, the indices this last wrote are zeroed rather than left to bend whatever flex the new model keeps there. Called from the server-side appearance recompute and directly by preview panels.
---@realm shared
---@param entity Entity Player or preview entity to shape.
---@param character table Character whose stored size is applied.
function marauth.appearance:ApplyBust(entity, character)
    if ( !IsValid(entity) or !istable(character) ) then return end

    local large = entity:GetFlexIDByName(MARAUTH_APPEARANCE_FLEX_BUST_LARGE)
    local small = entity:GetFlexIDByName(MARAUTH_APPEARANCE_FLEX_BUST_SMALL)

    if ( !large or !small or !isfunction(character.GetBustSize) ) then
        local written = entity.marauthBustFlexes
        if ( istable(written) ) then
            for i = 1, #written do
                entity:SetFlexWeight(written[i], 0)
            end

            entity.marauthBustFlexes = nil
        end

        return
    end

    local size = math.Clamp(tonumber(character:GetBustSize()) or 0, MARAUTH_APPEARANCE_BUST_MIN, MARAUTH_APPEARANCE_BUST_MAX)

    entity:SetFlexWeight(large, math.max(size, 0))
    entity:SetFlexWeight(small, math.max(-size, 0))
    entity.marauthBustFlexes = { large, small }
end

--- Returns the proxy-colour map the material proxies should use for `entity`, as `proxyName -> Vector`. Checks an explicit override table first (what preview panels set so an unsaved choice renders), then the replicated SyncVar the server published. Returns nil when neither is present, leaving each proxy on its material default.
---@realm shared
---@param entity Entity Entity being rendered.
---@return table|nil colors Map of proxy name to 0-1 Vector, or nil.
function marauth.appearance:GetProxyColors(entity)
    if ( !IsValid(entity) ) then return nil end

    if ( istable(entity.marauthProxyColors) ) then return entity.marauthProxyColors end

    local synced = isfunction(entity.GetSyncVar) and entity:GetSyncVar(MARAUTH_APPEARANCE_SYNCVAR_PROXY_COLORS) or nil
    if ( istable(synced) ) then return synced end

    if ( isfunction(entity.GetItemDefinition) ) then
        local definition = entity:GetItemDefinition()
        local resolved = {}

        if ( istable(definition) and istable(definition.proxyColors) ) then
            for proxy, value in pairs(definition.proxyColors) do
                local vector = self:ToProxyVector(value)
                if ( vector ) then
                    resolved[proxy] = vector
                end
            end
        end

        entity.marauthProxyColors = resolved

        return resolved
    end

    return nil
end
