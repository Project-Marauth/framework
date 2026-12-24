--- Server-side housekeeping for the quiz subsystem. Expires stale sessions, ends a player's attempt when they disconnect or switch character, and exposes admin concommands for QA without having to drive the flow through an NPC.
---@realm server

-- ---------------------------------------------------------------------------
-- Session lifetime
-- ---------------------------------------------------------------------------

local QUIZ_SWEEP_INTERVAL = 5

timer.Create("marauth.quiz.gc", QUIZ_SWEEP_INTERVAL, 0, function()
    if ( !marauth or !marauth.quiz ) then return end

    marauth.quiz:SweepExpiredSessions()
end)

hook.Add("PreCharacterUnloaded", "marauth.quiz.abandon", function(client)
    marauth.quiz:Abandon(client)
end)

hook.Add("PlayerDisconnected", "marauth.quiz.abandon", function(client)
    marauth.quiz:Abandon(client)
end)

-- ---------------------------------------------------------------------------
-- Admin concommands: marauth_quiz_start / marauth_quiz_reset <quiz_id> [target_steamid]
-- ---------------------------------------------------------------------------

--- Resolves a target player from a SteamID string. Returns the calling client when arg is omitted or blank.
---@realm server
---@param caller Player The command caller, used as the fallback target.
---@param steamArg string|nil A SteamID or SteamID64 string to resolve.
---@return Player|nil target The resolved player, the caller when no arg, or nil when not found.
local function resolveTarget(caller, steamArg)
    if ( !isstring(steamArg) or steamArg == "" ) then return caller end

    for _, client in player.Iterator() do
        if ( client:SteamID() == steamArg or client:SteamID64() == steamArg ) then
            return client
        end
    end

    return nil
end

--- Prints a quiz command reply to whoever ran it: the caller's chat, or the server console.
---@realm server
---@param caller Player|nil The command caller, nil for the server console.
---@param message string A phrase reference or packed phrase for the reply.
local function reply(caller, message)
    if ( IsValid(caller) ) then
        caller:ChatAddText("[marauth.quiz] ", message)
    else
        marauth.util:Print("[marauth.quiz] " .. marauth.language:Translate(message))
    end
end

--- Checks the caller may run quiz admin commands and resolves the quiz and target from the arguments.
---@realm server
---@param caller Player|nil The command caller.
---@param args string[] The command arguments.
---@param usage string Phrase reference for the usage line to print when arguments are missing.
---@return string|nil quizID
---@return Player|nil target
local function resolveCommand(caller, args, usage)
    if ( IsValid(caller) and !caller:HasPrivilege(MARAUTH_PRIV_EDIT_QUIZ) ) then
        reply(caller, "@quiz.command.noPermission")
        return nil
    end

    local quizID = args[1]
    if ( !isstring(quizID) or quizID == "" ) then
        reply(caller, marauth.language:Pack("quiz.command.quizzes", usage, table.concat(marauth.quiz:GetAllIDs(), ", ")))
        return nil
    end

    if ( !marauth.quiz:Get(quizID) ) then
        reply(caller, marauth.language:Pack("quiz.command.unknownQuiz", quizID))
        return nil
    end

    local target = resolveTarget(caller, args[2])
    if ( !IsValid(target) ) then
        reply(caller, "@quiz.command.noTarget")
        return nil
    end

    return quizID, target
end

concommand.Add("marauth_quiz_start", function(caller, _, args)
    local quizID, target = resolveCommand(caller, args, "@quiz.command.usage.start")
    if ( !quizID ) then return end

    local bOpened, reason = marauth.quiz:Start(target, quizID)
    if ( !bOpened ) then
        reply(caller, marauth.language:Pack("quiz.command.startFailed", quizID, target:Nick(), tostring(reason)))
    end
end)

concommand.Add("marauth_quiz_reset", function(caller, _, args)
    local quizID, target = resolveCommand(caller, args, "@quiz.command.usage.reset")
    if ( !quizID ) then return end

    local character = target:GetCharacter()
    if ( !istable(character) ) then
        reply(caller, marauth.language:Pack("quiz.command.noCharacter", target:Nick()))
        return
    end

    marauth.quiz:DropSession(target)
    character:SetQuizPassed(quizID, false)
    character:SetQuizCooldown(quizID, 0)

    reply(caller, marauth.language:Pack("quiz.command.cleared", quizID, target:Nick()))
end)
