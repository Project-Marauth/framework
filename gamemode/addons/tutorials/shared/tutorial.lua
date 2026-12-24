---@class marauth.tutorial
--- Shared tutorial registry, state accessors, and read-only progress queries.
---@field definitions table<string, table> Registered tutorial definitions keyed by tutorial ID.
marauth.tutorial.definitions = marauth.tutorial.definitions or {}

local VALID_TUTORIAL_MODES = { required = true, all = true }
local VALID_STEP_MODES = { manual = true, hook = true, condition = true }

-- ---------------------------------------------------------------------------
-- Validation helpers
-- ---------------------------------------------------------------------------

local function isNonEmptyString(value)
    return isstring(value) and value != ""
end

-- Validates and normalizes a single step definition in place. Returns (true) on success, (false, reason) on failure.
local function validateStep(step, tutorialId)
    if ( !istable(step) ) then
        return false, "step is not a table"
    end

    if ( !isNonEmptyString(step.ID) ) then
        return false, "step.ID must be a non-empty string"
    end

    if ( !isNonEmptyString(step.Name) ) then
        return false, "step '" .. tostring(step.ID) .. "'.Name must be a non-empty string"
    end

    step.CompletionMode = step.CompletionMode or "manual"
    if ( !VALID_STEP_MODES[step.CompletionMode] ) then
        return false, "step '" .. step.ID .. "'.CompletionMode must be 'manual', 'hook', or 'condition'"
    end

    if ( step.Required == nil ) then
        step.Required = true
    end

    if ( step.Instructor != nil and !isstring(step.Instructor) and !istable(step.Instructor) ) then
        return false, "step '" .. step.ID .. "'.Instructor must be a lesson name or descriptor"
    end

    if ( step.CompletionMode == "hook" ) then
        if ( !isNonEmptyString(step.HookName) ) then
            return false, "hook step '" .. step.ID .. "' requires HookName"
        end

        if ( !isfunction(step.HookMatcher) ) then
            return false, "hook step '" .. step.ID .. "' requires HookMatcher function"
        end
    elseif ( step.CompletionMode == "condition" ) then
        if ( !isfunction(step.ConditionCheck) ) then
            return false, "condition step '" .. step.ID .. "' requires ConditionCheck function"
        end

        step.ConditionInterval = isnumber(step.ConditionInterval) and step.ConditionInterval or nil
    end

    return true
end

-- Validates the full tutorial definition. Returns (true) on success, (false, reason) on failure. Mutates the definition to fill defaults.
local function validateDefinition(def)
    if ( !istable(def) ) then
        return false, "definition must be a table"
    end

    if ( !isNonEmptyString(def.ID) ) then
        return false, "definition.ID must be a non-empty string"
    end

    if ( !isNonEmptyString(def.Name) ) then
        return false, "definition '" .. tostring(def.ID) .. "'.Name must be a non-empty string"
    end

    if ( def.Faction != nil and ( !isnumber(def.Faction) or def.Faction < 1 or def.Faction % 1 != 0 ) ) then
        return false, "definition '" .. def.ID .. "'.Faction must be a faction enum"
    end

    def.CompletionMode = def.CompletionMode or "required"
    if ( !VALID_TUTORIAL_MODES[def.CompletionMode] ) then
        return false, "definition '" .. def.ID .. "'.CompletionMode must be 'required' or 'all'"
    end

    if ( def.Repeatable == nil ) then
        def.Repeatable = false
    end

    if ( def.AutoStart == nil ) then
        def.AutoStart = false
    end

    if ( !istable(def.Steps) or #def.Steps == 0 ) then
        return false, "definition '" .. def.ID .. "'.Steps must be a non-empty array"
    end

    local seenStepIds = {}
    for i = 1, #def.Steps do
        local step = def.Steps[i]
        local bOk, reason = validateStep(step, def.ID)
        if ( !bOk ) then
            return false, "definition '" .. def.ID .. "': " .. tostring(reason)
        end

        if ( seenStepIds[step.ID] ) then
            return false, "definition '" .. def.ID .. "' has duplicate step ID '" .. step.ID .. "'"
        end

        seenStepIds[step.ID] = true
    end

    return true
end

-- ---------------------------------------------------------------------------
-- Registry
-- ---------------------------------------------------------------------------

--- Registers a tutorial definition; optional `Faction = FACTION_*` restricts visibility and actions to that faction. Re-registering an existing ID replaces it for hot reload.
---@realm shared
---@param def table Definition table (see CLAUDE-side spec for schema).
---@return boolean success
---@return string|nil errorMessage Set when success is false.
function marauth.tutorial:Register(def)
    local bOk, reason = validateDefinition(def)
    if ( !bOk ) then
        marauth.util:PrintError("[Tutorial] Register failed: " .. tostring(reason))
        return false, reason
    end

    self.definitions[def.ID] = def

    hook.Run("MarauthTutorialRegistered", def.ID)

    return true
end

--- Returns the registered definition for `id`, or nil if not registered.
---@realm shared
---@param id string Tutorial ID.
---@return table|nil definition
function marauth.tutorial:Get(id)
    if ( !isNonEmptyString(id) ) then return nil end

    return self.definitions[id]
end

--- Tests the optional `Faction = FACTION_*` registry field against the current character; omitting it makes a guide faction-independent.
---@realm shared
---@param client Player
---@param tid string
---@return boolean bAllowed
function marauth.tutorial:CanAccess(client, tid)
    local def = self:Get(tid)

    if ( !istable(def) or !IsValid(client) ) then
        return false
    end

    if ( isfunction(def.CanAccess) and def.CanAccess(client) != true ) then
        return false
    end

    if ( def.Faction == nil ) then
        return true
    end

    local character = client:GetCharacter()

    return character != nil and character:GetFaction() == def.Faction
end

--- Returns the full id→definition map. The returned table is the live registry; callers must not mutate it.
---@realm shared
---@return table<string, table> definitions
function marauth.tutorial:GetAll()
    return self.definitions
end

--- Resolves a step definition by tutorial id and step id.
---@realm shared
---@param tid string Tutorial ID.
---@param sid string Step ID.
---@return table|nil step
---@return number|nil index 1-based position in def.Steps.
function marauth.tutorial:GetStep(tid, sid)
    local def = self:Get(tid)
    if ( !istable(def) ) then return nil end

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( step.ID == sid ) then
            return step, i
        end
    end

    return nil
end

-- ---------------------------------------------------------------------------
-- State accessor (realm-aware)
-- ---------------------------------------------------------------------------

--- Returns the per-character tutorials state blob. On the server, reads `character:GetSyncVar("tutorials")`. On the client, returns the locally synced state: `character` is accepted but ignored because clients only ever see their own state. The result is always a table with `focused` and `entries` fields.
---@realm shared
---@param character table|nil Character object (server-side); ignored on the client.
---@return table state State blob with `focused` and `entries` fields.
function marauth.tutorial:GetState(character)
    if ( SERVER ) then
        if ( !istable(character) ) then
            return { focused = nil, entries = {} }
        end

        local state = character:GetSyncVar("tutorials")
        if ( !istable(state) ) then
            return { focused = nil, entries = {} }
        end

        state.entries = istable(state.entries) and state.entries or {}
        return state
    end

    if ( istable(self.client) and istable(self.client.state) ) then
        local state = self.client.state
        state.entries = istable(state.entries) and state.entries or {}
        return state
    end

    return { focused = nil, entries = {} }
end

-- Internal: fetches a per-tutorial entry from the state blob (or nil).
local function getEntry(self, character, tid)
    local state = self:GetState(character)
    return state.entries[tid]
end

-- ---------------------------------------------------------------------------
-- Read-only queries
-- ---------------------------------------------------------------------------

--- Returns true when the named step is complete for `character` in the given tutorial. Returns false when the tutorial isn't started, the step doesn't exist, or the step is incomplete.
---@realm shared
---@param character table Character object.
---@param tid string Tutorial ID.
---@param sid string Step ID.
---@return boolean bComplete
function marauth.tutorial:IsStepComplete(character, tid, sid)
    local entry = getEntry(self, character, tid)
    if ( !istable(entry) or !istable(entry.steps) ) then return false end

    local stepEntry = entry.steps[sid]

    return istable(stepEntry) and stepEntry.bComplete == true
end

--- Returns true when the tutorial as a whole is complete for `character`, respecting the definition's CompletionMode. "required" (default): all required steps complete. "all": every step complete.
---@realm shared
---@param character table Character object.
---@param tid string Tutorial ID.
---@return boolean bComplete
function marauth.tutorial:IsComplete(character, tid)
    local entry = getEntry(self, character, tid)
    if ( !istable(entry) ) then return false end
    if ( entry.bCompleted ) then return true end

    local def = self:Get(tid)
    if ( !istable(def) ) then return false end

    local mode = def.CompletionMode or "required"
    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( mode == "all" or step.Required ) then
            if ( !self:IsStepComplete(character, tid, step.ID) ) then
                return false
            end
        end
    end

    return true
end

--- Returns a structured progress report for the tutorial.
---@realm shared
---@param character table Character object.
---@param tid string Tutorial ID.
---@return table progress Report with bStarted, bCompleted, bAbandoned, steps={[sid]=boolean}, completedCount, totalCount, requiredCount.
function marauth.tutorial:GetProgress(character, tid)
    local def = self:Get(tid)
    local entry = getEntry(self, character, tid)
    local progress = {
        bStarted = istable(entry) and entry.bStarted == true,
        bCompleted = istable(entry) and entry.bCompleted == true,
        bAbandoned = istable(entry) and entry.bAbandoned == true,
        steps = {},
        completedCount = 0,
        totalCount = 0,
        requiredCount = 0,
    }

    if ( !istable(def) ) then return progress end

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        local bDone = self:IsStepComplete(character, tid, step.ID)
        progress.steps[step.ID] = bDone
        progress.totalCount = progress.totalCount + 1

        if ( step.Required ) then
            progress.requiredCount = progress.requiredCount + 1
        end

        if ( bDone ) then
            progress.completedCount = progress.completedCount + 1
        end
    end

    return progress
end

--- Returns the next-incomplete required step's ID in declaration order, or nil when the tutorial has no remaining required steps.
---@realm shared
---@param character table Character object.
---@param tid string Tutorial ID.
---@return string|nil sid
function marauth.tutorial:GetActiveStep(character, tid)
    local def = self:Get(tid)
    if ( !istable(def) ) then return nil end

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( step.Required and !self:IsStepComplete(character, tid, step.ID) ) then
            return step.ID
        end
    end

    return nil
end

--- Returns the focused tutorial id for `character`, or nil when no tutorial is focused.
---@realm shared
---@param character table Character object.
---@return string|nil tid
function marauth.tutorial:GetFocused(character)
    local state = self:GetState(character)
    return state.focused
end
