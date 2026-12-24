---@class marauth.npc.classPicker
--- Class-picker NPC type. The original "faction NPC" behavior, repackaged as a `marauth.npc` type plugin. Owns its own requirements / actions registries so schemas can layer level / whitelist / quiz checks per faction or class without polluting the generic NPC API. Schemas register class-picker NPCs via `marauth.npc:Register(id, { type = "class_picker", data = { faction = ... } })`, and register requirements / actions via `marauth.npc.classPicker:RegisterRequirement` / `:RegisterAction`.
marauth.npc.classPicker = marauth.npc.classPicker or {}
marauth.npc.classPicker.requirements      = marauth.npc.classPicker.requirements      or {}
marauth.npc.classPicker.requirementOrder  = marauth.npc.classPicker.requirementOrder  or {}
marauth.npc.classPicker.actions           = marauth.npc.classPicker.actions           or {}
marauth.npc.classPicker.actionOrder       = marauth.npc.classPicker.actionOrder       or {}

local CP = marauth.npc.classPicker

--- Returns the faction id (string) the record selects classes from. Required field on every class_picker record's `data` payload.
local function recordFaction(record)
    if ( !istable(record) or !istable(record.data) ) then return nil end

    return record.data.faction
end

--- Counts how many online players are currently bound to the given class. Override via the `GetClassPlayerCount` hook (returning a number).
---@realm shared
---@param classIndex number The class index to count players for.
---@return number count Number of online players bound to the class.
function CP:GetClassPlayerCount(classIndex)
    local override = hook.Run("GetClassPlayerCount", classIndex)
    if ( isnumber(override) ) then return override end

    local count = 0
    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( istable(character) and ( tonumber(character.class) or 0 ) == classIndex ) then
            count = count + 1
        end
    end

    return count
end

--- Normalizes a `factions` / `classes` filter value into a lookup set.
local function normalizeFilter(value)
    if ( value == nil ) then return nil end
    if ( !istable(value) ) then return { [value] = true } end

    local set = {}
    for k, v in pairs(value) do
        if ( isnumber(k) ) then
            set[v] = true
        elseif ( v ) then
            set[k] = true
        end
    end

    return set
end

--- Registers a requirement row rendered in the class picker's REQUIREMENTS section. Filtering by `factions` / `classes` lets schemas scope a requirement to a subset of class pickers without rewriting the menu. `definition` may carry: `label` (string label), `icon` (string|IMaterial|nil optional 16x16 icon, best given as a material path so it loads when the class picker first draws it), `factions` (string|number|table|nil faction filter), `classes` (string|number|table|nil class filter), `evaluate` (function(client, character, class)->(current, max, bPassed)), and `grant` (function(client, character, class, granter) server-side, optional), which meets the requirement for a character outright when staff pass them a class through `CP:GrantRequirements`.
---@realm shared
---@param id string Stable identifier (used for de-dupe).
---@param definition table Requirement definition (see summary for recognized fields).
function CP:RegisterRequirement(id, definition)
    if ( !isstring(id) or id == "" ) then return end
    if ( !istable(definition) or !isfunction(definition.evaluate) ) then return end

    if ( !self.requirements[id] ) then
        self.requirementOrder[#self.requirementOrder + 1] = id
    end

    definition.id = id
    definition.label = tostring(definition.label or id)
    definition.factions = normalizeFilter(definition.factions)
    definition.classes = normalizeFilter(definition.classes)
    self.requirements[id] = definition
end

--- True if the requirement applies to the supplied (faction, class) pair. Unset filters match everything; set filters must contain the relevant `id` or `index`.
---@realm shared
---@param definition table The requirement definition to test.
---@param faction table|nil The faction to test against.
---@param class table|nil The class to test against.
---@return boolean bApplicable Whether the requirement applies.
function CP:IsRequirementApplicable(definition, faction, class)
    if ( !istable(definition) ) then return false end

    local factionFilter = definition.factions
    if ( factionFilter ) then
        if ( !istable(faction) ) then return false end
        if ( !factionFilter[faction.id] and !factionFilter[faction.index] ) then return false end
    end

    local classFilter = definition.classes
    if ( classFilter ) then
        if ( !istable(class) ) then return false end
        if ( !classFilter[class.id] and !classFilter[class.index] ) then return false end
    end

    return true
end

--- Returns the ordered list of registered requirements, optionally filtered to those that apply to the given (faction, class) pair.
---@realm shared
---@param faction? table Optional faction to filter applicable requirements.
---@param class? table Optional class to filter applicable requirements.
---@return table results Array of requirement definitions in registration order.
function CP:GetRequirements(faction, class)
    local bFiltering = ( faction != nil or class != nil )

    local results = {}
    for i = 1, #self.requirementOrder do
        local def = self.requirements[self.requirementOrder[i]]
        if ( !istable(def) ) then continue end
        if ( bFiltering and !self:IsRequirementApplicable(def, faction, class) ) then continue end

        results[#results + 1] = def
    end

    return results
end

--- Registers an action button rendered at the bottom of the class picker. The base "JOIN" button is always present; schemas add extras. `definition` may carry: `label` (string button caption), `shouldShow` (function(client, character, class)->bool visibility gate), and `doClick` (function(npcEntity, class) client-side click handler).
---@realm shared
---@param id string Stable identifier (used for de-dupe).
---@param definition table Action definition (see summary for recognized fields).
function CP:RegisterAction(id, definition)
    if ( !isstring(id) or id == "" ) then return end
    if ( !istable(definition) or !isfunction(definition.doClick) ) then return end

    if ( !self.actions[id] ) then
        self.actionOrder[#self.actionOrder + 1] = id
    end

    definition.id = id
    definition.label = tostring(definition.label or id)
    self.actions[id] = definition
end

--- Runs every applicable requirement and reports the first one the player fails. This is what makes a requirement row a gate rather than a label: the same `evaluate` the menu draws is re-run server-side before a role change commits, so a client that skips the menu still hits it. A requirement marked `bAdvisory` is reported to the menu but never denies, which is the opt-out for rows that are informational.
---@realm shared
---@param client Player
---@param character CHARACTER
---@param faction table
---@param class table
---@param skipID? string A requirement id to ignore, used by the exam path to check everything except the exam itself.
---@return boolean bPassed
---@return table|nil failed The requirement definition that was not met.
function CP:EvaluateRequirements(client, character, faction, class, skipID)
    local requirements = self:GetRequirements(faction, class)

    for i = 1, #requirements do
        local definition = requirements[i]
        if ( definition.bAdvisory ) then continue end
        if ( skipID and definition.id == skipID ) then continue end

        local bOk, current, max, bPassed = pcall(definition.evaluate, client, character, class)
        if ( !bOk ) then
            marauth.util:PrintWarning("[npc] requirement \"" .. definition.id .. "\" errored: " .. tostring(current))
            continue
        end

        if ( current == nil ) then continue end
        if ( bPassed == false ) then return false, definition end
    end

    return true
end

--- Runs one requirement's `evaluate` safely and reports whether it applies to the class and whether the character meets it.
---@realm shared
---@param definition table
---@param client Player
---@param character CHARACTER
---@param class table
---@return boolean bApplies
---@return boolean bPassed
local function EvaluateOne(definition, client, character, class)
    local bOk, current, _, bPassed = pcall(definition.evaluate, client, character, class)
    if ( !bOk ) then
        marauth.util:PrintWarning("[npc] requirement \"" .. definition.id .. "\" errored: " .. tostring(current))
        return false, false
    end

    if ( current == nil ) then return false, false end

    return true, bPassed != false
end

--- Meets every requirement a class asks of a character that it does not already meet, through each requirement's `grant`, without changing the character's faction or class. Every unmet requirement is read before any is granted, so a grant that also satisfies another row (a confirmed rank waiving rank points) never stops that row from being granted in its own right. Advisory rows are left alone.
---@realm server
---@param client Player
---@param character CHARACTER
---@param faction table
---@param class table
---@param granter? Player Staff member responsible, passed on to each grant.
---@return table granted Requirement definitions that were unmet and are now met.
---@return table outstanding Requirement definitions still unmet, because they have no `grant` or their grant did not take.
function CP:GrantRequirements(client, character, faction, class, granter)
    local unmet = {}
    local requirements = self:GetRequirements(faction, class)

    for i = 1, #requirements do
        local definition = requirements[i]
        if ( definition.bAdvisory ) then continue end

        local bApplies, bPassed = EvaluateOne(definition, client, character, class)
        if ( bApplies and !bPassed ) then
            unmet[#unmet + 1] = definition
        end
    end

    for i = 1, #unmet do
        local definition = unmet[i]
        if ( !isfunction(definition.grant) ) then continue end

        local bOk, err = pcall(definition.grant, client, character, class, granter)
        if ( !bOk ) then
            marauth.util:PrintWarning("[npc] requirement \"" .. definition.id .. "\" grant errored: " .. tostring(err))
        end
    end

    local granted = {}
    local outstanding = {}

    for i = 1, #unmet do
        local definition = unmet[i]
        local bApplies, bPassed = EvaluateOne(definition, client, character, class)

        if ( !bApplies or bPassed ) then
            granted[#granted + 1] = definition
        else
            outstanding[#outstanding + 1] = definition
        end
    end

    return granted, outstanding
end

--- Returns the ordered list of registered actions.
---@realm shared
---@return table results Array of action definitions in registration order.
function CP:GetActions()
    local results = {}
    for i = 1, #self.actionOrder do
        local def = self.actions[self.actionOrder[i]]
        if ( istable(def) ) then results[#results + 1] = def end
    end

    return results
end

-- ---------------------------------------------------------------------------
-- Built-in "Flag Off" action: leaves the NPC's faction back to default.
-- ---------------------------------------------------------------------------

local function flagOffShouldShow(client, character, class)
    if ( !istable(character) or !istable(class) ) then return false end

    return character:GetFaction() == class.faction
end

local function flagOffDoClick(npc)
    if ( !CLIENT ) then return end
    if ( marauth.npc:IsResultPending() ) then return end
    if ( !IsValid(npc) ) then return end

    marauth.npc:SetResultPending()
    marauth.npc:RequestAction(npc, "leave")
end

CP:RegisterAction("leaveFaction", {
    label      = "@npcs.action.leave",
    shouldShow = flagOffShouldShow,
    doClick    = flagOffDoClick,
})

-- ---------------------------------------------------------------------------
-- Server-side gate. Validates everything before allowing a class change.
-- ---------------------------------------------------------------------------

if ( SERVER ) then
    --- Returns (true) on success, or (false, reason) describing the failure as a human-readable sentence suitable for direct display.
    ---@realm server
    ---@param client Player The player attempting the class change.
    ---@param npc Entity The `marauth_npc` entity being used.
    ---@param classIndex number The target class index.
    ---@param record table The NPC registration record.
    ---@return boolean bCan True if the change is allowed.
    ---@return string|nil reason Human-readable failure reason when denied.
    function CP:CanPlayerBecomeClass(client, npc, classIndex, record)
        if ( !IsValid(client) or !IsValid(npc) ) then return false, "@npcs.result.invalid" end
        if ( npc:GetClass() != "marauth_npc" ) then return false, "@npcs.result.invalid" end
        if ( client:GetPos():DistToSqr(npc:GetPos()) > marauth.npc.USE_RANGE_SQR ) then return false, "@npcs.result.far" end

        local character = client:GetCharacter()
        if ( !istable(character) or !isnumber(character.id) ) then return false, "@npcs.result.nocharacter" end

        if ( !istable(record) ) then return false, "@npcs.result.unregistered" end

        local class = marauth.class:GetByIndex(classIndex)
        if ( !class or class.joinable == false ) then return false, "@npcs.class.notjoinable" end

        local faction = marauth.faction:GetByIndex(class.faction)
        if ( !faction or faction.joinable == false ) then return false, "@npcs.faction.notjoinable" end

        if ( recordFaction(record) != faction.id ) then return false, "@npcs.class.wrongnpc" end

        local max = marauth.class:GetMaxPlayerCount(class)
        if ( max > 0 and character:GetClass() != classIndex and self:GetClassPlayerCount(classIndex) >= max ) then
            return false, "@npcs.class.full"
        end

        local defaultFaction = tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0
        local inventory = character.inventory
        if ( character:GetFaction() == defaultFaction and istable(inventory) and inventory:HasConfiscatable() ) then
            return false, "@npcs.class.contraband"
        end

        local bMet, failed = self:EvaluateRequirements(client, character, faction, class)
        if ( !bMet ) then return false, marauth.language:Pack("npcs.requirement.unmet", failed.label) end

        local ok, reason = hook.Run("CanPlayerBecomeClass", client, character, faction, class, npc, record)
        if ( ok == false ) then return false, reason or "@npcs.result.denied" end

        return true
    end
end

-- ---------------------------------------------------------------------------
-- Type plugin registration.
-- ---------------------------------------------------------------------------

local function validate(record)
    local data = istable(record.data) and record.data or nil
    if ( !data ) then return false, "missing data table" end
    if ( !isstring(data.faction) or data.faction == "" ) then return false, "data.faction missing" end

    return true
end

local function buildPhrase(record)
    local name = marauth.npc:GetDisplayName(record)
    local desc = marauth.npc:GetDisplayDescription(record)
    if ( desc == "" ) then return marauth.language:Get("npcs.phrase.interact", name) end

    return marauth.language:Get("npcs.phrase.interact.desc", name, desc)
end

local function getDisplayName(record)
    local factionId = recordFaction(record)
    if ( !factionId ) then return nil end

    local faction = marauth.faction:Get(factionId)

    return faction and faction.name or nil
end

local function getDisplayColor(record)
    local factionId = recordFaction(record)
    if ( !factionId ) then return nil end

    local faction = marauth.faction:Get(factionId)

    return faction and faction.color or nil
end

local function getDisplayModel(record)
    local factionId = recordFaction(record)
    if ( !factionId ) then return nil end

    local faction = marauth.faction:Get(factionId)
    if ( !istable(faction) or !istable(faction.models) ) then return nil end

    local models = faction.models
    if ( istable(models.male) and models.male[1] ) then return models.male[1] end
    if ( istable(models.female) and models.female[1] ) then return models.female[1] end
    if ( models[1] ) then return models[1] end

    return nil
end

local function onUse(client, entity, record)
    marauth.npc:OpenClient(client, entity)
end

local function onOpen(entity, record)
    if ( IsValid(marauth.ui.npcMenu) ) then
        marauth.ui.npcMenu:Remove()
    end

    local panel = vgui.Create("marauth.npc.class_picker.menu")
    if ( !IsValid(panel) ) then return end

    panel:SetNpc(entity)
    marauth.ui.npcMenu = panel
end

local function handleBecome(client, entity, record, classIndex)
    if ( !isnumber(classIndex) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.class")
        return
    end

    local bCan, reason = CP:CanPlayerBecomeClass(client, entity, classIndex, record)
    if ( !bCan ) then
        marauth.npc:SendResult(client, false, reason)
        return
    end

    local character = client:GetCharacter()
    local class = marauth.class:GetByIndex(classIndex)
    local previousFaction = character:GetFaction()
    local previousClass = character:GetClass()

    character:JoinFactionAndClass(class.faction, classIndex)

    marauth.character:Save(character, function(bSuccess)
        if ( !bSuccess ) then
            character:JoinFactionAndClass(previousFaction, previousClass)
            marauth.npc:SendResult(client, false, "@npcs.result.save")
            return
        end

        if ( !IsValid(client) ) then return end

        if ( istable(character.inventory) ) then character.inventory:NetworkToClient(client) end
        marauth.npc:SendResult(client, true, nil)
    end)
end

--- Returns the player to the default faction with no class. They stay where they stand; a faction carrying `bSelectSpawnOnLeave` has the spawn service move them once the change lands.
local function handleLeave(client, entity, record)
    if ( client:GetPos():DistToSqr(entity:GetPos()) > marauth.npc.USE_RANGE_SQR ) then
        marauth.npc:SendResult(client, false, "@npcs.result.far")
        return
    end

    local character = client:GetCharacter()
    if ( !istable(character) or !isnumber(character.id) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.nocharacter")
        return
    end

    local factionId = recordFaction(record)
    local faction = isstring(factionId) and marauth.faction:Get(factionId) or nil
    if ( !istable(faction) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.faction")
        return
    end

    if ( character:GetFaction() != faction.index ) then
        marauth.npc:SendResult(client, false, "@npcs.result.notinfaction")
        return
    end

    local defaultFaction = tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0
    if ( defaultFaction == 0 ) then
        marauth.npc:SendResult(client, false, "@npcs.result.nodefault")
        return
    end

    local previousFaction = character:GetFaction()
    local previousClass = character:GetClass()

    character:JoinFactionAndClass(defaultFaction, 0)

    marauth.character:Save(character, function(bSuccess)
        if ( !bSuccess ) then
            character:JoinFactionAndClass(previousFaction, previousClass)
            marauth.npc:SendResult(client, false, "@npcs.result.save")
            return
        end

        if ( !IsValid(client) ) then return end

        if ( istable(character.inventory) ) then character.inventory:NetworkToClient(client) end
        marauth.npc:SendResult(client, true, nil)
    end)
end

--- Starts the quiz bound to a class. Validates proximity, eligibility, and that the class actually has a `quizID` before handing off to `marauth.quiz:Start`. The class picker menu stays open so the player can immediately attempt JOIN again after passing.
local function handleTakeQuiz(client, entity, record, classIndex)
    if ( !IsValid(entity) or client:GetPos():DistToSqr(entity:GetPos()) > marauth.npc.USE_RANGE_SQR ) then
        marauth.npc:SendResult(client, false, "@npcs.result.far")
        return
    end

    if ( !isnumber(classIndex) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.class")
        return
    end

    local class = marauth.class:GetByIndex(classIndex)
    if ( !istable(class) or !isstring(class.quizID) or class.quizID == "" ) then
        marauth.npc:SendResult(client, false, "@npcs.result.noquiz")
        return
    end

    local character = client:GetCharacter()
    local faction = marauth.faction:GetByIndex(class.faction)
    local bMet, failed = CP:EvaluateRequirements(client, character, faction, class, "quiz")
    if ( !bMet ) then
        marauth.npc:SendResult(client, false, marauth.language:Pack("npcs.requirement.unmet", failed.label))
        return
    end

    local bStarted, reason = marauth.quiz:Start(client, class.quizID)
    if ( !bStarted ) then
        marauth.npc:SendResult(client, false, marauth.quiz:GetReasonMessage(reason, client, class.quizID))
        return
    end
end

local function onAction(client, entity, record, actionId, payload)
    if ( actionId == "become" ) then
        handleBecome(client, entity, record, payload)
    elseif ( actionId == "leave" ) then
        handleLeave(client, entity, record)
    elseif ( actionId == "take_quiz" ) then
        handleTakeQuiz(client, entity, record, payload)
    else
        marauth.npc:SendResult(client, false, "@npcs.result.unknown")
    end
end

marauth.npc:RegisterType("class_picker", {
    label              = "@npcs.type.classpicker",
    validate           = validate,
    buildPhrase        = buildPhrase,
    getDisplayName     = getDisplayName,
    getDisplayColor    = getDisplayColor,
    getDisplayModel    = getDisplayModel,
    onUse              = onUse,
    onOpen             = onOpen,
    onAction           = onAction,
})

-- ---------------------------------------------------------------------------
-- Quiz integration. Classes opt in by setting `CLASS.quizID = "<registered_id>"`. The requirement reports pass-state in the picker UI, the action exposes a "Take Quiz" button when applicable, and the CanPlayerBecomeClass listener gates JOIN server-side so the requirement can't be bypassed by clients that skip the action.
-- ---------------------------------------------------------------------------

CP:RegisterRequirement("quiz", {
    label = "@npcs.requirement.quiz",
    icon  = "marauth/icons/requirements/quiz.png",
    evaluate = function(client, character, class)
        if ( !istable(class) or !isstring(class.quizID) or class.quizID == "" ) then return end
        if ( !istable(character) ) then return "@npcs.quiz.required", nil, false end

        local bPassed = character:HasPassedQuiz(class.quizID)

        return bPassed and "@npcs.quiz.passed" or "@npcs.quiz.required", nil, bPassed
    end,
    grant = function(client, character, class)
        character:SetQuizPassed(class.quizID, true)
    end,
})

CP:RegisterAction("takeQuiz", {
    label = "@npcs.action.takequiz",
    shouldShow = function(client, character, class)
        if ( !istable(class) or !isstring(class.quizID) or class.quizID == "" ) then return false end
        if ( !istable(character) ) then return false end
        if ( character:HasPassedQuiz(class.quizID) ) then return false end

        return true
    end,
    doClick = function(npc, class)
        if ( !CLIENT ) then return end
        if ( marauth.npc:IsResultPending() ) then return end
        if ( !IsValid(npc) or !istable(class) ) then return end

        marauth.npc:RequestAction(npc, "take_quiz", class.index)
    end,
})

if ( SERVER ) then
    hook.Add("CanPlayerBecomeClass", "marauth.quiz.classPickerGate", function(client, character, faction, class)
        if ( !istable(class) or !isstring(class.quizID) or class.quizID == "" ) then return end
        if ( !istable(character) ) then return false, "@npcs.result.nocharacter" end

        if ( !character:HasPassedQuiz(class.quizID) ) then
            return false, "@npcs.quiz.gate"
        end
    end)
end
