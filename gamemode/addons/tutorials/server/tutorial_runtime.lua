local ADDON = ADDON

-- ---------------------------------------------------------------------------
-- Hook-mode listener installation
-- ---------------------------------------------------------------------------

-- Stable per-step listener id. Re-registering replaces because hook.Add with the same (eventName, identifier) overwrites the prior callback.
local function listenerId(tid, sid)
    return "marauth.tutorial." .. tid .. "." .. sid
end

-- Installs / replaces a hook-mode listener for one step. The handler walks online players, filters to those with the tutorial in progress and step incomplete, runs the matcher in pcall, and completes on true.
local function installHookListener(def, step)
    local tid = def.ID
    local sid = step.ID

    hook.Add(step.HookName, listenerId(tid, sid), function(...)
        local args = { ... }
        for _, client in player.Iterator() do
            if ( !marauth.util:IsValidPlayer(client) ) then continue end
            if ( !marauth.tutorial:CanAccess(client, tid) ) then continue end

            local character = client:GetCharacter()
            if ( !istable(character) ) then continue end

            local state = character:GetSyncVar("tutorials")
            if ( !istable(state) or !istable(state.entries) ) then continue end

            local entry = state.entries[tid]
            if ( !istable(entry) or !entry.bStarted or entry.bAbandoned or entry.bCompleted ) then continue end

            local stepEntry = istable(entry.steps) and entry.steps[sid]
            if ( istable(stepEntry) and stepEntry.bComplete ) then continue end

            local bOk, bMatched = pcall(step.HookMatcher, client, unpack(args))
            if ( !bOk ) then
                marauth.util:PrintError("[Tutorial] HookMatcher (" .. tid .. "/" .. sid .. ") errored: " .. tostring(bMatched))
                continue
            end

            if ( bMatched == true ) then
                marauth.tutorial:CompleteStep(client, tid, sid)
            end
        end
    end)
end

--- Walks every step of `def` and installs hook-mode listeners. Called on initial registration and on every re-registration.
---@realm server
---@param def table Tutorial definition.
function marauth.tutorial:InstallHookListeners(def)
    if ( !istable(def) or !istable(def.Steps) ) then return end

    self.hookListeners = self.hookListeners or {}

    for _, listener in ipairs(self.hookListeners[def.ID] or {}) do
        hook.Remove(listener.event, listener.id)
    end

    self.hookListeners[def.ID] = {}

    for i = 1, #def.Steps do
        local step = def.Steps[i]
        if ( step.CompletionMode == "hook" ) then
            installHookListener(def, step)
            self.hookListeners[def.ID][#self.hookListeners[def.ID] + 1] = {
                event = step.HookName,
                id = listenerId(def.ID, step.ID),
            }
        end
    end
end

-- Re-install listeners whenever a definition is (re-)registered.
hook.Add("MarauthTutorialRegistered", "marauth.tutorial.runtime.install", function(tid)
    local def = marauth.tutorial:Get(tid)
    if ( !istable(def) ) then return end

    marauth.tutorial:InstallHookListeners(def)
end)

-- ---------------------------------------------------------------------------
-- Condition-mode polling
-- ---------------------------------------------------------------------------

-- Returns the per-player ephemeral table that tracks last-check time per (tid, sid) for condition-mode steps. Lives on the client table so it dies with the player.
local function getCondTickTable(client)
    if ( !istable(client.marauthTutorialCondTick) ) then
        client.marauthTutorialCondTick = {}
    end

    return client.marauthTutorialCondTick
end

local function condKey(tid, sid)
    return tid .. ":" .. sid
end

-- One condition-step evaluation: respects per-step interval and completes the step on a true result.
local function evaluateConditionStep(client, character, def, step)
    local now = CurTime()
    local interval = step.ConditionInterval or marauth.tutorial.config.conditionInterval or 1
    local tickTable = getCondTickTable(client)
    local key = condKey(def.ID, step.ID)
    local last = tickTable[key] or 0

    if ( now - last < interval ) then return end

    tickTable[key] = now

    local bOk, bResult = pcall(step.ConditionCheck, client)
    if ( !bOk ) then
        marauth.util:PrintError("[Tutorial] ConditionCheck (" .. def.ID .. "/" .. step.ID .. ") errored: " .. tostring(bResult))
        return
    end

    if ( bResult == true ) then
        marauth.tutorial:CompleteStep(client, def.ID, step.ID)
    end
end

-- The shared tick handler. Called at config.conditionInterval: each step further gates by its own ConditionInterval inside evaluate().
local function conditionTick()
    local definitions = marauth.tutorial:GetAll()
    if ( !istable(definitions) ) then return end

    if ( player.GetCount() <= 0 ) then return end

    for tid, def in pairs(definitions) do
        if ( !istable(def) or !istable(def.Steps) ) then continue end

        for i = 1, #def.Steps do
            local step = def.Steps[i]
            if ( step.CompletionMode != "condition" ) then continue end

            for _, client in player.Iterator() do
                if ( !marauth.util:IsValidPlayer(client) ) then continue end
                if ( !marauth.tutorial:CanAccess(client, tid) ) then continue end

                local character = client:GetCharacter()
                if ( !istable(character) ) then continue end

                local state = character:GetSyncVar("tutorials")
                if ( !istable(state) or !istable(state.entries) ) then continue end

                local entry = state.entries[tid]
                if ( !istable(entry) or !entry.bStarted or entry.bAbandoned or entry.bCompleted ) then continue end

                local stepEntry = istable(entry.steps) and entry.steps[step.ID]
                if ( istable(stepEntry) and stepEntry.bComplete ) then continue end

                evaluateConditionStep(client, character, def, step)
            end
        end
    end
end

--- (Re)creates the condition-polling timer with the configured interval. Called once at addon load; an existing timer of the same name is replaced.
---@realm server
function marauth.tutorial:StartConditionTimer()
    if ( timer.Exists("marauth.tutorial.condition") ) then
        timer.Remove("marauth.tutorial.condition")
    end

    local interval = self.config.conditionInterval or 1
    timer.Create("marauth.tutorial.condition", interval, 0, conditionTick)
end

marauth.tutorial:StartConditionTimer()

-- ---------------------------------------------------------------------------
-- Auto-start + on-character-loaded sync
-- ---------------------------------------------------------------------------

-- Returns true when `def`'s AutoStart should be evaluated for `client` on character load. Skips when the definition isn't AutoStart, when the global kill switch is off, when the tutorial is non-repeatable and already completed, or when it's already started.
local function shouldEvaluateAutoStart(def, character)
    if ( !def.AutoStart ) then return false end
    if ( !marauth.tutorial.config.bAutoStartEnabled ) then return false end

    local state = character:GetSyncVar("tutorials")
    if ( !istable(state) or !istable(state.entries) ) then return true end

    local entry = state.entries[def.ID]
    if ( !istable(entry) ) then return true end

    if ( entry.bStarted and !entry.bCompleted and !entry.bAbandoned ) then return false end
    if ( entry.bCompleted and !def.Repeatable ) then return false end

    return true
end

-- Builds a network-safe copy of the registry: strips function fields so SFS encoding doesn't choke, keeps display data the client UI needs.
local function buildRegistryPayload(client)
    local out = {}
    local definitions = marauth.tutorial:GetAll()

    for id, def in pairs(definitions) do
        if ( !marauth.tutorial:CanAccess(client, id) ) then continue end

        local steps = {}
        for i = 1, #def.Steps do
            local s = def.Steps[i]
            steps[i] = {
                ID = s.ID,
                Name = s.Name,
                Description = s.Description,
                Hint = s.Hint,
                Required = s.Required,
                Icon = s.Icon,
                CompletionMode = s.CompletionMode,
            }
        end

        out[id] = {
            ID = def.ID,
            Name = def.Name,
            Description = def.Description,
            Category = def.Category,
            Icon = def.Icon,
            CompletionMode = def.CompletionMode,
            Repeatable = def.Repeatable,
            Faction = def.Faction,
            Steps = steps,
        }
    end

    return out
end

--- Pushes only currently accessible guide definitions, stripping server callbacks from the payload. Sent at the end of the tick, so the several triggers of one character load share one message.
---@realm server
---@param client Player Recipient of the registry payload.
function marauth.tutorial:SyncRegistry(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local timerName = "marauth.tutorial.registry." .. client:EntIndex()
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, 0, 1, function()
        if ( !IsValid(client) ) then return end

        local definitionsValue = buildRegistryPayload(client)

        net.Start("marauth.tutorial.registry")
            net.WriteTable(definitionsValue)
        net.Send(client)
    end)
end

--- Unpins newly restricted guides and replaces the visible registry immediately after a faction change.
function ADDON:OnCharacterFactionChanged(character)
    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    local focused = marauth.tutorial:GetFocused(character)
    if ( focused and !marauth.tutorial:CanAccess(client, focused) ) then
        marauth.tutorial:SetFocused(client, nil)
    end

    marauth.tutorial:SyncRegistry(client)
    marauth.tutorial:SyncState(client)
end

--- Framework hook fired after a character finishes loading. Pushes the registry and state, then runs the auto-start pass.
---@realm server
---@param client Player Owning player.
---@param character table Character that finished loading.
function ADDON:OnCharacterLoaded(client, character)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !istable(character) ) then return end

    marauth.tutorial.instructor:GetLearning(client)

    self:OnCharacterFactionChanged(character)

    local definitions = marauth.tutorial:GetAll()
    for id, def in pairs(definitions) do
        if ( !shouldEvaluateAutoStart(def, character) ) then continue end

        local bShouldStart = true
        if ( isfunction(def.AutoStartCondition) ) then
            local bOk, bResult = pcall(def.AutoStartCondition, client)
            if ( !bOk ) then
                marauth.util:PrintError("[Tutorial] AutoStartCondition (" .. id .. ") errored: " .. tostring(bResult))
                bShouldStart = false
            else
                bShouldStart = bResult == true
            end
        end

        if ( bShouldStart ) then
            marauth.tutorial:Start(client, id)
        end
    end
end

-- Sends the registry once to every online player with a loaded character.
local function resyncOnlinePlayers()
    for _, client in player.Iterator() do
        if ( !marauth.util:IsValidPlayer(client) ) then continue end
        if ( !istable(client:GetCharacter()) ) then continue end

        marauth.tutorial:SyncRegistry(client)
    end
end

-- Push the registry to online players after definitions are registered post-character-load (covers hot reload). Coalesced into one send per player, since a reload registers every guide in the same frame and a full registry per registration overflows the client's reliable channel.
hook.Add("MarauthTutorialRegistered", "marauth.tutorial.runtime.resync", function()
    timer.Create("marauth.tutorial.resync", 0.5, 1, resyncOnlinePlayers)
end)

-- Backfill: install hook-mode listeners for any definitions that were already registered before this runtime file loaded. The hook-Add path in marauth.tutorial:Register only catches future registrations, so consumer addons that loaded ahead of `tutorials/` (alphabetically earlier names) need this pass to wire up their listeners.
for _, def in pairs(marauth.tutorial:GetAll()) do
    marauth.tutorial:InstallHookListeners(def)
end
