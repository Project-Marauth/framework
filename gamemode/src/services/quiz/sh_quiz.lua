---@class marauth.quiz
---@field stored table<string, table> Server-side registry of quiz definitions keyed by quiz id.
--- Quiz framework primitive. Holds the server-side registry of quiz definitions and the shared eligibility check used by external triggers (class pickers, NPC interactions, console commands). Quiz definitions are server-only and never leak across the network: the client only ever sees the brief and the per-attempt sanitized questions built by `src/services/quiz/sv_quiz.lua`.
marauth.quiz = marauth.quiz or {}
marauth.quiz.stored = marauth.quiz.stored or {}

--- Reasons a `quiz.result` payload can carry when the quiz didn't actually run. Mirrored on the client so the UI can render a localized message without trusting an arbitrary string from the server.
MARAUTH_QUIZ_REASON_INELIGIBLE      = "ineligible"
MARAUTH_QUIZ_REASON_ON_COOLDOWN     = "on_cooldown"
MARAUTH_QUIZ_REASON_ALREADY_PASSED  = "already_passed"
MARAUTH_QUIZ_REASON_SESSION_EXPIRED = "session_expired"
MARAUTH_QUIZ_REASON_MALFORMED       = "malformed"
MARAUTH_QUIZ_REASON_NO_SESSION      = "no_session"
MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ    = "unknown_quiz"
MARAUTH_QUIZ_REASON_IN_PROGRESS     = "in_progress"

--- Section a question falls under when its definition names none, as a phrase reference.
MARAUTH_QUIZ_DEFAULT_SECTION = "@quiz.section.general"

--- Seconds an attempt may run when its definition sets no `timeLimit`.
MARAUTH_QUIZ_DEFAULT_TIME_LIMIT = 300

--- Phrase keys for each `MARAUTH_QUIZ_REASON_*` code. Shared so the server can explain a refusal in an NPC reply and the client can explain one in a notification; only the code crosses the wire.
local REASON_MESSAGES = {
    [MARAUTH_QUIZ_REASON_INELIGIBLE] = "quiz.reason.ineligible",
    [MARAUTH_QUIZ_REASON_ON_COOLDOWN] = "quiz.reason.cooldown",
    [MARAUTH_QUIZ_REASON_ALREADY_PASSED] = "quiz.reason.alreadyPassed",
    [MARAUTH_QUIZ_REASON_SESSION_EXPIRED] = "quiz.reason.sessionExpired",
    [MARAUTH_QUIZ_REASON_MALFORMED] = "quiz.reason.malformed",
    [MARAUTH_QUIZ_REASON_NO_SESSION] = "quiz.reason.noSession",
    [MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ] = "quiz.reason.unknownQuiz",
    [MARAUTH_QUIZ_REASON_IN_PROGRESS] = "quiz.reason.inProgress",
}

--- Normalizes a faction/class filter (number, string id, or table mixing both) into a lookup set keyed by both `index` and `id` for cheap membership checks at eligibility time.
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

--- Resolves the pass mark for an attempt of `total` questions. A `passScore` in (0, 1] is a fraction of the attempt, anything above 1 is a count of correct answers, and nil asks for every question.
---@param passScore number|nil The definition's `passScore`.
---@param total number Questions in one attempt.
---@return number passMark Correct answers needed to pass, between 1 and `total`.
local function resolvePassMark(passScore, total)
    local score = tonumber(passScore)
    if ( !score or score <= 0 ) then return total end

    if ( score <= 1 ) then
        return math.Clamp(math.ceil(total * score - 0.0001), 1, total)
    end

    return math.Clamp(math.floor(score), 1, total)
end

--- Checks one question definition, returning an error message when it is malformed.
---@param question table The question definition.
---@return string|nil problem What is wrong with it, or nil when it is valid.
local function validateQuestion(question)
    if ( !istable(question) or !isstring(question.question) or question.question == "" ) then
        return "has no question text"
    end

    if ( question.section != nil and ( !isstring(question.section) or question.section == "" ) ) then
        return "has an invalid section"
    end

    if ( !istable(question.choices) or #question.choices < 2 ) then
        return "needs at least two choices"
    end

    local correct = 0
    for i = 1, #question.choices do
        local choice = question.choices[i]
        if ( !istable(choice) or !isstring(choice.text) or choice.text == "" ) then
            return "choice " .. i .. " is malformed"
        end

        if ( choice.bCorrect ) then
            correct = correct + 1
        end
    end

    if ( correct == 0 ) then
        return "has no correct choice"
    end

    if ( correct > 1 and !question.bMultiple and ( tonumber(question.maxSelections) or 1 ) < correct ) then
        return "has " .. correct .. " correct choices but only allows one selection"
    end

    return nil
end

if ( SERVER ) then
    --- Registers a quiz definition. Server-only: definitions never appear on the client. Called from schema files such as `gamemode/src/core/sv_quiz.lua`. The definition is mutated in place to attach the normalized filters, the attempt size and the pass mark, so nothing has to be recomputed per attempt.
    ---@realm server
    ---@param quizID string Unique identifier matching the one external triggers pass to `:Start`.
    ---@param definition table Definition fields: `name` string title; `description` string|nil paragraph shown before the attempt begins; `guide` table|nil `{ name, url }` reading the quiz is based on, linked from the brief and the result; `questionCount` number|nil questions drawn per attempt (nil or larger than the pool = whole pool), spread across sections in proportion to their size; `passScore` number|nil fraction (0-1] or count of correct answers needed (nil = all); `timeLimit` number|nil seconds per attempt (default 300, `sessionTimeout` is accepted as the older name); `cooldown` number|nil seconds locked out after a fail or forfeit; `bForfeitOnLeave` boolean|nil whether leaving a begun attempt counts as a fail (default true); `passMessage`/`failMessage` string|nil lines shown on the result; `requiredFactions`/`requiredClasses` filters (nil = any); `questions` array of `{ question, section, choices = { { text, bCorrect }, ... }, bMultiple }`.
    function marauth.quiz:Register(quizID, definition)
        if ( !isstring(quizID) or quizID == "" ) then
            marauth.util:PrintError("marauth.quiz:Register called with invalid id.")
            return
        end

        if ( !istable(definition) ) then
            marauth.util:PrintError("marauth.quiz:Register \"" .. quizID .. "\" called with invalid definition.")
            return
        end

        if ( !istable(definition.questions) or #definition.questions == 0 ) then
            marauth.util:PrintError("marauth.quiz:Register \"" .. quizID .. "\" has no questions.")
            return
        end

        for i = 1, #definition.questions do
            local problem = validateQuestion(definition.questions[i])
            if ( problem ) then
                marauth.util:PrintError("marauth.quiz:Register \"" .. quizID .. "\" question " .. i .. " " .. problem .. ".")
                return
            end
        end

        local guide = definition.guide
        if ( guide != nil and ( !istable(guide) or !isstring(guide.url) or !string.StartsWith(guide.url, "https://") ) ) then
            marauth.util:PrintWarning("marauth.quiz:Register \"" .. quizID .. "\" has a guide without an https url; ignoring it.")
            definition.guide = nil
        end

        local poolSize = #definition.questions
        local drawCount = math.floor(tonumber(definition.questionCount) or 0)
        if ( drawCount <= 0 or drawCount > poolSize ) then
            drawCount = poolSize
        end

        local sections = {}
        for i = 1, poolSize do
            local section = definition.questions[i].section or MARAUTH_QUIZ_DEFAULT_SECTION
            sections[section] = ( sections[section] or 0 ) + 1
        end

        definition.id = quizID
        definition.factionFilter = normalizeFilter(definition.requiredFactions)
        definition.classFilter = normalizeFilter(definition.requiredClasses)
        definition.drawCount = drawCount
        definition.passMark = resolvePassMark(definition.passScore, drawCount)
        definition.timeLimit = math.max(30, tonumber(definition.timeLimit) or tonumber(definition.sessionTimeout) or MARAUTH_QUIZ_DEFAULT_TIME_LIMIT)
        definition.bForfeitOnLeave = definition.bForfeitOnLeave != false
        definition.sectionSizes = sections

        self.stored[quizID] = definition

        marauth.util:PrintSuccess("Registered quiz \"" .. quizID .. "\": " .. drawCount .. " of " .. poolSize .. " question(s) per attempt, " .. definition.passMark .. " to pass, " .. table.Count(sections) .. " section(s).")
    end

    --- Returns a quiz definition by id. Server-only.
    ---@realm server
    ---@param quizID string Unique quiz identifier.
    ---@return table|nil definition The stored quiz definition, or nil when not found.
    function marauth.quiz:Get(quizID)
        if ( !isstring(quizID) ) then return nil end

        return self.stored[quizID]
    end

    --- Returns the cooldown in seconds a failed or forfeited attempt arms for this player. Starts from the definition's `cooldown` and, when that is above zero, lets `GetQuizCooldown(client, quizID, base)` adjust it, so a schema can lengthen or shorten it per player. A quiz without a cooldown never asks the hook.
    ---@realm server
    ---@param client Player The player the cooldown would apply to.
    ---@param quizID string Unique quiz identifier.
    ---@return number seconds Cooldown in seconds, never negative.
    function marauth.quiz:GetCooldown(client, quizID)
        local definition = self:Get(quizID)
        if ( !istable(definition) ) then return 0 end

        local base = math.max(0, tonumber(definition.cooldown) or 0)
        if ( base <= 0 ) then return 0 end

        local adjusted = hook.Run("GetQuizCooldown", client, quizID, base)

        return math.max(0, tonumber(adjusted) or base)
    end

    --- Returns the list of registered quiz ids. Server-only. Used by the admin concommands and by debug tools.
    ---@realm server
    ---@return string[] ids Array of registered quiz ids.
    function marauth.quiz:GetAllIDs()
        local ids = {}
        for id in pairs(self.stored) do
            ids[#ids + 1] = id
        end

        table.sort(ids)

        return ids
    end
end

--- Returns the text a player is shown for a refusal: a phrase reference that `Notify` resolves in the player's language, or, for a cooldown with time left, the localised text naming that time.
---@realm shared
---@param reason string A MARAUTH_QUIZ_REASON_* code.
---@param client? Player The refused player.
---@param quizID? string The quiz they were refused.
---@return string message
function marauth.quiz:GetReasonMessage(reason, client, quizID)
    if ( reason == MARAUTH_QUIZ_REASON_ON_COOLDOWN and IsValid(client) and isstring(quizID) ) then
        local character = client:GetCharacter()
        local remaining = istable(character) and ( character:GetQuizCooldown(quizID) - os.time() ) or 0

        if ( remaining > 0 ) then
            return marauth.language:GetPlural("quiz.cooldown.minutes", math.ceil(remaining / 60))
        end
    end

    return marauth.language:Pack(REASON_MESSAGES[reason] or "quiz.reason.unknown")
end

--- Eligibility check. Shared because both server (gate `:Start`) and client (gate the "Take Quiz" button visibility) need to call it. On the client this is approximate: the client doesn't have the definition, so it can only evaluate the persistent `HasPassedQuiz` / `HasQuizCooldown` state. Faction/class filters and the existence of the quiz itself are validated on the server.
---@realm shared
---@param client Player The player to test eligibility for.
---@param quizID string Unique quiz identifier.
---@return boolean bEligible Whether the player may take the quiz.
---@return string|nil reason One of MARAUTH_QUIZ_REASON_* when not eligible.
function marauth.quiz:IsEligible(client, quizID)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false, MARAUTH_QUIZ_REASON_INELIGIBLE end
    if ( !isstring(quizID) or quizID == "" ) then return false, MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false, MARAUTH_QUIZ_REASON_INELIGIBLE end

    if ( character:HasPassedQuiz(quizID) ) then
        return false, MARAUTH_QUIZ_REASON_ALREADY_PASSED
    end

    if ( character:HasQuizCooldown(quizID) ) then
        return false, MARAUTH_QUIZ_REASON_ON_COOLDOWN
    end

    if ( SERVER ) then
        local definition = self:Get(quizID)
        if ( !istable(definition) ) then return false, MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ end

        local factionFilter = definition.factionFilter
        if ( istable(factionFilter) ) then
            local faction = marauth.faction:GetByIndex(character:GetFaction())
            if ( !istable(faction) ) then return false, MARAUTH_QUIZ_REASON_INELIGIBLE end

            if ( !factionFilter[faction.id] and !factionFilter[faction.index] ) then
                return false, MARAUTH_QUIZ_REASON_INELIGIBLE
            end
        end

        local classFilter = definition.classFilter
        if ( istable(classFilter) ) then
            local classIndex = character:GetClass()
            local class = ( classIndex != 0 ) and marauth.class:GetByIndex(classIndex) or nil
            if ( !istable(class) ) then return false, MARAUTH_QUIZ_REASON_INELIGIBLE end

            if ( !classFilter[class.id] and !classFilter[class.index] ) then
                return false, MARAUTH_QUIZ_REASON_INELIGIBLE
            end
        end
    end

    return true
end
