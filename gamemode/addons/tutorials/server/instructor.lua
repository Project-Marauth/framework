local INSTRUCTOR = marauth.tutorial.instructor

local BRIDGED_EVENTS = {
    player_spawn = true,
    player_death = true,
    player_team = true,
    instructor_server_hint_create = true,
    instructor_server_hint_stop = true,
    instructor_primaryattack = true,
    use_primaryattack = true,
    use_secondaryattack = true,
}

--- Forwards native Source game events through each recipient's own lesson conditions.
function INSTRUCTOR:DispatchEngineEvent(name, event)
    if ( !istable(event) ) then
        return
    end

    for _, client in player.Iterator() do
        if ( client:GetCharacter() ) then
            self:DispatchEvent(client, name, event)
        end
    end
end

--- Subscribes file-authored lessons to native game events without duplicating explicit input bridges.
function INSTRUCTOR:BindLessonEvents(lesson)
    self.eventBindings = self.eventBindings or {}

    for _, kind in ipairs({"open", "close", "success"}) do
        for _, block in ipairs(lesson.events[kind] or {}) do
            local name = block.name

            if ( BRIDGED_EVENTS[name] or self.eventBindings[name] ) then
                continue
            end

            self.eventBindings[name] = true
            gameevent.Listen(name)

            hook.Add(name, "marauth.tutorial.instructor.event." .. name, function(event)
                INSTRUCTOR:DispatchEngineEvent(name, event)
            end)
        end
    end
end

--- Returns the current character's instructor learning without replacing existing tutorial progress.
function INSTRUCTOR:GetLearning(client)
    local character = IsValid(client) and client:GetCharacter()

    if ( !character ) then
        return nil
    end

    local state = character:GetSyncVar("tutorials")

    if ( !istable(state) ) then
        state = table.Copy(character:GetStoredSyncVar("tutorials", {entries = {}}))
        character:SetSyncVar("tutorials", state, marauth.sync.enums.TYPE.RECIPIENTS, client)
    end

    state.instructor = state.instructor or {lessons = {}}
    state.instructor.lessons = state.instructor.lessons or {}

    local version = self.lessons["version number"]
    local number = version and version.successLimit or 0

    if ( (tonumber(state.instructor.version) or 0) < number ) then
        state.instructor = {version = number, lessons = {}}
    end

    state.instructor.version = state.instructor.version or number

    return state.instructor
end

--- Returns a session scoped to the player's current character.
function INSTRUCTOR:GetSession(client)
    if ( !IsValid(client) or !client:GetCharacter() ) then
        return nil
    end

    local session = self.sessions[client]

    if ( !session or session.character != client:GetCharacter() ) then
        session = {client = client, character = client:GetCharacter(), instances = {}, serial = 0, nextSend = 0}
        self.sessions[client] = session
    end

    return session
end

--- Tests Source's display-or-success learning limits.
function INSTRUCTOR:IsLearned(client, lesson)
    local learning = self:GetLearning(client)

    if ( !learning ) then
        return false
    end

    local entry = learning.lessons[lesson.name] or {}

    return (lesson.displayLimit > 0 and (entry.display or 0) >= lesson.displayLimit)
        or (lesson.successLimit > 0 and (entry.success or 0) >= lesson.successLimit)
end

--- Records learning separately from gameplay tutorial completion and rewards.
function INSTRUCTOR:RecordLearning(instance, field)
    local limit = field == "display" and instance.lesson.displayLimit or instance.lesson.successLimit

    if ( limit <= 0 ) then
        return
    end

    local learning = self:GetLearning(instance.session.client)

    if ( !learning ) then
        return
    end

    local name = instance.lesson.name

    learning.lessons[name] = learning.lessons[name] or {display = 0, success = 0}
    learning.lessons[name][field] = math.min((learning.lessons[name][field] or 0) + 1, limit)
    instance.session.bDirty = true
end

--- Credits a successful lesson once per opportunity without granting a checklist step.
function INSTRUCTOR:MarkSucceeded(instance)
    if ( instance.bSucceeded ) then
        return
    end

    instance.bSucceeded = true
    self:RecordLearning(instance, "success")
end

--- Evaluates an ordered event group, preserving repeated event alternatives.
function INSTRUCTOR:RunEvents(instance, kind, eventName, event)
    local bMatched = false

    for _, block in ipairs(instance.lesson.events[kind] or {}) do
        if ( eventName != nil and block.name != eventName ) then
            continue
        end

        local bOk, result = pcall(self.ProcessElements, self, instance, block.elements, event or {})

        if ( !bOk ) then
            self:Diagnostic(instance.lesson.name .. ": " .. tostring(result))
        end

        if ( bOk and result ) then
            bMatched = true
        end
    end

    return bMatched
end

--- Creates an opportunity using Source instance and replacement policies.
function INSTRUCTOR:OpenLesson(client, lesson, event, bDirect, block)
    local session = self:GetSession(client)

    if ( !session ) then
        return nil
    end

    if ( !client:Alive() and !lesson.fields.can_open_when_dead ) then
        return nil
    end

    if ( lesson.team and tonumber(lesson.team) != -1 and client:Team() != tonumber(lesson.team) ) then
        return nil
    end

    if ( (lesson.only_gamepad == "1" or lesson.only_gamepad == true) and !session.bGamepad ) then
        return nil
    end

    if ( (lesson.only_keyboard == "1" or lesson.only_keyboard == true) and session.bGamepad ) then
        return nil
    end

    for _, name in ipairs(lesson.prerequisites) do
        if ( !self.lessons[name] or !self:IsLearned(client, self.lessons[name]) ) then
            return nil
        end
    end

    if ( self:IsLearned(client, lesson) and !lesson.fields.bump_with_timeout_when_learned ) then
        return nil
    end

    local vars = table.Copy(lesson.fields)

    vars.local_player = client
    vars.void = client

    for key, value in pairs(vars) do
        if ( isstring(value) and value:sub(1, 7) == "convar " ) then
            local convar = GetConVar(value:sub(8))
            local raw = convar and convar:GetString() or (session.convars or {})[value:sub(8)]

            vars[key] = self.defaults[key]

            if ( raw != nil ) then
                self:SetVariable({vars = vars}, key, raw)
            end
        end
    end

    local instance = {lesson = lesson, session = session, vars = vars, createdAt = CurTime(), presentAt = CurTime(), bPresenting = true}

    if ( !bDirect ) then
        if ( block ) then
            if ( !self:ProcessElements(instance, block.elements, event) ) then
                return nil
            end
        else
            local bOpened = false

            for _, alternative in ipairs(lesson.events.open or {}) do
                if ( alternative.name != event.name ) then
                    continue
                end

                instance.vars = table.Copy(vars)
                instance.vars.local_player = client
                instance.vars.void = client

                if ( self:ProcessElements(instance, alternative.elements, event) ) then
                    bOpened = true
                    break
                end
            end

            if ( !bOpened ) then
                return nil
            end
        end

        vars = instance.vars
    end

    local matching = {}

    for _, other in ipairs(session.instances) do
        if ( other.bClosed or other.lesson.name != lesson.name ) then
            continue
        end

        if ( lesson.instanceType == 1 ) then
            return nil
        end

        if ( lesson.instanceType == 2 and other.vars.replace_key == vars.replace_key ) then
            matching[#matching + 1] = other
        end
    end

    if ( #matching >= lesson.fixedInstancesMax ) then
        local oldest = matching[1]

        if ( lesson.replace_only_when_stopped == "1" and oldest.bActive ) then
            return nil
        end

        oldest.bClosed = true
    end

    if ( #session.instances >= 64 ) then
        return nil
    end

    session.serial = session.serial + 1
    instance.id = session.serial
    session.instances[#session.instances + 1] = instance
    self:RunEvents(instance, "onopen", nil, event)
    session.nextSend = 0

    return instance
end

--- Dispatches an authoritative game event to one character's lessons.
---@param client Player
---@param name string
---@param payload? table
function INSTRUCTOR:DispatchEvent(client, name, payload)
    local session = self:GetSession(client)

    if ( !session or !isstring(name) ) then
        return
    end

    local event = table.Copy(payload or {})

    event.name = name
    event.userid = event.userid or client:UserID()

    if ( name == "instructor_nodraw" or name == "gameinstructor_nodraw" ) then
        session.bHidden = true
    end

    if ( name == "instructor_draw" or name == "gameinstructor_draw" ) then
        session.bHidden = false
    end

    if ( name == "instructor_enable_group" or name == "set_instructor_group_enabled" ) then
        self:SetGroupEnabled(event.group or "", event.enabled == true or event.enabled == 1, client)
    end

    if ( name == "instructor_reset_counts" ) then
        self:ResetLearning(client)
    end

    if ( name == "round_start" or name == "round_end" or name == "map_transition" or name == "game_newmap" ) then
        self:StopHint(client)

        if ( name == "map_transition" or name == "game_newmap" ) then session.bHidden = false end
        marauth.tutorial:Persist(session.character)
    end

    if ( name == "player_team" and event.userid == client:UserID() and ( event.team != event.oldteam or event.disconnect ) ) then
        self:StopHint(client)
    end

    if ( name == "player_death" and event.userid == client:UserID() ) then
        for _, instance in ipairs(session.instances) do
            if ( !instance.vars.can_open_when_dead ) then instance.bClosed = true end
        end
    end

    for _, lesson in SortedPairs(self.lessons) do
        if ( lesson.name == "version number" ) then
            continue
        end

        for _, block in ipairs(lesson.events.open or {}) do
            if ( block.name == name ) then
                self:OpenLesson(client, lesson, event, false, block)
            end
        end
    end

    for _, instance in ipairs(session.instances) do
        if ( instance.bClosed ) then
            continue
        end

        if ( self:RunEvents(instance, "close", name, event) ) then
            instance.bClosed = true
        end

        if ( self:RunEvents(instance, "success", name, event) ) then
            self:MarkSucceeded(instance)
        end
    end
end

--- Shows a registered lesson or an ephemeral hint to one recipient.
---@param client Player
---@param name string
---@param fields? table Source lesson variables overriding the registered defaults.
function INSTRUCTOR:ShowHint(client, name, fields)
    if ( !isstring(name) or #name > 128 ) then
        return nil
    end

    local registered = self.lessons[name]
    local lesson = table.Copy(registered or {
        name = name,
        fields = table.Copy(self.defaults),
        events = {},
        prerequisites = {},
        instanceType = 2,
        fixedInstancesMax = 1,
        displayLimit = 0,
        successLimit = 0,
    })

    for key, value in pairs(fields or {}) do
        if ( self.defaults[key] != nil and !self:SetVariable({vars = lesson.fields}, key, value) ) then
            self:Diagnostic(name .. ": invalid hint override " .. key)

            return nil
        end
    end

    local instance = self:OpenLesson(client, lesson, {}, true)

    if ( instance and fields and isstring(fields.title) ) then
        instance.title = fields.title:sub(1, 256)
    end

    return instance
end

--- Stops matching opportunities for one recipient, leaving other players unaffected.
function INSTRUCTOR:StopHint(client, name)
    local session = self.sessions[client]

    if ( !session ) then
        return
    end

    for _, instance in ipairs(session.instances) do
        if ( !name or instance.lesson.name == name or instance.vars.string1 == name or instance.guideKey == name ) then
            instance.bClosed = true
        end
    end

    session.nextSend = 0
end

--- Toggles a lesson group for subsequent arbitration.
function INSTRUCTOR:SetGroupEnabled(name, bEnabled, client)
    if ( client ) then
        local session = self:GetSession(client)

        if ( !session ) then
            return
        end

        session.groups = session.groups or {}
        session.groups[name] = bEnabled == true

        return
    end

    self.groups[name] = {bEnabled = bEnabled == true}
end

--- Clears instructor counters for one character without resetting checklist rewards.
function INSTRUCTOR:ResetLearning(client, name)
    local learning = self:GetLearning(client)

    if ( !learning ) then
        return false
    end

    if ( name ) then
        learning.lessons[name] = nil
    else
        learning.lessons = {}
    end

    self:StopHint(client, name)
    marauth.tutorial:Persist(client:GetCharacter())

    return true
end

--- Returns whether an opportunity can participate in priority arbitration.
function INSTRUCTOR:CanDisplay(instance)
    local vars, client = instance.vars, instance.session.client

    if ( instance.session.bHidden ) then
        return false
    end

    local disabled = GetConVar("sv_gameinstructor_disable")

    if ( disabled and disabled:GetBool() ) then
        return false
    end

    local lesson = instance.lesson

    if ( lesson.team and tonumber(lesson.team) != -1 and client:Team() != tonumber(lesson.team) ) then
        return false
    end

    if ( (lesson.only_gamepad == "1" or lesson.only_gamepad == true) and !instance.session.bGamepad ) then
        return false
    end

    if ( (lesson.only_keyboard == "1" or lesson.only_keyboard == true) and instance.session.bGamepad ) then
        return false
    end

    local group = self.groups[vars.group]

    if ( instance.session.groups and instance.session.groups[vars.group] == false ) then
        return false
    end

    if ( group ) then
        if ( group.bEnabled == false ) then
            return false
        end

        if ( group.convar ) then
            local convar = GetConVar(group.convar)

            if ( !convar or !convar:GetBool() ) then
                return false
            end
        end
    end

    if ( !vars.visible or ( !client:Alive() and !vars.can_open_when_dead ) ) then
        return false
    end

    if ( self:IsLearned(client, instance.lesson) and !vars.bump_with_timeout_when_learned ) then
        return false
    end

    if ( IsValid(vars.icon_target) ) then
        if ( !vars.allow_nodraw_target and vars.icon_target:GetNoDraw() ) then
            return false
        end

        if ( vars.range > 0 and client:GetPos():DistToSqr(vars.icon_target:GetPos()) > vars.range * vars.range ) then
            return false
        end
    elseif ( !vars.no_icon_target and !vars.fixed_position and vars.vgui_target_name == "" and bit.band(vars.flags, 256) == 0 ) then
        return false
    end

    return true
end

--- Preserves Source's minimum visible time and implicit lock-duration window.
function INSTRUCTOR:IsLocked(instance, now)
    if ( !instance.startedAt or now <= instance.startedAt + 0.1 ) then
        return false
    end

    return now < (instance.lockAt or instance.startedAt) + instance.vars.lock_duration
end

--- Advances lesson opportunities and sends bounded owner-only locator snapshots.
function INSTRUCTOR:TickSession(session)
    local now = CurTime()
    local client = session.client

    if ( !IsValid(client) or client:GetCharacter() != session.character ) then
        return
    end

    if ( session.convarRevision != self.convarRevision ) then
        session.convarRevision = self.convarRevision

        if ( next(self.convarNames) ) then
            local names = table.GetKeys(self.convarNames)

            net.Start("marauth.tutorial.instructor.convars")
                net.WriteUInt(#names, 16)
                for i = 1, #names do
                    net.WriteString(names[i])
                end
                net.WriteUInt(session.character:GetID(), 32)
            net.Send(client)
        end
    end

    local priority, candidates = 0, {}

    for index = #session.instances, 1, -1 do
        local instance = session.instances[index]

        instance.bActive = false

        if ( self:IsLearned(client, instance.lesson) and !instance.vars.bump_with_timeout_when_learned ) then
            instance.bClosed = true
        end

        if ( !instance.bClosed and now >= (instance.nextUpdate or 0) ) then
            instance.nextUpdate = now + math.max(tonumber(instance.vars.update_interval) or 0.5, 0.05)
            self:RunEvents(instance, "update", nil, {})
        end

        local start = instance.startedAt

        if ( !start and instance.vars.can_timeout_while_inactive ) then
            start = instance.createdAt
        end

        if ( self:IsLearned(client, instance.lesson) and instance.vars.bump_with_timeout_when_learned ) then
            start = instance.createdAt
        end

        if ( start and instance.vars.timeout > 0 and now > start + instance.vars.timeout ) then
            instance.bClosed = true
        end

        if ( instance.bClosed ) then
            table.remove(session.instances, index)
        elseif ( self:CanDisplay(instance) ) then
            candidates[#candidates + 1] = instance
            priority = math.max(priority, instance.vars.priority)

            if ( self:IsLocked(instance, now) ) then
                priority = math.huge
            end
        end
    end

    table.sort(candidates, function(a, b)
        return a.id > b.id
    end)

    local snapshot, single = {}, {}

    for _, instance in ipairs(candidates) do
        local vars, lesson = instance.vars, instance.lesson

        if ( self:IsLearned(client, lesson) ) then
            continue
        end

        local bActive = vars.priority == 0 or vars.priority >= priority or self:IsLocked(instance, now)

        if ( lesson.instanceType == 3 and single[lesson.name] ) then
            bActive = false
        end

        if ( #snapshot >= 10 ) then
            bActive = false
        end

        instance.bActive = bActive

        if ( !bActive ) then
            continue
        end

        single[lesson.name] = true
        instance.startedAt = instance.startedAt or now

        if ( now > instance.presentAt + 4 ) then
            instance.bPresenting = false
        end

        local data = {}

        for key in pairs(self.defaults) do
            data[key] = vars[key]
        end

        data.id = instance.id
        data.name = lesson.name
        data.bPresenting = instance.bPresenting
        data.presentAt = instance.presentAt
        data.bGamepad = session.bGamepad == true
        data.title = instance.title
        data.bGuide = instance.guideKey != nil

        if ( IsValid(vars.icon_target) ) then
            data.targetPosition = vars.icon_target_center and vars.icon_target:WorldSpaceCenter() or vars.icon_target:GetPos()
            data.targetHeight = vars.icon_target:OBBMaxs().z
        end

        snapshot[#snapshot + 1] = data
    end

    if ( now >= session.nextSend ) then
        session.nextSend = now + 0.2

        local encoded = util.TableToJSON(snapshot)

        if ( session.lastSnapshot != encoded ) then
            session.lastSnapshot = encoded

            net.Start("marauth.tutorial.instructor.snapshot")
                net.WriteTable(snapshot, true)
                net.WriteUInt(session.character:GetID(), 32)
            net.Send(client)
        end
    end

    if ( session.bDirty and now >= (session.saveAt or 0) ) then
        session.bDirty = false
        session.saveAt = now + 5
        marauth.tutorial:Persist(session.character)
    end
end

--- Advances current sessions with protected cleanup and bounded update frequency.
function INSTRUCTOR:Tick()
    for client, session in pairs(self.sessions) do
        if ( !IsValid(client) or client:GetCharacter() != session.character ) then
            self.sessions[client] = nil
        else
            local bOk, err = pcall(self.TickSession, self, session)

            if ( !bOk ) then
                self:Diagnostic(tostring(err))
            end
        end
    end
end

timer.Create("marauth.tutorial.instructor", 0.1, 0, function()
    INSTRUCTOR:Tick()
end)
