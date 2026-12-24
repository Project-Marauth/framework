local ADDON = ADDON
local INSTRUCTOR = marauth.tutorial.instructor

hook.Remove("WeaponEquip", "marauth.tutorial.instructor.weapon")

--- Resolves a focused step's optional instructor reference and dynamic target on the server.
function INSTRUCTOR:SyncFocusedHint(client)
    local session = self:GetSession(client)

    if ( !session ) then
        return
    end

    local state = marauth.tutorial:GetState(client:GetCharacter())
    local definition = state.focused and marauth.tutorial:Get(state.focused)
    local entry = definition and state.entries[definition.ID]
    local step

    if ( entry and entry.bStarted and !entry.bCompleted and !entry.bAbandoned and marauth.tutorial:CanAccess(client, definition.ID) ) then
        for _, candidate in ipairs(definition.Steps) do
            if ( candidate.Required and !(entry.steps[candidate.ID] and entry.steps[candidate.ID].bComplete) ) then
                step = candidate
                break
            end
        end
    end

    local reference = step and step.Instructor
    local key = reference and ("guide:" .. definition.ID .. ":" .. step.ID)

    if ( session.focusHint and session.focusHint != key ) then
        self:StopHint(client, session.focusHint)
    end

    session.focusHint = key

    if ( !reference ) then
        return
    end

    local fields = istable(reference) and table.Copy(reference.fields or {}) or {}
    local lessonName = isstring(reference) and reference or reference.lesson
    local lesson = lessonName and self.lessons[lessonName]

    if ( lessonName and !lesson ) then
        self:Diagnostic("missing guide lesson " .. lessonName)

        return
    end

    if ( !lesson ) then
        fields.caption = fields.caption or step.Hint or step.Description or step.Name
        fields.onscreen_icon = fields.onscreen_icon or "icon_tip"
        fields.no_icon_target = true
        fields.priority = fields.priority or 35
    end

    if ( istable(reference) and isfunction(reference.ResolveTarget) ) then
        local bOk, target = pcall(reference.ResolveTarget, client)

        if ( bOk and IsValid(target) ) then
            fields.icon_target = target
            fields.no_icon_target = false
        end
    end

    for _, instance in ipairs(session.instances) do
        if ( instance.guideKey == key and !instance.bClosed ) then
            instance.title = step.Name

            for name, value in pairs(fields) do
                if ( self.defaults[name] != nil ) then
                    instance.vars[name] = value
                end
            end

            return
        end
    end

    local instance = self:ShowHint(client, lessonName or key, fields)

    if ( instance ) then
        instance.guideKey = key
        instance.title = step.Name
    end
end

--- Starts the reference script set after the tutorial libraries and runtime are available.
function ADDON:OnLoaded()
    if ( !SERVER ) then
        return
    end

    INSTRUCTOR:ReloadLessons()

    for _, client in player.Iterator() do
        if ( client:GetCharacter() ) then
            INSTRUCTOR:GetLearning(client)
            INSTRUCTOR:SyncFocusedHint(client)
        end
    end
end

--- Reconciles hints independently of reward hooks, including previously rewarded guide restarts.
timer.Create("marauth.tutorial.instructor.focus", 0.5, 0, function()
    for _, client in player.Iterator() do
        if ( client:GetCharacter() ) then
            INSTRUCTOR:SyncFocusedHint(client)
        end
    end
end)

--- Clears only the current guide's contextual hint when restarting its practice.
hook.Add("MarauthTutorialRestarted", "marauth.tutorial.instructor.restart", function(client, tid)
    local session = INSTRUCTOR.sessions[client]

    if ( !session ) then
        return
    end

    local prefix = "guide:" .. tid .. ":"

    for _, instance in ipairs(session.instances) do
        if ( instance.guideKey and instance.guideKey:sub(1, #prefix) == prefix ) then
            instance.bClosed = true
        end
    end
end)

--- Flushes pending learning before a character session is released.
hook.Add("OnCharacterUnloaded", "marauth.tutorial.instructor.unload", function(client, character)
    local session = INSTRUCTOR.sessions[client]

    if ( session and session.bDirty ) then
        marauth.tutorial:Persist(character)
    end

    INSTRUCTOR.sessions[client] = nil

    if ( IsValid(client) ) then
        net.Start("marauth.tutorial.instructor.snapshot")
            net.WriteTable({}, true)
            net.WriteUInt(0, 32)
        net.Send(client)
    end
end)

--- Flushes owner-only learning when a player leaves without a character-switch event.
hook.Add("PlayerDisconnected", "marauth.tutorial.instructor.disconnect", function(client)
    local session = INSTRUCTOR.sessions[client]

    if ( session and session.bDirty ) then
        marauth.tutorial:Persist(session.character)
    end

    INSTRUCTOR.sessions[client] = nil
end)

--- Bridges Source player lifecycle events into registered lesson scripts.
hook.Add("PlayerSpawn", "marauth.tutorial.instructor.spawn", function(client)
    INSTRUCTOR:DispatchEvent(client, "player_spawn", {userid = client:UserID()})
end)

hook.Add("PlayerDeath", "marauth.tutorial.instructor.death", function(client)
    INSTRUCTOR:DispatchEvent(client, "player_death", {userid = client:UserID()})
end)

hook.Add("KeyPress", "marauth.tutorial.instructor.input", function(client, key)
    if ( key == IN_ATTACK ) then
        INSTRUCTOR:DispatchEvent(client, "use_primaryattack")
    end

    if ( key == IN_ATTACK2 ) then
        INSTRUCTOR:DispatchEvent(client, "use_secondaryattack")
    end
end)

--- Routes faction-backed team changes through Source's lifecycle cleanup.
hook.Add("OnPlayerChangedTeam", "marauth.tutorial.instructor.team", function(client, oldTeam, newTeam)
    INSTRUCTOR:DispatchEvent(client, "player_team", {oldteam = oldTeam, team = newTeam})
end)

--- Flushes pending instructor learning during orderly server shutdown.
hook.Add("ShutDown", "marauth.tutorial.instructor.save", function()
    for _, session in pairs(INSTRUCTOR.sessions) do
        if ( session.bDirty ) then marauth.tutorial:Persist(session.character) end
    end
end)
