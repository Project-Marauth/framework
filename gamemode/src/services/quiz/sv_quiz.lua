---@class marauth.quiz
--- Quiz attempt machine. An attempt has two phases: `:Start` opens it and sends the brief (size, pass mark, time limit, guide) without any questions, and `:Begin` draws the questions once the player chooses to begin. Only then does the clock run, and only from then on does leaving count as a forfeit. The session maps each client-visible choice index back to the definition's original index, so the client never learns which choice is correct or where it sat in the pool. A session ends on the first `:Submit`, on `:Cancel`, on `:Abandon` (disconnect, character switch) or when the sweep in `src/services/quiz/sv_hook.lua` finds it expired.
---@field sessions table<string, table> Open sessions keyed by player SteamID64.

marauth.quiz.sessions = marauth.quiz.sessions or {}

--- Seconds an opened attempt waits on its brief before the session is dropped.
local BRIEF_TIMEOUT = 300

--- Seconds past the time limit a submit is still accepted, covering the client's auto-submit and network latency.
local SUBMIT_GRACE = 10

--- Most sections a result names for review.
local REVIEW_LIMIT = 5

--- Generates a printable session token. 16 hex chars = 64 bits of entropy, enough that a hostile client cannot guess a peer's token to forge a submit. Used only as an opaque identifier, not a cryptographic key.
---@realm server
---@return string token A 16-character hexadecimal session token.
local function generateToken()
    return string.format("%08x%08x", math.random(0, 0xFFFFFFFF), math.random(0, 0xFFFFFFFF))
end

--- Shuffles an array in place with Fisher-Yates, so every permutation is equally likely.
---@realm server
---@param list table The array to shuffle.
---@return table list The same array, shuffled.
local function shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(1, i)
        list[i], list[j] = list[j], list[i]
    end

    return list
end

--- Returns a shuffled array of the integers 1..n.
---@realm server
---@param n number The upper bound of the range.
---@return number[] indices
local function shuffledRange(n)
    local indices = {}
    for i = 1, n do
        indices[i] = i
    end

    return shuffle(indices)
end

--- Splits `count` draws across sections in proportion to their size by largest remainder, breaking ties at random so a small section is not always the one left out.
---@realm server
---@param order string[] Section names.
---@param buckets table<string, number[]> Question indices per section.
---@param poolSize number Questions in the whole pool.
---@param count number Questions to draw.
---@return table<string, number> quotas Questions to draw from each section.
local function allocateQuotas(order, buckets, poolSize, count)
    local quotas = {}
    local remainders = {}
    local assigned = 0

    for i = 1, #order do
        local section = order[i]
        local exact = count * #buckets[section] / poolSize
        local whole = math.floor(exact)

        quotas[section] = whole
        assigned = assigned + whole
        remainders[#remainders + 1] = { section = section, fraction = exact - whole, tieBreak = math.random() }
    end

    table.sort(remainders, function(a, b)
        if ( a.fraction != b.fraction ) then
            return a.fraction > b.fraction
        end

        return a.tieBreak < b.tieBreak
    end)

    for i = 1, count - assigned do
        local section = remainders[i].section
        quotas[section] = quotas[section] + 1
    end

    return quotas
end

--- Draws the questions for one attempt: proportional to each section's share of the pool, random within each section, then shuffled into one random order. A pool without sections is one section, which makes this a plain random draw.
---@realm server
---@param definition table The registered quiz definition.
---@return number[] indices Distinct question indices in random order.
function marauth.quiz:PickQuestions(definition)
    local questions = definition.questions
    local poolSize = #questions
    local count = definition.drawCount or poolSize

    if ( count >= poolSize ) then
        return shuffledRange(poolSize)
    end

    local buckets = {}
    local order = {}
    for i = 1, poolSize do
        local section = questions[i].section or MARAUTH_QUIZ_DEFAULT_SECTION
        local bucket = buckets[section]
        if ( !bucket ) then
            bucket = {}
            buckets[section] = bucket
            order[#order + 1] = section
        end

        bucket[#bucket + 1] = i
    end

    local quotas = allocateQuotas(order, buckets, poolSize, count)
    local picked = {}

    for i = 1, #order do
        local section = order[i]
        local bucket = shuffle(table.Copy(buckets[section]))

        for j = 1, quotas[section] do
            picked[#picked + 1] = bucket[j]
        end
    end

    return shuffle(picked)
end

--- Builds the per-attempt state for one question: `choicePermutation[clientIdx] = originalIdx`, and `correctOriginalSet[originalIdx] = true` for every choice flagged `bCorrect`.
---@realm server
---@param question table The original question definition.
---@param originalIndex number The question's index in the definition's pool.
---@return table state The per-attempt question state the scorer reads.
local function buildQuestionState(question, originalIndex)
    local choices = question.choices

    local correctSet = {}
    for i = 1, #choices do
        if ( choices[i].bCorrect ) then
            correctSet[i] = true
        end
    end

    local maxSelections = question.bMultiple and #choices or math.Clamp(math.floor(tonumber(question.maxSelections) or 1), 1, #choices)

    return {
        originalIndex = originalIndex,
        choicePermutation = shuffledRange(#choices),
        correctOriginalSet = correctSet,
        maxSelections = maxSelections,
        section = question.section or MARAUTH_QUIZ_DEFAULT_SECTION,
    }
end

--- Builds the questions that ship to the client. Strips everything a player isn't allowed to see: the `bCorrect` flags, the original indices and the size of the pool. The choice order matches the attempt's permutation, so submitted indices map back through `choicePermutation`.
---@realm server
---@param definition table The registered quiz definition.
---@param sessionQuestions table[] The attempt's question states.
---@return table[] questions Sanitized questions safe to send to the client.
local function buildClientQuestions(definition, sessionQuestions)
    local payload = {}

    for i = 1, #sessionQuestions do
        local state = sessionQuestions[i]
        local original = definition.questions[state.originalIndex]

        local choices = {}
        for clientIdx = 1, #state.choicePermutation do
            choices[clientIdx] = original.choices[state.choicePermutation[clientIdx]].text
        end

        payload[i] = {
            text = original.question,
            section = state.section,
            maxSelections = state.maxSelections,
            bMultiple = state.maxSelections > 1,
            choices = choices,
        }
    end

    return payload
end

--- Builds the brief a player reads before beginning: everything about the attempt except the questions themselves.
---@realm server
---@param definition table The registered quiz definition.
---@param token string The session token.
---@param cooldown number Seconds a fail would lock this player out for.
---@return table brief
local function buildBrief(definition, token, cooldown)
    local guide = definition.guide

    return {
        quizID = definition.id,
        token = token,
        name = definition.name or definition.id,
        description = definition.description,
        questionCount = definition.drawCount,
        passMark = definition.passMark,
        timeLimit = definition.timeLimit,
        cooldown = cooldown,
        bForfeitOnLeave = definition.bForfeitOnLeave,
        guide = istable(guide) and { name = guide.name or "@quiz.guide.default", url = guide.url } or nil,
    }
end

--- Whether one submitted answer selects exactly the correct choices of its question. Anything malformed (wrong type, out of range, duplicates, too many picks) simply scores as wrong.
---@realm server
---@param state table The question's attempt state.
---@param picks any The client's picks for that question.
---@return boolean bCorrect
local function isAnswerCorrect(state, picks)
    if ( !istable(picks) ) then return false end

    local pickCount = #picks
    if ( pickCount == 0 or pickCount > state.maxSelections ) then return false end

    local permutation = state.choicePermutation
    local picked = {}

    for i = 1, pickCount do
        local clientIdx = tonumber(picks[i])
        if ( !clientIdx or clientIdx != math.floor(clientIdx) or clientIdx < 1 or clientIdx > #permutation ) then
            return false
        end

        local originalIdx = permutation[clientIdx]
        if ( picked[originalIdx] ) then return false end

        picked[originalIdx] = true
    end

    for originalIdx in pairs(state.correctOriginalSet) do
        if ( !picked[originalIdx] ) then return false end
    end

    for originalIdx in pairs(picked) do
        if ( !state.correctOriginalSet[originalIdx] ) then return false end
    end

    return true
end

--- Scores an attempt. Unanswered and malformed answers count as wrong rather than invalidating the whole submission.
---@realm server
---@param session table The begun session.
---@param answers table Map of `[questionIndex] = { clientChoiceIdx, ... }`.
---@return number score Correct answers.
---@return table[] review Sections with misses, most missed first: `{ section, missed }`.
local function scoreAttempt(session, answers)
    local score = 0
    local missedBySection = {}
    local order = {}

    for i = 1, #session.questions do
        local state = session.questions[i]

        if ( isAnswerCorrect(state, answers[i]) ) then
            score = score + 1
        else
            if ( !missedBySection[state.section] ) then
                missedBySection[state.section] = 0
                order[#order + 1] = state.section
            end

            missedBySection[state.section] = missedBySection[state.section] + 1
        end
    end

    local review = {}
    for i = 1, #order do
        review[i] = { section = order[i], missed = missedBySection[order[i]] }
    end

    table.sort(review, function(a, b)
        if ( a.missed != b.missed ) then
            return a.missed > b.missed
        end

        return a.section < b.section
    end)

    while ( #review > REVIEW_LIMIT ) do
        review[#review] = nil
    end

    return score, review
end

--- Returns the open session for `client`, or nil.
---@realm server
---@param client Player The player to look up.
---@return table|nil session
function marauth.quiz:GetSession(client)
    if ( !IsValid(client) ) then return nil end

    return self.sessions[client:SteamID64()]
end

--- Drops the client's session without any outcome. Idempotent.
---@realm server
---@param client Player The player whose session to drop.
function marauth.quiz:DropSession(client)
    if ( !IsValid(client) ) then return end

    self.sessions[client:SteamID64()] = nil
end

--- Opens an attempt and sends its brief on `quiz.open`. Validates eligibility and replaces any session that has not begun yet; a begun attempt is never replaced, so a second trigger cannot reset someone's clock. Returns `(true)` on success, `(false, reason)` otherwise, where `reason` is a `MARAUTH_QUIZ_REASON_*` code.
---@realm server
---@param client Player The player taking the quiz.
---@param quizID string The identifier of the quiz definition to open.
---@return boolean bOpened True when the brief was sent.
---@return string|nil reason A MARAUTH_QUIZ_REASON_* code when bOpened is false.
function marauth.quiz:Start(client, quizID)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false, MARAUTH_QUIZ_REASON_INELIGIBLE end

    local definition = self:Get(quizID)
    if ( !istable(definition) ) then return false, MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ end

    local existing = self:GetSession(client)
    if ( istable(existing) and existing.bBegun ) then
        return false, MARAUTH_QUIZ_REASON_IN_PROGRESS
    end

    local bEligible, reason = self:IsEligible(client, quizID)
    if ( !bEligible ) then return false, reason end

    local character = client:GetCharacter()
    local token = generateToken()

    self.sessions[client:SteamID64()] = {
        quizID = quizID,
        token = token,
        characterID = istable(character) and character:GetID() or nil,
        bBegun = false,
        expiresAt = CurTime() + BRIEF_TIMEOUT,
    }

    local payload = buildBrief(definition, token, self:GetCooldown(client, quizID))

    net.Start("marauth.quiz.open")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnQuizOpened", client, quizID)

    return true
end

--- Begins an opened attempt: re-checks eligibility, draws the questions, starts the clock and sends them on `quiz.questions`. From here on, leaving forfeits the attempt when the definition asks for it. Fires `CanQuizStart(client, quizID)` after the eligibility check, return false (and a `MARAUTH_QUIZ_REASON_*` code) to refuse.
---@realm server
---@param client Player The player beginning the attempt.
---@param token string The token from the brief.
---@return boolean bBegun True when the questions were sent.
---@return string|nil reason A MARAUTH_QUIZ_REASON_* code when bBegun is false.
function marauth.quiz:Begin(client, token)
    local session = self:GetSession(client)
    if ( !istable(session) ) then return false, MARAUTH_QUIZ_REASON_NO_SESSION end
    if ( !isstring(token) or token != session.token ) then return false, MARAUTH_QUIZ_REASON_SESSION_EXPIRED end
    if ( session.bBegun ) then return false, MARAUTH_QUIZ_REASON_IN_PROGRESS end

    if ( CurTime() > session.expiresAt ) then
        self:DropSession(client)
        return false, MARAUTH_QUIZ_REASON_SESSION_EXPIRED
    end

    local quizID = session.quizID
    local definition = self:Get(quizID)
    if ( !istable(definition) ) then
        self:DropSession(client)
        return false, MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ
    end

    local bEligible, reason = self:IsEligible(client, quizID)
    if ( !bEligible ) then
        self:DropSession(client)
        return false, reason
    end

    local bAllowed, refusal = hook.Run("CanQuizStart", client, quizID)
    if ( bAllowed == false ) then
        self:DropSession(client)
        return false, refusal or MARAUTH_QUIZ_REASON_INELIGIBLE
    end

    local picked = self:PickQuestions(definition)
    local states = {}
    for i = 1, #picked do
        states[i] = buildQuestionState(definition.questions[picked[i]], picked[i])
    end

    session.bBegun = true
    session.startedAt = CurTime()
    session.expiresAt = CurTime() + definition.timeLimit + SUBMIT_GRACE
    session.questions = states

    local payload = {
        token = token,
        timeLimit = definition.timeLimit,
        questions = buildClientQuestions(definition, states),
    }

    net.Start("marauth.quiz.questions")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnQuizStarted", client, quizID)

    return true
end

--- Scores a begun attempt and finalizes it. Each answer is an array of client-visible choice indices for the question at the same position. The session is consumed whatever the outcome. A submit after the time limit (plus grace) forfeits instead of scoring.
---@realm server
---@param client Player The player submitting answers.
---@param token string Session token echoed back from the brief.
---@param answers table Map of `[questionIndex] = { clientChoiceIdx, ... }`.
---@return boolean bPass True when the attempt reached the pass mark.
---@return string|nil reason When the submit could not be scored, the reason code; otherwise nil.
function marauth.quiz:Submit(client, token, answers)
    local session = self:GetSession(client)
    if ( !istable(session) or !session.bBegun ) then return false, MARAUTH_QUIZ_REASON_NO_SESSION end
    if ( !isstring(token) or token != session.token ) then return false, MARAUTH_QUIZ_REASON_SESSION_EXPIRED end

    local character = client:GetCharacter()
    if ( !istable(character) or character:GetID() != session.characterID ) then
        self:DropSession(client)
        return false, MARAUTH_QUIZ_REASON_SESSION_EXPIRED
    end

    if ( CurTime() > session.expiresAt ) then
        self:Forfeit(client, session)
        return false
    end

    if ( !istable(answers) ) then answers = {} end

    local definition = self:Get(session.quizID)
    local total = #session.questions
    local passMark = istable(definition) and definition.passMark or total
    local score, review = scoreAttempt(session, answers)
    local bPass = score >= passMark

    self:DropSession(client)
    self:Finalize(client, session.quizID, bPass, {
        score = score,
        total = total,
        passMark = passMark,
        review = review,
        duration = CurTime() - ( session.startedAt or CurTime() ),
    })

    return bPass
end

--- Ends a begun attempt as a failure without scoring it: the player left, ran out of time or switched character. The cooldown is armed exactly as for a failed submit.
---@realm server
---@param client Player The player whose attempt is forfeited.
---@param session table The begun session.
function marauth.quiz:Forfeit(client, session)
    self:DropSession(client)

    local definition = self:Get(session.quizID)
    local total = istable(session.questions) and #session.questions or 0

    self:Finalize(client, session.quizID, false, {
        score = 0,
        total = total,
        passMark = istable(definition) and definition.passMark or total,
        review = {},
        bForfeit = true,
    })
end

--- Handles the player closing the quiz. Before the attempt begins this simply drops it; after, it forfeits when the definition asks for that. A token that does not match the open session is ignored, so a stale panel cannot end a newer attempt.
---@realm server
---@param client Player The player closing the quiz.
---@param token string|nil The token the closing panel was opened with.
function marauth.quiz:Cancel(client, token)
    local session = self:GetSession(client)
    if ( !istable(session) ) then return end
    if ( isstring(token) and token != session.token ) then return end

    self:Abandon(client)
end

--- Ends whatever session the client holds because they are going away: disconnecting, switching character, or closing the panel. A begun attempt forfeits when the definition asks for it; anything else is dropped.
---@realm server
---@param client Player The departing player.
function marauth.quiz:Abandon(client)
    local session = self:GetSession(client)
    if ( !istable(session) ) then return end

    local definition = self:Get(session.quizID)
    if ( session.bBegun and istable(definition) and definition.bForfeitOnLeave ) then
        self:Forfeit(client, session)
        return
    end

    self:DropSession(client)
end

--- Persists the outcome on the character, sends `quiz.result` and fires `OnQuizCompleted(client, quizID, bPass, report)` so schemas can take gameplay action. A pass is permanent; the cooldown is armed only on a fail.
---@realm server
---@param client Player The player whose result to persist.
---@param quizID string The quiz identifier the result applies to.
---@param bPass boolean Whether the player passed.
---@param report table|nil `{ score, total, passMark, review, bForfeit, duration }` for the result screen.
function marauth.quiz:Finalize(client, quizID, bPass, report)
    if ( !IsValid(client) ) then return end
    if ( !isstring(quizID) or quizID == "" ) then return end

    report = istable(report) and report or {}

    local definition = self:Get(quizID)
    local cooldown = bPass and 0 or self:GetCooldown(client, quizID)
    local character = client:GetCharacter()
    local message = nil
    local guide = nil

    if ( istable(definition) ) then
        if ( bPass ) then
            message = definition.passMessage
        else
            message = definition.failMessage
        end

        if ( istable(definition.guide) ) then
            guide = { name = definition.guide.name or "@quiz.guide.default", url = definition.guide.url }
        end
    end

    if ( istable(character) ) then
        if ( bPass ) then
            character:SetQuizPassed(quizID, true)
        elseif ( cooldown > 0 ) then
            character:SetQuizCooldown(quizID, cooldown)
        end
    end

    local payload = {
        quizID = quizID,
        bPass = bPass == true,
        score = report.score,
        total = report.total,
        passMark = report.passMark,
        review = report.review,
        bForfeit = report.bForfeit == true,
        cooldownRemaining = cooldown,
        message = message,
        guide = guide,
    }

    net.Start("marauth.quiz.result")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnQuizCompleted", client, quizID, bPass, report)
end

--- Ends every session whose clock has run out. A begun attempt past its limit forfeits as though the player had left; an untouched brief is just dropped. Called periodically from `src/services/quiz/sv_hook.lua`.
---@realm server
function marauth.quiz:SweepExpiredSessions()
    local now = CurTime()

    for steam64, session in pairs(self.sessions) do
        if ( !istable(session) ) then
            self.sessions[steam64] = nil
        elseif ( now > session.expiresAt ) then
            local client = player.GetBySteamID64(steam64)

            if ( IsValid(client) and session.bBegun ) then
                self:Forfeit(client, session)
            else
                self.sessions[steam64] = nil
            end
        end
    end
end
