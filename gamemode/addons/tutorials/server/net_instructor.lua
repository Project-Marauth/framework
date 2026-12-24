local INSTRUCTOR = marauth.tutorial.instructor

--- Accepts only a first display acknowledgement for an opportunity issued to this character.
net.Receive("marauth.tutorial.instructor.displayed", function(len, client)
    local id = net.ReadUInt(32)

    local characterID
    if ( net.ReadBool() ) then
        characterID = net.ReadUInt(32)
    end

    if ( !IsValid(client) or !isnumber(id) ) then
        return
    end

    local session = INSTRUCTOR.sessions[client]

    if ( !session or client:GetCharacter() != session.character or session.character:GetID() != characterID ) then
        return
    end

    for _, instance in ipairs(session.instances) do
        if ( instance.id != id or !instance.bActive or instance.bClosed or instance.bDisplayed ) then
            continue
        end

        if ( !instance.startedAt or CurTime() - instance.startedAt < 1.5 ) then
            return
        end

        instance.bDisplayed = true
        INSTRUCTOR:RecordLearning(instance, "display")

        return
    end
end)

--- Accepts input-device preference solely for hint filtering and binding presentation.
net.Receive("marauth.tutorial.instructor.device", function(len, client)
    local bGamepad = net.ReadBool()
    if ( !IsValid(client) or !isbool(bGamepad) ) then
        return
    end

    local session = INSTRUCTOR:GetSession(client)

    if ( !session or (session.deviceAt or 0) > CurTime() ) then
        return
    end

    session.bGamepad = bGamepad
    session.deviceAt = CurTime() + 0.5
end)

--- Allows a player to repeat their own instructor hints without touching guide progress or rewards.
net.Receive("marauth.tutorial.instructor.reset", function(len, client)
    local session = IsValid(client) and INSTRUCTOR:GetSession(client)

    if ( !session or (session.resetAt or 0) > CurTime() ) then
        return
    end

    session.resetAt = CurTime() + 10
    INSTRUCTOR:ResetLearning(client)
end)

--- Stores only lesson-declared client convars as presentation inputs, never as gameplay completion evidence.
net.Receive("marauth.tutorial.instructor.convars", function(len, client)
    local values = net.ReadTable()
    local characterID = net.ReadUInt(32)

    if ( !IsValid(client) or !istable(values) or table.Count(values) > 128 ) then
        return
    end

    local session = INSTRUCTOR.sessions[client]

    if ( !session or client:GetCharacter() != session.character or session.character:GetID() != characterID ) then
        return
    end

    if ( (session.convarsAt or 0) > CurTime() ) then
        return
    end

    session.convarsAt = CurTime() + 0.5
    session.convars = session.convars or {}

    for name, value in pairs(values) do
        if ( INSTRUCTOR.convarNames[name] and isstring(value) and #value <= 256 ) then
            session.convars[name] = value
        end
    end
end)
