--- Part registry, declaration normalisation, and the PAC3 outfit compiler. Shared because both realms resolve a part id the same way: the server to validate an attach request, the client to know what to draw.
---@realm shared

--- True when PAC3 is installed and far enough along to accept a part. The client additionally waits for the entity methods PAC3 installs, because a part handed over before `pac.SetupENT` has run is silently dropped rather than queued.
---@realm shared
---@return boolean bAvailable
function marauth.pac:IsAvailable()
    if ( !istable(pac) ) then return false end
    if ( SERVER ) then return true end

    return isfunction(pac.SetupENT)
end

--- Whether attachment is switched on at all. Separate from `:IsAvailable` so a schema can disable cosmetic parts outright without uninstalling PAC3, and so the fallback renderer answers this question the same way the real one does.
---@realm shared
---@return boolean bEnabled
function marauth.pac:IsEnabled()
    return MARAUTH_CONFIG_PAC != false
end

-- Normalises the per-body fits of a declaration: each `{ pattern, position?, angles?, scale?, stretch? }` keeps the base value for anything it leaves out, and its pattern is matched against the lower-cased wearer model.
local function normalizeFits(fits, base)
    if ( !istable(fits) ) then return nil end

    local result = {}
    for _, fit in ipairs(fits) do
        if ( istable(fit) and isstring(fit.pattern) and fit.pattern != "" ) then
            result[#result + 1] = {
                pattern  = string.lower(fit.pattern),
                position = isvector(fit.position) and fit.position or base.position,
                angles   = isangle(fit.angles) and fit.angles or base.angles,
                scale    = math.max(0.01, tonumber(fit.scale) or base.scale),
                stretch  = isvector(fit.stretch) and fit.stretch or base.stretch,
            }
        end
    end

    return #result > 0 and result or nil
end

-- Normalises one declaration into the shape both renderers read. Every field is optional but `model`: a part with no model has nothing to draw under either renderer, which is the one thing that makes a declaration worth rejecting outright.
local function normalizeSpec(id, spec)
    local model = isstring(spec.model) and spec.model or nil
    if ( !model or model == "" ) then return nil end

    local part = {
        id       = id,
        name     = isstring(spec.name) and spec.name or id,
        model    = model,
        -- Kept verbatim rather than lower-cased: `LookupBone` is case-sensitive, so folding the case here would make a real engine bone name (`ValveBiped.Bip01_Head1`) unresolvable and leave only friendly aliases. `ResolveTarget` handles the case-insensitive matching where it can afford to.
        bone     = isstring(spec.bone) and string.Trim(spec.bone) or "head",
        position = isvector(spec.position) and spec.position or Vector(0, 0, 0),
        angles   = isangle(spec.angles) and spec.angles or Angle(0, 0, 0),
        scale    = math.max(0.01, tonumber(spec.scale) or 1),
        -- Per-axis stretch in the model's own space on top of `scale`, for a worn piece that has to be deeper or narrower than it was modelled, like a vest made to fit a different body.
        stretch  = isvector(spec.stretch) and spec.stretch or nil,
        skin     = math.max(0, tonumber(spec.skin) or 0),
        color    = IsColor(spec.color) and spec.color or nil,
        alpha    = math.Clamp(tonumber(spec.alpha) or 1, 0, 1),
        outfit   = istable(spec.outfit) and spec.outfit or nil,

        -- Hidden from its own wearer while the camera is inside their head, which is what a part sitting on the face wants: from the outside a cigarette reads as a cigarette, from the inside it is a wall of geometry across the screen. Honoured by suppressing the attachment locally rather than by asking the renderer to skip a draw, so it behaves identically under PAC3 and the fallback.
        bHideInFirstPerson = spec.bHideInFirstPerson == true,

        -- Hidden from its own wearer in first person even when they have asked to see their own parts there. For pieces worn on the body or over the head, which from inside the head are only geometry in the way.
        bAlwaysHideInFirstPerson = spec.bAlwaysHideInFirstPerson == true,
    }

    part.fits = normalizeFits(spec.fits, part)

    return part
end

--- Returns how a part sits on a wearer with the given model: the first entry of the part's `fits` whose pattern the lower-cased model path contains, otherwise the part's own position, angles, scale and stretch. Lets one worn piece fit bodies of different builds, such as a vest that has to be smaller on female models than on male ones. Only the framework's own renderer reads fits; PAC3 is given the base values.
---@realm shared
---@param part table Registered part.
---@param model? string Wearer model path.
---@return table fit `{ position, angles, scale, stretch }`.
function marauth.pac:GetFit(part, model)
    if ( part.fits and isstring(model) ) then
        local lowered = string.lower(model)

        for _, fit in ipairs(part.fits) do
            if ( string.find(lowered, fit.pattern, 1, true) ) then return fit end
        end
    end

    return part
end

--- Registers a part under `id`. Re-registering an id replaces it, which is what a Lua refresh needs; the compiled PAC3 tree is dropped with it so an edited offset takes effect rather than being served from cache.
---@realm shared
---@param id string Part id, namespaced by feature (`"cigarettes.lit"`).
---@param spec table Declaration: `{ model, bone?, position?, angles?, scale?, stretch?, fits?, skin?, color?, alpha?, bHideInFirstPerson?, bAlwaysHideInFirstPerson?, outfit? }`. `outfit` is a raw PAC3 part tree used verbatim when PAC3 is present, for parts the declarative fields cannot express.
---@return boolean success
function marauth.pac:Register(id, spec)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[PAC] Register: missing or invalid id")
        return false
    end

    if ( !istable(spec) ) then
        marauth.util:PrintError("[PAC] Register: \"" .. id .. "\" needs a declaration table")
        return false
    end

    local part = normalizeSpec(id, spec)
    if ( !part ) then
        marauth.util:PrintError("[PAC] Register: \"" .. id .. "\" declares no model")
        return false
    end

    if ( self.stored[id] == nil ) then
        self.order[#self.order + 1] = id
    end

    self.stored[id] = part

    return true
end

--- Resolves a part by id.
---@realm shared
---@param id string Part id.
---@return table|nil part
function marauth.pac:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.stored[id]
end

--- Returns every registered part keyed by id.
---@realm shared
---@return table stored
function marauth.pac:GetAll()
    return self.stored
end

--- Returns the part id an item definition drives, or nil when it declares none. An item either names a part someone else registered (`ITEM.pacPart`) or carries its own declaration inline (`ITEM.pacData`), in which case the id is derived from the item id so the item does not have to invent one.
---@realm shared
---@param definition table Item definition.
---@return string|nil id
function marauth.pac:GetItemPart(definition)
    if ( !istable(definition) ) then return nil end

    if ( isstring(definition.pacPart) and definition.pacPart != "" ) then
        return definition.pacPart
    end

    if ( istable(definition.pacData) and isstring(definition.id) ) then
        return MARAUTH_PAC_ITEM_PREFIX .. definition.id
    end

    return nil
end

--- Registers the inline `ITEM.pacData` declarations of every item in the registry. Runs on `OnSchemaLoaded`, by which point the framework, schema and addon item trees have all been mounted; an item naming an existing part with `pacPart` needs nothing from here.
---@realm shared
function marauth.pac:RegisterItemParts()
    local count = 0

    for id, definition in pairs(marauth.item:GetAll()) do
        if ( !istable(definition.pacData) ) then continue end

        local spec = table.Copy(definition.pacData)
        if ( spec.model == nil ) then spec.model = definition.model end
        if ( spec.name == nil ) then spec.name = definition.name end

        if ( self:Register(MARAUTH_PAC_ITEM_PREFIX .. id, spec) ) then
            count = count + 1
        end
    end

    if ( count > 0 ) then
        marauth.util:PrintDebug("[PAC] Registered " .. count .. " part(s) declared by items")
    end
end

-- Attachment lookup by name, case-insensitively. `LookupAttachment` is an exact match returning 0 for a miss, and model authors are not consistent about capitalising `$attachment` names, so the attachment table is walked when the direct hit misses.
local function lookupAttachment(entity, name)
    local direct = entity:LookupAttachment(name)
    if ( isnumber(direct) and direct > 0 ) then return direct end

    local attachments = entity:GetAttachments()
    if ( !istable(attachments) ) then return nil end

    local lowered = string.lower(name)
    for i = 1, #attachments do
        local entry = attachments[i]
        if ( istable(entry) and isstring(entry.name) and string.lower(entry.name) == lowered ) then return entry.id end
    end

    return nil
end

--- Resolves what a part's target name refers to on `entity`, as `{ kind, index }`. A name is tried as a bone first, then as an attachment point, and only then against the alias list in `MARAUTH_PAC_BONES`: the same order and the same merged vocabulary PAC3 itself uses, so a name dialled in against PAC3's bone dropdown means the same thing here. Attachments matter because the natural targets for worn things are frequently `$attachment` points rather than bones (`mouth`, `eyes`, `chest`) and a model may carry one without carrying a bone of that name. Returns nil when the model offers neither, which is how a part authored for one skeleton stays inert on a model that is not it instead of landing on bone 0.
---@realm shared
---@param entity Entity Entity whose model is searched.
---@param name string Friendly target name (bone, attachment, or alias).
---@return table|nil target `{ kind = "bone"|"attachment", index = number }`.
function marauth.pac:ResolveTarget(entity, name)
    if ( !IsValid(entity) or !isstring(name) or name == "" ) then return nil end

    local bone = entity:LookupBone(name)
    if ( isnumber(bone) and bone >= 0 ) then return { kind = "bone", index = bone } end

    local attachment = lookupAttachment(entity, name)
    if ( attachment ) then return { kind = "attachment", index = attachment } end

    local candidates = MARAUTH_PAC_BONES[string.lower(name)]
    if ( !istable(candidates) ) then return nil end

    for i = 1, #candidates do
        local index = entity:LookupBone(candidates[i])
        if ( isnumber(index) and index >= 0 ) then return { kind = "bone", index = index } end
    end

    return nil
end

if ( !CLIENT ) then return end

-- PAC3 identifies a part by its UniqueID and nothing else: detaching means handing back a tree carrying the same ids the attach used. Deriving them from the part id rather than generating them makes that true across a Lua refresh, and makes the same part on two players the same part rather than two.
local function uniqueID(id, suffix)
    return util.CRC("marauth.pac." .. id .. "." .. suffix)
end

--- Compiles a part into the PAC3 part tree `AttachPACPart` expects, caching the result on the part. A declaration carrying a raw `outfit` is handed back untouched, so a part PAC3 can express but the declarative fields cannot is still a first-class part here.
---@realm client
---@param part table Registered part.
---@return table outfit PAC3 part tree.
function marauth.pac:BuildOutfit(part)
    if ( part.outfit ) then return part.outfit end
    if ( part.compiled ) then return part.compiled end

    local model = {
        ClassName = "model",
        UniqueID  = uniqueID(part.id, "model"),
        Name      = part.name,
        OwnerName = "self",
        Model     = part.model,
        Bone      = part.bone,
        Position  = part.position,
        Angles    = part.angles,
        Size      = part.scale,
        Scale     = part.stretch or Vector(1, 1, 1),
        Skin      = part.skin,
        Alpha     = part.alpha,
    }

    if ( part.color ) then
        model.Color = Vector(part.color.r, part.color.g, part.color.b)
    end

    part.compiled = {
        self = {
            ClassName = "group",
            UniqueID  = uniqueID(part.id, "group"),
            Name      = "marauth." .. part.id,
            OwnerName = "self",
        },
        children = {
            { self = model, children = {} },
        },
    }

    return part.compiled
end
