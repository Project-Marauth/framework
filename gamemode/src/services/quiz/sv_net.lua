--- Server-side quiz net handlers. Four inbound messages from the client: `quiz.request` opens an attempt, `quiz.begin` draws its questions and starts the clock, `quiz.submit` scores it, `quiz.cancel` closes it. Every payload is validated before it reaches the session machine; clients lie for sport.
---@realm server

--- Sends a `quiz.result` failure message to the client carrying a rejection reason code.
---@realm server
---@param client Player The player to notify.
---@param quizID string|nil The quiz identifier, or nil when unknown.
---@param reason string A MARAUTH_QUIZ_REASON_* code describing the rejection.
local function sendRejection(client, quizID, reason)
    local payloadValue = {
        quizID = quizID,
        bPass = false,
        reason = reason,
    }

    net.Start("marauth.quiz.result")
        net.WriteTable(payloadValue)
    net.Send(client)
end

net.Receive("marauth.quiz.request", function(len, client)
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.quizID) or payload.quizID == "" ) then
        sendRejection(client, nil, MARAUTH_QUIZ_REASON_MALFORMED)
        return
    end

    local bOpened, reason = marauth.quiz:Start(client, payload.quizID)
    if ( !bOpened ) then
        sendRejection(client, payload.quizID, reason or MARAUTH_QUIZ_REASON_INELIGIBLE)
    end
end)

net.Receive("marauth.quiz.begin", function(len, client)
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) ) then
        sendRejection(client, nil, MARAUTH_QUIZ_REASON_MALFORMED)
        return
    end

    local bBegun, reason = marauth.quiz:Begin(client, payload.token)
    if ( !bBegun and reason != MARAUTH_QUIZ_REASON_IN_PROGRESS ) then
        sendRejection(client, nil, reason or MARAUTH_QUIZ_REASON_NO_SESSION)
    end
end)

net.Receive("marauth.quiz.submit", function(len, client)
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) or !istable(payload.answers) ) then
        sendRejection(client, nil, MARAUTH_QUIZ_REASON_MALFORMED)
        return
    end

    local _, reason = marauth.quiz:Submit(client, payload.token, payload.answers)
    if ( reason ) then
        sendRejection(client, nil, reason)
    end
end)

net.Receive("marauth.quiz.cancel", function(len, client)
    local payload = net.ReadTable()

    local token = istable(payload) and payload.token or nil

    marauth.quiz:Cancel(client, isstring(token) and token or nil)
end)
