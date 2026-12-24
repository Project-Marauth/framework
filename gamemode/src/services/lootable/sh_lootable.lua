---@class marauth.lootable
--- Server-authoritative lootable containers. A lootable "type" pairs a drop table with the world models it applies to, plus search timings, gating (factions / required item / CanSearch), refill cadence, and optional locked behaviour; `marauth_base_lootable` entities resolve their type by model (or an explicit `lootType` override) and roll their contents into a `marauth.storage`-backed container inventory the player picks from. This shared file owns the type registry, the NW2 keys the entity mirrors state through, and the admin commands; rolling, gating, records, and sessions live in `sv_lootable.lua`, and schemas register their types from server-realm config files so drop tables and chances never reach clients.
---@field types table Type registry: typeID -> definition table.
---@field typeByModel table Model resolution map: lower-cased model path -> typeID.
marauth.lootable = marauth.lootable or {}

-- Type registry: typeID -> definition table.
marauth.lootable.types = marauth.lootable.types or {}

-- Model resolution map: lower-cased model path -> typeID. Lets scenery placements that only carry a model (e.g. the HL2RP map loot configs) resolve to a registered type without any placement changes.
marauth.lootable.typeByModel = marauth.lootable.typeByModel or {}

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

-- Storage type id backing every lootable container record (registered in sv_lootable.lua).
MARAUTH_LOOTABLE_STORAGE_TYPE = "lootable"

-- NW2 keys stamped onto lootable entities so the client nameplate / use-text reflect state without round-trips.
MARAUTH_LOOTABLE_NW_NAME        = "marauth.lootable.name"
MARAUTH_LOOTABLE_NW_LOCKED      = "marauth.lootable.locked"
MARAUTH_LOOTABLE_NW_NEXT_REFILL = "marauth.lootable.nextRefillAt"
MARAUTH_LOOTABLE_NW_LEVEL       = "marauth.lootable.level"
MARAUTH_LOOTABLE_NW_SKILL       = "marauth.lootable.skill"

-- Maximum distance (units) a player may drift from the container during the search / force-open dial.
MARAUTH_LOOTABLE_USE_DISTANCE = MARAUTH_LOOTABLE_USE_DISTANCE or 128

-- Maximum eye distance (units) re-validated on every storage session message while a looted container is open.
MARAUTH_LOOTABLE_ACCESS_DISTANCE = MARAUTH_LOOTABLE_ACCESS_DISTANCE or 160

-- Maximum eye-trace distance (units) accepted by the admin commands.
MARAUTH_LOOTABLE_ADMIN_TRACE_DISTANCE = MARAUTH_LOOTABLE_ADMIN_TRACE_DISTANCE or 256

-- Per-type defaults applied by RegisterType when a definition omits the field.
MARAUTH_LOOTABLE_DEFAULT_SEARCH_TIME     = MARAUTH_LOOTABLE_DEFAULT_SEARCH_TIME or 3
MARAUTH_LOOTABLE_DEFAULT_FORCE_OPEN_TIME = MARAUTH_LOOTABLE_DEFAULT_FORCE_OPEN_TIME or 8
MARAUTH_LOOTABLE_DEFAULT_REFILL_TIME     = MARAUTH_LOOTABLE_DEFAULT_REFILL_TIME or 300
MARAUTH_LOOTABLE_DEFAULT_MAX_ITEMS       = MARAUTH_LOOTABLE_DEFAULT_MAX_ITEMS or 6

-- ---------------------------------------------------------------------------
-- Type registry
-- ---------------------------------------------------------------------------

--- Registers a lootable type. Re-registering the same id replaces the definition in place so live reloads work; the model index is rebuilt for the id on every call. The `def` table accepts: `name` string (nameplate / grid title, defaults to the id); `description` string|nil; `models` table|nil (world model paths resolved to this type for scenery-placed entities); `width`/`height` number (container grid size, defaults MARAUTH_INVENTORY_DEFAULT_*); `refillTime` number (seconds a roll persists before the next search wipes + re-rolls; 0 re-rolls on every search); `maxItems` number (cap of item rows per roll); `drops` table (array of `{ item = class, amount = n|{min, max}, chance = 0-100 }` entries rolled independently in definition order: put guaranteed `chance = 100` entries first so the cap cannot starve them); `factions` table|nil (allow-list of faction indexes and/or uniqueIDs); `requiredItem` string|nil (item class the searcher must carry); `bLocked` boolean (containers start locked and need a force-open interaction first); `bNeverEmpty` boolean|nil (a roll that places nothing falls back to one weighted-random drop, so the container is never bare for a whole refill window); `searchTime`/`forceOpenTime` number (dial durations in seconds); `searchSound`/`openSound`/`lockBreakSound` string|nil; `scavengeXP` number|nil (experience paid on a search that actually re-rolled, so an emptied container cannot be farmed) and `scavengeSkill` string|nil (which skill it credits and gates on, defaulting to `MARAUTH_CONFIG_SKILL_SCAVENGING`); `scavengeLevel` number|nil (minimum level of that skill needed to search or force the container, default 1); `bonusItemsPerLevels` number|nil (the searcher earns one extra item row per this many levels above `scavengeLevel`); drop entries may also carry `minLevel` (the entry never rolls for a searcher below it) and `maxChance` (the chance climbs linearly from `chance` at `minLevel` to `maxChance` at the skill ceiling), and the searcher whose search triggers a refill is the one whose level the roll uses; `CanSearch` function(client, entity)|nil (schema override, return false to deny, optionally with a denial message as a second return).
---@realm shared
---@param id string Stable type identifier (e.g. "luggage").
---@param def table Lootable type definition table (see summary for accepted fields).
function marauth.lootable:RegisterType(id, def)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[Lootable] RegisterType requires a non-empty id")
        return
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("[Lootable] RegisterType '" .. id .. "' definition must be a table")
        return
    end

    def.id            = id
    def.name          = isstring(def.name) and def.name or id
    def.width         = tonumber(def.width) or MARAUTH_INVENTORY_DEFAULT_WIDTH
    def.height        = tonumber(def.height) or MARAUTH_INVENTORY_DEFAULT_HEIGHT
    def.refillTime    = tonumber(def.refillTime) or MARAUTH_LOOTABLE_DEFAULT_REFILL_TIME
    def.maxItems      = tonumber(def.maxItems) or MARAUTH_LOOTABLE_DEFAULT_MAX_ITEMS
    def.searchTime    = tonumber(def.searchTime) or MARAUTH_LOOTABLE_DEFAULT_SEARCH_TIME
    def.forceOpenTime = tonumber(def.forceOpenTime) or MARAUTH_LOOTABLE_DEFAULT_FORCE_OPEN_TIME
    def.bLocked       = def.bLocked == true
    def.drops         = istable(def.drops) and def.drops or {}
    def.scavengeLevel = math.max(1, math.floor(tonumber(def.scavengeLevel) or 1))

    local bonusStep = tonumber(def.bonusItemsPerLevels)
    def.bonusItemsPerLevels = bonusStep and bonusStep > 0 and bonusStep or nil

    for model, typeID in pairs(self.typeByModel) do
        if ( typeID == id ) then
            self.typeByModel[model] = nil
        end
    end

    if ( istable(def.models) ) then
        for i = 1, #def.models do
            local model = def.models[i]
            if ( !isstring(model) or model == "" ) then continue end

            model = string.lower(model)
            if ( self.typeByModel[model] != nil and self.typeByModel[model] != id ) then
                marauth.util:PrintWarning("[Lootable] model '" .. model .. "' was bound to type '" .. self.typeByModel[model] .. "', rebinding to '" .. id .. "'")
            end

            self.typeByModel[model] = id
        end
    end

    self.types[id] = def
end

--- Returns the type definition for `id`, or nil when unknown.
---@realm shared
---@param id string Registered lootable type id.
---@return table|nil def The type definition, or nil when unknown.
function marauth.lootable:GetType(id)
    if ( !isstring(id) ) then return nil end

    return self.types[id]
end

--- Iterator source over every registered type. Use with generic `for`.
---@realm shared
---@return table types The typeID -> definition registry table.
function marauth.lootable:GetAllTypes()
    return self.types
end

--- Returns the skill id a lootable type gates on and credits: its own `scavengeSkill`, else `MARAUTH_CONFIG_SKILL_SCAVENGING`. Returns nil when that resolves to no registered skill, which turns both the level gate and the level-scaled roll off.
---@realm shared
---@param typeDef table|nil Lootable type definition, or nil for the default skill.
---@return string|nil skillID
function marauth.lootable:GetSkill(typeDef)
    local skillID = istable(typeDef) and isstring(typeDef.scavengeSkill) and typeDef.scavengeSkill or MARAUTH_CONFIG_SKILL_SCAVENGING
    if ( !isstring(skillID) or skillID == "" ) then return nil end
    if ( !istable(marauth.progression) or !istable(marauth.progression.skill) or !marauth.progression.skill:Get(skillID) ) then return nil end

    return skillID
end

--- Returns the searcher's level in the type's scavenging skill. Anyone without a character, or any type whose skill is not registered, reads as level 1.
---@realm shared
---@param client Player|nil Searching player.
---@param typeDef table|nil Lootable type definition.
---@return number level
function marauth.lootable:GetSearcherLevel(client, typeDef)
    local skillID = self:GetSkill(typeDef)
    if ( !skillID or !IsValid(client) ) then return 1 end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return 1 end

    return math.max(1, tonumber(character:GetSkillLevel(skillID)) or 1)
end

--- Returns the nameplate line naming a container's skill requirement (e.g. "Requires Scavenging 30") when the player is below it, read from the NW2 gate the server stamps, or nil when the player meets it or the container has none.
---@realm shared
---@param entity Entity Lootable entity or loot volume.
---@param client Player Player looking at it.
---@return string|nil requirement
function marauth.lootable:GetRequirementText(entity, client)
    if ( !IsValid(entity) or !IsValid(client) ) then return nil end

    local requiredLevel = entity:GetNW2Int(MARAUTH_LOOTABLE_NW_LEVEL, 1)
    if ( requiredLevel <= 1 ) then return nil end

    local skillID = entity:GetNW2String(MARAUTH_LOOTABLE_NW_SKILL, "")
    if ( skillID == "" or !istable(marauth.progression) or !istable(marauth.progression.skill) ) then return nil end

    local skill = marauth.progression.skill:Get(skillID)
    if ( !istable(skill) ) then return nil end

    local character = client:GetCharacter()
    if ( istable(character) and ( tonumber(character:GetSkillLevel(skillID)) or 1 ) >= requiredLevel ) then return nil end

    return marauth.language:Get("lootable.requirement", skill.name or skillID, requiredLevel)
end

--- Resolves a world model path to a registered typeID, or nil when no type claims the model.
---@realm shared
---@param model string World model path (case-insensitive).
---@return string|nil typeID
function marauth.lootable:GetTypeForModel(model)
    if ( !isstring(model) or model == "" ) then return nil end

    return self.typeByModel[string.lower(model)]
end

-- ---------------------------------------------------------------------------
-- /lootablerefresh, /lootableregenerate, /lootablelist
-- ---------------------------------------------------------------------------
-- Registered shared so both realms know about them; OnRun bodies run server-side at execution time (see `marauth.command:Run`).
if ( marauth.command and isfunction(marauth.command.Add) ) then
    marauth.command:Add("lootablerefresh", {
        displayName     = "@lootable.command.refresh",
        description     = "@lootable.command.refresh.description",
        category        = "@lootable.category.admin",
        bManagementOnly = true,
        bAllowConsole   = false,
        OnRun = function(_, caller)
            if ( !marauth.util:IsValidPlayer(caller) ) then return end

            local entity = caller:GetEyeTrace().Entity
            if ( !IsValid(entity) or caller:GetPos():DistToSqr(entity:GetPos()) > ( MARAUTH_LOOTABLE_ADMIN_TRACE_DISTANCE * MARAUTH_LOOTABLE_ADMIN_TRACE_DISTANCE ) ) then
                caller:Notify(marauth.language:Pack("lootable.admin.lookwithin", MARAUTH_LOOTABLE_ADMIN_TRACE_DISTANCE), MARAUTH_TYPE_ALERT)
                return
            end

            local bSuccess, code = marauth.lootable:ForceRefresh(entity)
            if ( bSuccess ) then
                caller:Notify(marauth.language:Pack("lootable.admin.rerolled", entity:GetNW2String(MARAUTH_LOOTABLE_NW_NAME, "lootable")), MARAUTH_TYPE_ADMIN)
            elseif ( code == "NO_TYPE" ) then
                caller:Notify("@lootable.admin.notlootable", MARAUTH_TYPE_ALERT)
            elseif ( code == "NEVER_SEARCHED" ) then
                caller:Notify("@lootable.admin.neversearched", MARAUTH_TYPE_NOTICE)
            else
                caller:Notify("@lootable.admin.failed", MARAUTH_TYPE_ALERT)
            end
        end,
    })

    marauth.command:Add("lootableregenerate", {
        displayName     = "@lootable.command.regenerate",
        description     = "@lootable.command.regenerate.description",
        category        = "@lootable.category.admin",
        bManagementOnly = true,
        bAllowConsole   = true,
        OnRun = function(_, caller)
            local count = marauth.lootable:RegenerateAll()

            if ( marauth.util:IsValidPlayer(caller) ) then
                caller:Notify(marauth.language:GetPlural("lootable.admin.regenerated", count), MARAUTH_TYPE_ADMIN)
            else
                marauth.util:Print("[Lootable] Regenerated " .. count .. " lootable container" .. ( count == 1 and "" or "s" ) .. ". Each one rolls fresh on its next search.")
            end
        end,
    })

    marauth.command:Add("lootablelist", {
        displayName   = "@lootable.command.list",
        description   = "@lootable.command.list.description",
        category      = "@lootable.category.admin",
        bAdminOnly    = true,
        bAllowConsole = true,
        OnRun = function(_, caller)
            local liveCounts = {}
            for _, instance in pairs(marauth.lootable.instances or {}) do
                if ( istable(instance) and IsValid(instance.entity) and isstring(instance.typeID) ) then
                    liveCounts[instance.typeID] = ( liveCounts[instance.typeID] or 0 ) + 1
                end
            end

            local bToPlayer = marauth.util:IsValidPlayer(caller)
            for id, def in SortedPairs(marauth.lootable:GetAllTypes()) do
                local models = istable(def.models) and #def.models or 0
                local live = liveCounts[id] or 0

                if ( bToPlayer ) then
                    caller:ChatAddText(marauth.language:Pack("lootable.admin.list.line", id, def.name, #def.drops, def.refillTime, models, live))
                else
                    marauth.util:Print(string.format("[Lootable] %s: %s | %d drops | refill %ds | %d models | %d live", id, def.name, #def.drops, def.refillTime, models, live))
                end
            end
        end,
    })
end
