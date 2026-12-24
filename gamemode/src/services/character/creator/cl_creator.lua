---@class marauth.create
--- Character creation state and resolvers. Everything the creator's steps need to answer "what may this character be right now" lives here rather than on a panel, so the steps hold presentation only and the barber, the selection screen and any schema-added step all read the same answers. The creator is a wizard over one flat session table; that table is the `character.create` payload, so nothing is flattened or re-derived at submit time.
---@field steps table Registered step definitions, ordered by `order`.
---@realm client
marauth.create = marauth.create or {}
marauth.create.steps = marauth.create.steps or {}

-- Model used when a faction declares no pool at all, so the creator always has something to render rather than an error material.
MARAUTH_CREATE_FALLBACK_MODEL = "models/humans/group01/male_01.mdl"

marauth.create.genderMeta = marauth.create.genderMeta or {
    male   = { id = "male",   label = "@character.gender.male",   icon = "\xE2\x99\x82" },
    female = { id = "female", label = "@character.gender.female", icon = "\xE2\x99\x80" },
    any    = { id = "any",    label = "@character.gender.any",    icon = "\xE2\x97\x86" },
}

marauth.create.genderOrder = marauth.create.genderOrder or { "male", "female", "any" }

-- Naming rules shown on the identity step. Schema-specific copy: a schema replaces this table wholesale rather than the framework guessing its setting.
marauth.create.guidelines = marauth.create.guidelines or {
    "@character.guideline.realistic",
    "@character.guideline.jest",
    "@character.guideline.letters",
    "@character.guideline.voice",
}

--- Registers a creation step. Steps are ordered by `order` rather than by load order, so a schema can slot one between two framework steps without touching them. Registering an id that already exists replaces it, which is how a schema swaps a framework step for its own.
---@realm client
---@param definition table `{ id = string, order = number, panel = string, title = string, IsAvailable? = fun(session: table|nil): boolean }`. Returning false from `IsAvailable` drops the step. It is asked when the creator opens and again whenever the session's faction changes.
function marauth.create:RegisterStep(definition)
    if ( !istable(definition) or !isstring(definition.id) or !isstring(definition.panel) ) then
        marauth.util:PrintError("[Create] Cannot register a step without an id and a panel.")
        return
    end

    for i = 1, #self.steps do
        if ( self.steps[i].id == definition.id ) then
            self.steps[i] = definition
            return
        end
    end

    self.steps[#self.steps + 1] = definition
end

--- Returns the steps to present, ordered and filtered by each step's own availability check. Evaluated per call rather than cached because availability can depend on the schema's live content set.
---@realm client
---@param session? table The creation session the steps are for, handed to each step's `IsAvailable`.
---@return table steps Ordered array of step definitions.
function marauth.create:GetSteps(session)
    local results = {}

    for i = 1, #self.steps do
        local step = self.steps[i]
        if ( isfunction(step.IsAvailable) and step.IsAvailable(session) == false ) then continue end

        results[#results + 1] = step
    end

    table.sort(results, function(a, b)
        return ( tonumber(a.order) or 0 ) < ( tonumber(b.order) or 0 )
    end)

    return results
end

--- True when two lists hold the same entries in the same order, compared by identity. Rows use this to decide whether their offering has actually moved: the resolvers hand back a freshly built array each call but the entries inside it are the same strings, numbers and definition tables, so identity answers the question exactly. A deep comparison would walk every item definition on every refresh for the same answer.
---@realm client
---@param a table|nil First list.
---@param b table|nil Second list.
---@return boolean
function marauth.create:SameList(a, b)
    if ( !istable(a) or !istable(b) ) then return false end
    if ( #a != #b ) then return false end

    for i = 1, #a do
        if ( a[i] != b[i] ) then return false end
    end

    return true
end

--- Returns the faction new characters are created into. Coerced with `tonumber` rather than tested with `isnumber` so the creator accepts exactly what the server-side validator accepts: `sv_net.lua`, `sv_character.lua` and the NPC class picker all read this config through `tonumber`, and a schema setting it as a string would otherwise leave the creator offering a stranger's body while the server happily accepted the faction.
---@realm client
---@return table|nil faction
function marauth.create:GetDefaultFaction()
    local index = tonumber(MARAUTH_CONFIG_DEFAULT_FACTION)
    if ( !index ) then
        self:ReportMissingFaction("MARAUTH_CONFIG_DEFAULT_FACTION is " .. self:DescribeValue(MARAUTH_CONFIG_DEFAULT_FACTION) .. ", which is not a faction index")
        return nil
    end

    local faction = marauth.faction:GetByIndex(index)
    if ( !istable(faction) ) then
        self:ReportMissingFaction("no faction is registered at index " .. index .. " (" .. #marauth.faction:GetAll() .. " registered)")
    end

    return faction
end

--- Describes a value for a log line, quoting strings and naming the type of anything unprintable.
---@realm client
---@param value any The value to describe.
---@return string
function marauth.create:DescribeValue(value)
    if ( isstring(value) ) then return "\"" .. value .. "\"" end
    if ( value == nil ) then return "nil" end

    return tostring(value) .. " (" .. type(value) .. ")"
end

--- Logs, once per session, that the creator could not resolve the faction it is meant to create into. Silence here is worse than noise: with no faction the model map degrades to a single fallback body, which renders as a working creator offering one stranger rather than as the misconfiguration it is.
---@realm client
---@param reason string What went wrong.
function marauth.create:ReportMissingFaction(reason)
    if ( self.bReportedMissingFaction ) then return end

    self.bReportedMissingFaction = true

    marauth.util:PrintError("[Create] Cannot resolve the default faction: " .. reason .. ". The creator will offer only the fallback model.")
end

--- Resolves a session's faction table from its stored index, falling back to the default faction.
---@realm client
---@param session table The creation session.
---@return table|nil faction
function marauth.create:GetFaction(session)
    return marauth.faction:GetByIndex(session.faction) or self:GetDefaultFaction()
end

--- Builds a `{ [genderId] = { model paths } }` map from a faction definition. A flat model list means the faction ships one body for everyone (masked units, uniformed rosters): both genders are still offered and point at that same list, so the gender is recorded even though the body is shared. Factions declaring `bGenderless` opt out of the choice entirely and expose their pool under the "any" gender.
---@realm client
---@param faction table|nil Faction definition.
---@return table map Map of gender id to ordered list of model paths.
function marauth.create:BuildModelMap(faction)
    local models = istable(faction) and ( isfunction(faction.GetModels) and faction:GetModels() or faction.models ) or nil
    if ( !istable(models) ) then
        return { any = { MARAUTH_CREATE_FALLBACK_MODEL } }
    end

    if ( istable(models.male) or istable(models.female) ) then
        local map = {}
        if ( istable(models.male)   and models.male[1]   != nil ) then map.male   = models.male   end
        if ( istable(models.female) and models.female[1] != nil ) then map.female = models.female end

        if ( !next(map) ) then
            map.any = { MARAUTH_CREATE_FALLBACK_MODEL }
        end

        return map
    end

    if ( models[1] == nil or ( istable(faction) and faction.bGenderless ) ) then
        return { any = models }
    end

    return { male = models, female = models }
end

--- Returns the gender ids a faction actually offers, in presentation order. A single entry means the creator hides the gender row entirely.
---@realm client
---@param faction table|nil Faction definition.
---@return table order Ordered array of gender ids.
function marauth.create:GetGenderOrder(faction)
    local map = self:BuildModelMap(faction)
    local order = {}

    for i = 1, #self.genderOrder do
        local id = self.genderOrder[i]
        if ( istable(map[id]) ) then
            order[#order + 1] = id
        end
    end

    if ( !order[1] ) then
        order[1] = "any"
    end

    return order
end

--- Returns the model paths the session's current gender offers.
---@realm client
---@param session table The creation session.
---@return table models Ordered array of model paths.
function marauth.create:GetModels(session)
    local map = self:BuildModelMap(self:GetFaction(session))
    local list = map[session.gender]

    if ( !istable(list) or list[1] == nil ) then
        list = map.any or map.male or map.female
    end

    return istable(list) and list or { MARAUTH_CREATE_FALLBACK_MODEL }
end

--- Returns the face skins the session's model offers. Where a schema declares eye colours these models encode the colour into the skin, so only the chosen colour's band is offered: picking a face and picking an eye colour are the same act on this model set. Schemas declaring no eye colours get the model's whole skin list.
---@realm client
---@param session table The creation session.
---@return table skins Ordered array of skin ids.
function marauth.create:GetSkins(session)
    if ( marauth.appearance:GetEyeColors()[1] == nil ) then
        return marauth.character:GetModelSkins(session.model)
    end

    return marauth.appearance:GetSkinsForEyeColor(session.model, session.eyeColor)
end

--- Returns the hair styles the session's model offers. Deliberately the config's answer rather than the model's: the server validates against the same list, so a payload built from anything narrower would be refused rather than accepted. What the model actually carries decides whether the row is *shown*, which is `CanShowHair`.
---@realm client
---@param session table The creation session.
---@return table styles
function marauth.create:GetHairStyles(session)
    return marauth.appearance:GetHairStyles(session.model)
end

--- Returns the beard styles the session's model offers, on the same config-is-truth basis as `GetHairStyles`.
---@realm client
---@param session table The creation session.
---@return table styles
function marauth.create:GetBeardStyles(session)
    return marauth.appearance:GetBeardStyles(session.model)
end

--- True when the session's model can actually render hair, which is what decides whether the hair row is worth showing. A model the config lists styles for but which carries no `hair` bodygroup hides the row and still submits a legal style, because the server judges the payload by the config.
---@realm client
---@param session table The creation session.
---@return boolean
function marauth.create:CanShowHair(session)
    return self:ModelHasBodygroup(session.model, MARAUTH_APPEARANCE_BODYGROUP_HAIR)
end

--- True when the session's model can actually render facial hair. False on every model carrying no `beard` bodygroup, which is what drops the row when the gender changes.
---@realm client
---@param session table The creation session.
---@return boolean
function marauth.create:CanShowBeard(session)
    return self:ModelHasBodygroup(session.model, MARAUTH_APPEARANCE_BODYGROUP_BEARD)
end

--- Flattens the grouped hair-colour palette into one ordered list. The groups exist to head the swatches in copy; the picker is a single row and the payload carries a colour rather than a group.
---@realm client
---@return table colors Ordered array of palette colours.
function marauth.create:GetHairColors()
    local flat = {}
    local groups = marauth.appearance:GetHairColorGroups()

    for i = 1, #groups do
        local colors = groups[i].colors
        if ( !istable(colors) ) then continue end

        for j = 1, #colors do
            flat[#flat + 1] = colors[j]
        end
    end

    return flat
end

-- Memo of "does this model carry this bodygroup", keyed by model path and bodygroup name. Answering it needs a `ClientsideModel`, far too expensive to build on every rebuild, and the answer cannot change for a given model.
local bodygroupSupport = {}

--- True when `model` carries a bodygroup called `name`. Deliberately asks the model rather than a live preview entity: the preview is dressed after the rows rebuild, so a check against it would answer for the previous selection.
---@realm client
---@param model string Model path to inspect.
---@param name string Bodygroup name.
---@return boolean
function marauth.create:ModelHasBodygroup(model, name)
    if ( !isstring(model) or model == "" or !isstring(name) ) then return false end

    local key = model .. "\n" .. name
    local cached = bodygroupSupport[key]
    if ( cached != nil ) then return cached end

    local entity = ClientsideModel(model, RENDERGROUP_OPAQUE)
    if ( !IsValid(entity) ) then return false end

    entity:SetNoDraw(true)

    local index = entity:FindBodygroupByName(name)
    entity:Remove()

    local bSupported = isnumber(index) and index >= 0
    bodygroupSupport[key] = bSupported

    return bSupported
end

--- Resolves the glasses item's `playerBodygroups` table, the same one `CHARACTER:ApplyApparel` applies when the item is worn. Returns nil when the item declares none, so a preview simply leaves the model untouched.
---@realm client
---@return table|nil bodygroups Name-keyed bodygroup table, or nil when the item declares none.
function marauth.create:ResolveGlassesBodygroups()
    local class = ( istable(marauth.eyesight) and marauth.eyesight.glassesClass ) or "glasses"
    local definition = marauth.item:Get(class)
    if ( !istable(definition) or !istable(definition.playerBodygroups) ) then return nil end

    return definition.playerBodygroups
end

--- Returns a fresh session, normalised so every field already holds a legal value and the first step can render without a build step of its own.
---@realm client
---@return table session
function marauth.create:NewSession()
    local faction = self:GetDefaultFaction()

    local session = {
        name = "",
        faction = istable(faction) and faction.index or nil,
        facePosition = 1,
        bWearsGlasses = false,
        outfit = {},
    }

    self:Normalise(session)

    return session
end

-- Session fields whose movement a step may want to react to. `facePosition` is deliberately absent: it only ever moves together with `skin`.
local TRACKED_KEYS = { "faction", "gender", "model", "skin", "eyeColor", "hair", "beard", "hairColor", "bust", "bWearsGlasses", "outfit", "presetID", "name" }

--- Re-resolves every dependent field of a session after a change and reports which ones actually moved. This is the whole dependency graph of the creator in one place: gender decides the model pool, the model decides which faces, hair styles and beard styles exist, the eye colour decides which band of faces is offered, and the offered garments decide the outfit. Values outside what the model offers are replaced rather than kept, so a session is always submittable.
---@realm client
---@param session table The creation session, mutated in place.
---@return table changed Set of changed field names, keyed by name.
function marauth.create:Normalise(session)
    local before = {}
    for i = 1, #TRACKED_KEYS do
        before[TRACKED_KEYS[i]] = session[TRACKED_KEYS[i]]
    end

    local faction = self:GetFaction(session)
    session.faction = istable(faction) and faction.index or nil

    local order = self:GetGenderOrder(faction)
    if ( !table.HasValue(order, session.gender) ) then
        session.gender = order[1]
    end

    local models = self:GetModels(session)
    if ( !table.HasValue(models, session.model) ) then
        session.model = models[1] or MARAUTH_CREATE_FALLBACK_MODEL
    end

    self:NormaliseFace(session)
    self:NormaliseHair(session)
    self:NormaliseBust(session)
    self:NormaliseOutfit(session)

    local changed = {}
    for i = 1, #TRACKED_KEYS do
        local key = TRACKED_KEYS[i]
        if ( before[key] != session[key] ) then
            changed[key] = true
        end
    end

    return changed
end

--- Re-resolves the eye colour and the face. The face is tracked as a position within whatever list is offered rather than as a raw skin id, so changing eye colour keeps the chosen face: the colour bands run parallel across a model's skin list, and the same position in each one is the same face wearing different eyes.
---@realm client
---@param session table The creation session, mutated in place.
function marauth.create:NormaliseFace(session)
    local eyeColors = marauth.appearance:GetEyeColors()

    if ( eyeColors[1] == nil ) then
        session.eyeColor = nil
    elseif ( !marauth.appearance:GetEyeColor(session.eyeColor) ) then
        session.eyeColor = eyeColors[1].id
    end

    local skins = self:GetSkins(session)
    if ( skins[1] == nil ) then
        session.facePosition = 1
        session.skin = 0
        return
    end

    session.facePosition = math.Clamp(tonumber(session.facePosition) or 1, 1, #skins)
    session.skin = skins[session.facePosition]
end

--- Re-resolves hair, beard and hair colour against what the current model offers. A model carrying neither bodygroup clears all three, which is what hides the grooming rows rather than offering styles that cannot render.
---@realm client
---@param session table The creation session, mutated in place.
function marauth.create:NormaliseHair(session)
    local hairStyles = self:GetHairStyles(session)
    if ( hairStyles[1] == nil ) then
        session.hair = nil
    elseif ( !table.HasValue(hairStyles, session.hair) ) then
        session.hair = hairStyles[1]
    end

    local beardStyles = self:GetBeardStyles(session)
    if ( beardStyles[1] == nil ) then
        session.beard = nil
    elseif ( !table.HasValue(beardStyles, session.beard) ) then
        session.beard = beardStyles[1]
    end

    local colors = self:GetHairColors()
    local bTintable = colors[1] != nil and ( session.hair != nil or session.beard != nil )

    if ( !bTintable ) then
        session.hairColor = nil
    elseif ( !marauth.appearance:HasHairColor(session.hairColor) ) then
        session.hairColor = colors[1]
    end
end

--- Re-resolves the bust size against the current model: a model without an adjustable bust clears it, which hides the slider, and one with it keeps the chosen size inside the legal range, starting from the model's default shape.
---@realm client
---@param session table The creation session, mutated in place.
function marauth.create:NormaliseBust(session)
    if ( !marauth.appearance:HasBustSize(session.model) ) then
        session.bust = nil
        return
    end

    session.bust = math.Clamp(tonumber(session.bust) or 0, MARAUTH_APPEARANCE_BUST_MIN, MARAUTH_APPEARANCE_BUST_MAX)
end

--- Re-resolves the starting outfit: a slot offering nothing is cleared, a slot holding something no longer offered falls back to the first garment, and the preset chip re-lights whenever the resulting set happens to match one. A faction with `bNoOutfit` starts with no garments at all.
---@realm client
---@param session table The creation session, mutated in place.
function marauth.create:NormaliseOutfit(session)
    session.outfit = istable(session.outfit) and session.outfit or {}

    local faction = self:GetFaction(session)
    if ( istable(faction) and faction.bNoOutfit ) then
        table.Empty(session.outfit)
        session.presetID = nil
        return
    end

    for i = 1, #MARAUTH_CREATION_OUTFIT_SLOTS do
        local slotKey = MARAUTH_CREATION_OUTFIT_SLOTS[i]
        local offered = marauth.character:GetCreationOutfits(slotKey)

        if ( offered[1] == nil ) then
            session.outfit[slotKey] = nil
        elseif ( !marauth.character:IsCreationOutfit(slotKey, session.outfit[slotKey]) ) then
            session.outfit[slotKey] = offered[1].id
        end
    end

    session.presetID = marauth.character:GetPresetFor(session.outfit)
end

--- Applies a preset's garments to a session, leaving every other field alone.
---@realm client
---@param session table The creation session, mutated in place.
---@param preset table A definition from `marauth.character:GetOutfitPresets`.
function marauth.create:ApplyPreset(session, preset)
    if ( !istable(preset) or !istable(preset.outfit) ) then return end

    for i = 1, #MARAUTH_CREATION_OUTFIT_SLOTS do
        local slotKey = MARAUTH_CREATION_OUTFIT_SLOTS[i]
        session.outfit[slotKey] = preset.outfit[slotKey]
    end
end

--- Projects a session onto the exact `character.create` contract, dropping the fields that only ever mattered to the UI. Written as an explicit whitelist rather than a copy-and-delete so a field added to the session for presentation can never reach the server by accident.
---@realm client
---@param session table The creation session.
---@return table payload
function marauth.create:ToPayload(session)
    return {
        name = session.name,
        faction = session.faction,
        gender = session.gender,
        model = session.model,
        skin = session.skin,
        eyeColor = session.eyeColor,
        hair = session.hair,
        beard = session.beard,
        hairColor = session.hairColor,
        bust = session.bust,
        bWearsGlasses = session.bWearsGlasses == true,
        outfit = table.Copy(session.outfit or {}),
    }
end

--- Wraps a look in the smallest object the framework's appearance resolvers accept. `ApplyBodygroups` and `ApplyHair` both read their answers off a character; a pending selection is not one yet, so this satisfies exactly the accessors they call and nothing else.
---@realm client
---@param look table A session, or any table carrying the same fields.
---@return table standIn
function marauth.create:MakeStandIn(look)
    local faction = istable(look.faction) and look.faction or marauth.faction:GetByIndex(look.faction)

    return {
        GetGender = function() return look.gender end,
        GetFactionTable = function() return faction end,
        GetModel = function() return look.model end,
        GetSkin = function() return tonumber(look.skin) or 0 end,
        GetHairStyle = function() return look.hair or 0 end,
        GetBeardStyle = function() return look.beard or 0 end,
        GetBustSize = function() return look.bust or 0 end,
    }
end

--- Builds a look from a saved character, so the selection screen and the creator dress a preview through the same path.
---@realm client
---@param character table|nil A stored character.
---@return table look
function marauth.create:LookFromCharacter(character)
    if ( !istable(character) ) then
        return { model = MARAUTH_CREATE_FALLBACK_MODEL, skin = 0, outfit = {} }
    end

    local model = character:GetModel()

    return {
        model = ( isstring(model) and model != "" ) and model or MARAUTH_CREATE_FALLBACK_MODEL,
        skin = character:GetSkin(),
        faction = character:GetFactionTable(),
        gender = character:GetGender(),
        hair = character:GetHairStyle(),
        beard = character:GetBeardStyle(),
        hairColor = character:GetHairColor(),
        bust = character:GetBustSize(),
        bWearsGlasses = character:GetStoredSyncVar(MARAUTH_DATA_GLASSES_REQUIRED, false) == true,
        outfit = {},
    }
end
