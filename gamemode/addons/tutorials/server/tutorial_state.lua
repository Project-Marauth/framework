-- ---------------------------------------------------------------------------
-- Internal helpers
-- ---------------------------------------------------------------------------

--- Returns mutable tutorial state, restoring persisted progress when needed; Persist snapshots changes into stored character data.
local function getMutableState(character)
    if ( !istable(character) ) then return nil end

    local state = character:GetSyncVar("tutorials")
    if ( !istable(state) ) then
        state = table.Copy(character:GetStoredSyncVar("tutorials", {entries = {}}))
        character:SetSyncVar("tutorials", state, marauth.sync.enums.TYPE.RECIPIENTS, character:GetPlayer())
    end

    if ( !istable(state.entries) ) then
        state.entries = {}
    end

    return state
end

-- Returns the per-tutorial entry, allocating an empty (non-started) entry if it doesn't exist yet. Mutating the returned table mutates the persisted state.
local function getOrCreateEntry(state, tid)
    if ( !istable(state.entries[tid]) ) then
        state.entries[tid] = {
            bStarted = false,
            bCompleted = false,
            bAbandoned = false,
            startedAt = 0,
            completedAt = 0,
            steps = {},
        }
    end

    if ( !istable(state.entries[tid].steps) ) then
        state.entries[tid].steps = {}
    end

    return state.entries[tid]
end

--- Pushes the current state blob for the given client's character to that client at the end of the tick. Used after every mutation so the UI refreshes live; a character load starts several guides at once, and they share one message.
---@realm server
---@param client Player Recipient of the state payload.
function marauth.tutorial:SyncState(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local timerName = "marauth.tutorial.state." .. client:EntIndex()
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, 0, 1, function()
        if ( !IsValid(client) ) then return end

        local character = client:GetCharacter()
        if ( !istable(character) ) then return end

        local state = getMutableState(character)

        net.Start("marauth.tutorial.state")
            net.WriteTable(state)
        net.Send(client)
    end)
end

--- Copies the live state into the character's stored data at once, so a save from any other path already has it, and networks and saves it at the end of the tick. Several changes in one tick cost one message and one save.
---@realm server
---@param character table Character to persist.
function marauth.tutorial:Persist(character)
    if ( !istable(character) ) then
        return
    end

    local state = character:GetSyncVar("tutorials")
    if ( istable(state) ) then
        character.data = character.data or {}
        character.data.tutorials = table.Copy(state)
    end

    local timerName = "marauth.tutorial.persist." .. tostring(character:GetID())
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, 0, 1, function()
        local current = character:GetSyncVar("tutorials")

        if ( istable(current) ) then
            local client = character:GetPlayer()
            character:SetStoredSyncVar("tutorials", table.Copy(current), marauth.sync.enums.TYPE.RECIPIENTS, IsValid(client) and client or {})
        end

        marauth.character:Save(character)
    end)
end

--- Runs `fn(...)` in a pcall, logging through PrintError if it raises. Keeps consumer-supplied callbacks (OnStart, HookMatcher, etc.) from crashing the lifecycle.
---@realm server
---@param label string Label used in the error log when `fn` raises.
---@param fn function|nil Callback to invoke; a nil callback is treated as a successful no-op.
---@param ... any Arguments forwarded to `fn`.
---@return boolean bOk True when `fn` was absent or completed without error.
function marauth.tutorial:SafeCall(label, fn, ...)
    if ( !isfunction(fn) ) then return true end

    local bOk, err = pcall(fn, ...)
    if ( !bOk ) then
        marauth.util:PrintError("[Tutorial] " .. tostring(label) .. " errored: " .. tostring(err))
    end

    return bOk
end

-- ---------------------------------------------------------------------------
-- Lifecycle: Start
-- ---------------------------------------------------------------------------

--- Starts a tutorial for `client`. No-op if the tutorial is already started for the character. Auto-focuses the tutorial when the character has no current focus and `config.bAutoFocusOnStart` is on. Fires `CanPlayerStartTutorial(client, tid)` before starting, return false to refuse. Fires `MarauthTutorialStarted` (and `MarauthTutorialFocusChanged` when auto-focus actually changes focus).
---@realm server
---@param client Player Owning player.
---@param tid string Tutorial ID.
---@return boolean bStarted True when the tutorial transitioned to started.
function marauth.tutorial:Start(client, tid)
    if ( !self:CanAccess(client, tid) ) then return false end

    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] Start: invalid client.")
        return false
    end

    local def = self:Get(tid)
    if ( !istable(def) ) then
        marauth.util:PrintError("[Tutorial] Start: unknown tutorial '" .. tostring(tid) .. "'.")
        return false
    end

    if ( hook.Run("CanPlayerStartTutorial", client, tid) == false ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local state = getMutableState(character)
    local entry = getOrCreateEntry(state, tid)

    if ( entry.bStarted and !entry.bCompleted ) then
        return false
    end

    if ( entry.bCompleted and !def.Repeatable ) then
        return false
    end

    state.entries[tid] = {
        bStarted = true,
        bCompleted = false,
        bAbandoned = false,
        startedAt = os.time(),
        completedAt = 0,
        steps = {},
        rewardedSteps = entry.rewardedSteps,
        bCompletionRewarded = entry.bCompletionRewarded,
    }

    self:SafeCall("OnStart(" .. tid .. ")", def.OnStart, client)

    local oldFocused = state.focused
    if ( marauth.tutorial.config.bAutoFocusOnStart and oldFocused == nil ) then
        state.focused = tid
    end

    self:Persist(character)
    self:SyncState(client)

    hook.Run("MarauthTutorialStarted", client, tid)

    if ( state.focused != oldFocused ) then
        hook.Run("MarauthTutorialFocusChanged", client, state.focused, oldFocused)
    end

    return true
end

-- ---------------------------------------------------------------------------
-- Lifecycle: CompleteStep
-- ---------------------------------------------------------------------------

--- Marks a step complete and syncs progress; reward callbacks and completion hooks run only for previously unearned steps or guides, preventing player-initiated restarts from duplicating rewards.
---@realm server
---@param client Player Owning player.
---@param tid string Tutorial ID.
---@param sid string Step ID.
---@return boolean bCompleted True when the step transitioned to complete.
function marauth.tutorial:CompleteStep(client, tid, sid)
    if ( !self:CanAccess(client, tid) ) then return false end

    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] CompleteStep: invalid client.")
        return false
    end

    local def = self:Get(tid)
    if ( !istable(def) ) then return false end

    local step = self:GetStep(tid, sid)
    if ( !istable(step) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local state = getMutableState(character)
    local entry = state.entries[tid]
    if ( !istable(entry) or !entry.bStarted or entry.bCompleted or entry.bAbandoned ) then return false end

    if ( istable(entry.steps[sid]) and entry.steps[sid].bComplete ) then
        return false
    end

    entry.steps[sid] = { bComplete = true, completedAt = os.time() }

    entry.rewardedSteps = entry.rewardedSteps or {}
    if ( !entry.rewardedSteps[sid] ) then
        entry.rewardedSteps[sid] = true
        self:SafeCall("step.OnComplete(" .. tid .. "/" .. sid .. ")", step.OnComplete, client)
        hook.Run("MarauthTutorialStepCompleted", client, tid, sid)
    end

    local bTutorialComplete = self:IsComplete(character, tid)
    local oldFocused = state.focused
    local bFirstCompletion = !entry.bCompletionRewarded

    if ( bTutorialComplete ) then
        entry.bCompleted = true
        entry.completedAt = os.time()

        if ( state.focused == tid ) then
            state.focused = nil
        end

        if ( bFirstCompletion ) then
            entry.bCompletionRewarded = true
            self:SafeCall("OnComplete(" .. tid .. ")", def.OnComplete, client)
        end

        if ( marauth.tutorial.config.bCelebrateCompletion and istable(marauth.notifications) ) then
            local typeId = MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_NOTICE
            marauth.notifications:Send(client, marauth.language:Pack("tutorials.complete.notify", def.Name), typeId, 7)
        end
    end

    self:Persist(character)
    self:SyncState(client)

    if ( bTutorialComplete ) then
        if ( bFirstCompletion ) then hook.Run("MarauthTutorialCompleted", client, tid) end

        if ( state.focused != oldFocused ) then
            hook.Run("MarauthTutorialFocusChanged", client, state.focused, oldFocused)
        end
    end

    return true
end

--- Restarts an assigned guide without replaying previously earned reward callbacks or altering other guides.
---@realm server
---@return boolean bRestarted
function marauth.tutorial:Restart(client, tid)
    if ( !IsValid(client) or !marauth.util:IsValidPlayer(client) or !isstring(tid) or #tid > 96 ) then return false end
    if ( !self:CanAccess(client, tid) ) then return false end

    local def = self:Get(tid)
    local character = client:GetCharacter()
    if ( !istable(def) or !istable(character) ) then return false end

    local state = getMutableState(character)
    local previous = state.entries[tid]
    if ( !istable(previous) or !previous.bStarted ) then return false end
    if ( hook.Run("CanPlayerRestartTutorial", client, tid) == false ) then return false end
    if ( ( client.marauthTutorialRestartAt or 0 ) > CurTime() ) then return false end

    client.marauthTutorialRestartAt = CurTime() + 5
    local rewarded = previous.rewardedSteps or {}
    for sid, step in pairs(previous.steps or {}) do
        if ( step.bComplete ) then rewarded[sid] = true end
    end

    local oldFocused = state.focused
    state.entries[tid] = {
        bStarted = true,
        bCompleted = false,
        bAbandoned = false,
        startedAt = os.time(),
        completedAt = 0,
        steps = {},
        rewardedSteps = rewarded,
        bCompletionRewarded = previous.bCompletionRewarded or previous.bCompleted or false,
    }
    state.focused = tid
    hook.Run("MarauthTutorialRestarted", client, tid)
    self:Persist(character)
    self:SyncState(client)
    if ( oldFocused != tid ) then hook.Run("MarauthTutorialFocusChanged", client, tid, oldFocused) end

    return true
end

-- ---------------------------------------------------------------------------
-- Lifecycle: Reset / Abandon
-- ---------------------------------------------------------------------------

--- Wipes per-character progress for the tutorial. Fires `MarauthTutorialReset` and clears focus when the reset tutorial was focused.
---@realm server
---@param client Player Owning player.
---@param tid string Tutorial ID.
---@return boolean bReset True when progress existed and was wiped.
function marauth.tutorial:Reset(client, tid)
    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] Reset: invalid client.")
        return false
    end

    local def = self:Get(tid)
    if ( !istable(def) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local state = getMutableState(character)
    if ( !istable(state.entries[tid]) ) then return false end

    state.entries[tid] = nil

    local oldFocused = state.focused
    if ( oldFocused == tid ) then
        state.focused = nil
    end

    self:Persist(character)
    self:SyncState(client)

    hook.Run("MarauthTutorialReset", client, tid)

    if ( state.focused != oldFocused ) then
        hook.Run("MarauthTutorialFocusChanged", client, state.focused, oldFocused)
    end

    return true
end

--- Marks a tutorial as abandoned. State is preserved (so the user can see what they walked away from), but the tutorial is no longer considered active for hook-mode or condition-mode completion.
---@realm server
---@param client Player Owning player.
---@param tid string Tutorial ID.
---@return boolean bAbandoned True when the tutorial transitioned to abandoned.
function marauth.tutorial:Abandon(client, tid)
    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] Abandon: invalid client.")
        return false
    end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local state = getMutableState(character)
    local entry = state.entries[tid]
    if ( !istable(entry) or !entry.bStarted or entry.bAbandoned or entry.bCompleted ) then
        return false
    end

    entry.bAbandoned = true

    local oldFocused = state.focused
    if ( oldFocused == tid ) then
        state.focused = nil
    end

    self:Persist(character)
    self:SyncState(client)

    hook.Run("MarauthTutorialAbandoned", client, tid)

    if ( state.focused != oldFocused ) then
        hook.Run("MarauthTutorialFocusChanged", client, state.focused, oldFocused)
    end

    return true
end

-- ---------------------------------------------------------------------------
-- Focus
-- ---------------------------------------------------------------------------

--- Pins (or clears) the HUD focus for `client`. Pass nil for `tid` to unfocus. The tutorial must be started, not abandoned, and not completed for it to be focusable. Fires `MarauthTutorialFocusChanged` when focus actually changes.
---@realm server
---@param client Player Owning player.
---@param tid? string Tutorial ID to focus, or nil to clear focus.
---@return boolean bChanged True when focus actually changed.
function marauth.tutorial:SetFocused(client, tid)
    if ( tid != nil and !self:CanAccess(client, tid) ) then return false end

    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] SetFocused: invalid client.")
        return false
    end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local state = getMutableState(character)
    local oldFocused = state.focused

    if ( tid == nil ) then
        if ( oldFocused == nil ) then return false end

        state.focused = nil
    else
        if ( !isstring(tid) ) then
            marauth.util:PrintError("[Tutorial] SetFocused: tid must be a string or nil.")
            return false
        end

        local entry = state.entries[tid]
        if ( !istable(entry) or !entry.bStarted or entry.bAbandoned or entry.bCompleted ) then
            return false
        end

        if ( oldFocused == tid ) then return false end

        state.focused = tid
    end

    self:Persist(character)
    self:SyncState(client)

    hook.Run("MarauthTutorialFocusChanged", client, state.focused, oldFocused)

    return true
end

-- ---------------------------------------------------------------------------
-- UI push
-- ---------------------------------------------------------------------------

--- Pushes an "open the tutorials tab" message to the client. When `tid` is given, the client opens directly into that tutorial's checklist view; otherwise it opens the overview.
---@realm server
---@param client Player Recipient of the open message.
---@param tid? string Tutorial ID to open directly, or nil for the overview.
function marauth.tutorial:OpenUI(client, tid)
    if ( tid != nil and !self:CanAccess(client, tid) ) then return end

    if ( !marauth.util:IsValidPlayer(client) ) then
        marauth.util:PrintError("[Tutorial] OpenUI: invalid client.")
        return
    end

    net.Start("marauth.tutorial.open")
        net.WriteBool(tid != nil)
        if ( tid != nil ) then
            net.WriteString(tid)
        end
    net.Send(client)
end
