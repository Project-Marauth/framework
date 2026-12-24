---@class marauth.faction
--- Faction registry. Factions group characters into top-level teams; each character carries a faction index that drives team color, model pool, and which classes are selectable. The CRUD surface is shared with `marauth.class` via `marauth.util:DefineRegistry`; this file owns the team registration + model precache that runs after each faction registers.
marauth.faction = marauth.faction or {}

FACTION_DEFAULT_MODELS = FACTION_DEFAULT_MODELS or {
    "models/humans/group01/male_01.mdl",
}

--- Flattens a faction's model pool into a single ordered array of model paths, collapsing both the flat array form and the gendered `{ male = {...}, female = {...} }` form (either key may be absent). Callers that need the gender split should read `GetModels` directly; this is for "is this model in the pool at all" questions such as precaching and creation-payload validation.
---@realm shared
---@param faction table|nil Registered faction table exposing `GetModels`.
---@return table models Flat array of model paths; empty when the faction has no pool.
function marauth.faction:FlattenModels(faction)
    if ( !istable(faction) ) then return {} end

    local models = isfunction(faction.GetModels) and faction:GetModels() or faction.models
    if ( !istable(models) ) then return {} end

    if ( istable(models.male) or istable(models.female) ) then
        local flat = {}

        for _, key in ipairs({ "male", "female" }) do
            local list = models[key]
            if ( !istable(list) ) then continue end

            for i = 1, #list do
                flat[#flat + 1] = list[i]
            end
        end

        return flat
    end

    local flat = {}
    for i = 1, #models do
        flat[i] = models[i]
    end

    return flat
end

--- True when `model` appears anywhere in the faction's model pool. Used to reject creation payloads that name a model the faction never offered.
---@realm shared
---@param faction table|nil Registered faction table.
---@param model string Model path to test.
---@return boolean
function marauth.faction:HasModel(faction, model)
    if ( !isstring(model) or model == "" ) then return false end

    local models = self:FlattenModels(faction)
    for i = 1, #models do
        if ( models[i] == model ) then return true end
    end

    return false
end

--- True when `model` appears in one faction's `models.female` list. Flat (non-gendered) pools list nothing as female, so every model in one reads as male.
---@realm shared
---@param faction table|nil Registered faction table.
---@param model string Model path to match.
---@return boolean
function marauth.faction:ListsFemaleModel(faction, model)
    if ( !istable(faction) or !istable(faction.models) ) then return false end

    local female = faction.models.female
    if ( !istable(female) ) then return false end

    for i = 1, #female do
        if ( female[i] == model ) then return true end
    end

    return false
end

--- True when any registered faction lists `model` under `models.female`. Scanning every faction rather than one means a female model stays female after a flag-on moves the character to a faction that never declared it; `preferred` is only a shortcut for the common case, not a filter.
---@realm shared
---@param model string Model path to match.
---@param preferred? table Faction to test first.
---@return boolean
function marauth.faction:IsFemaleModel(model, preferred)
    if ( !isstring(model) or model == "" ) then return false end
    if ( self:ListsFemaleModel(preferred, model) ) then return true end

    local all = self:GetAll()
    for i = 1, #all do
        if ( self:ListsFemaleModel(all[i], model) ) then return true end
    end

    return false
end

--- Returns whether a faction's model pool carries a distinct list per gender. Flat pools return false: they ship one body for everyone.
---@realm shared
---@param faction table|nil Registered faction table.
---@return boolean
function marauth.faction:HasGenderedModels(faction)
    if ( !istable(faction) ) then return false end

    local models = isfunction(faction.GetModels) and faction:GetModels() or faction.models
    if ( !istable(models) ) then return false end

    return istable(models.male) or istable(models.female)
end

--- Precaches every model in a faction's model pool, through the boot-time queue so a faction registered during boot does not stall it. No-op when the pool is empty.
---@realm shared
---@param faction table Registered faction table exposing `GetModels`.
local function precacheFactionModels(faction)
    local models = marauth.faction:FlattenModels(faction)

    for i = 1, #models do
        marauth.util:QueueModelPrecache(models[i])
    end
end

--- Attaches per-faction helper methods to a faction table before its file runs. Currently installs `GetModels`, which returns the faction's model pool or `FACTION_DEFAULT_MODELS`.
---@realm shared
---@param faction table Faction table to augment in place.
local function attachFactionMethods(faction)
    --- Returns the faction's model pool, falling back to `FACTION_DEFAULT_MODELS` when none is set.
    ---@realm shared
    ---@return table Array of model paths, or a gendered `{ male, female }` table.
    function faction:GetModels()
        return self.models or FACTION_DEFAULT_MODELS
    end
end

marauth.util:DefineRegistry(marauth.faction, {
    logName = "faction",
    onAfterRegister = function(faction)
        local label = faction.name or faction.Name or marauth.language:Get("faction.unnamed", faction.id)
        team.SetUp(faction.index, label, faction.color or Color(255, 255, 255), faction.icon or "icon16/user.png")
        precacheFactionModels(faction)
    end,
})

--- Loads faction files from a directory. Walks `path/*.lua` and recurses into subdirectories. Each file runs with a global `FACTION` table in scope; populated fields are registered (which triggers `team.SetUp` and model precache) once the file completes.
---@realm shared
---@param path string LUA-relative directory path.
---@return boolean
function marauth.faction:Include(path)
    if ( !isstring(path) or path == "" ) then
        marauth.util:PrintError("Include: Invalid path parameter provided")
        return false
    end

    marauth.util:PrintDebug("Including faction files from path: " .. path)

    return marauth.util:WalkRegistryDirectory(path, {
        target = self,
        globalKey = "FACTION",
        logName = "faction",
        beforeInclude = attachFactionMethods,
    })
end
