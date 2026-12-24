--- Client-side quiz net handlers. `quiz.open` opens the exam panel on its brief, `quiz.questions` hands it the drawn questions once the player begins, and `quiz.result` either moves the panel to its result screen or, for a rejection, closes it and explains why. The panel lives on `marauth.ui.quizFrame` so a stale instance is always replaced when a new attempt opens.
---@realm client

marauth.ui = marauth.ui or {}

--- Asks the server to open the named quiz. Used by anything client-side that offers a quiz directly.
---@realm client
---@param quizID string Unique quiz identifier.
function marauth.quiz:Request(quizID)
    if ( !isstring(quizID) or quizID == "" ) then return end

    local payload = { quizID = quizID }

    net.Start("marauth.quiz.request")
        net.WriteTable(payload)
    net.SendToServer()
end

net.Receive("marauth.quiz.open", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) ) then return end

    if ( IsValid(marauth.ui.quizFrame) ) then
        marauth.ui.quizFrame:Remove()
    end

    local panel = vgui.Create("marauth.quiz.frame")
    if ( !IsValid(panel) ) then return end

    panel:SetBrief(payload)
    marauth.ui.quizFrame = panel
end)

net.Receive("marauth.quiz.questions", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !istable(payload.questions) ) then return end

    local panel = marauth.ui.quizFrame
    if ( !IsValid(panel) or panel:GetToken() != payload.token ) then
        local payloadValue = { token = payload.token }

        net.Start("marauth.quiz.cancel")
            net.WriteTable(payloadValue)
        net.SendToServer()

        return
    end

    panel:SetQuestions(payload)
end)

net.Receive("marauth.quiz.result", function()
    local payload = net.ReadTable()
    if ( !istable(payload) ) then return end

    local panel = marauth.ui.quizFrame

    if ( payload.reason ) then
        if ( IsValid(panel) and payload.reason != MARAUTH_QUIZ_REASON_IN_PROGRESS ) then
            panel:Close()
        end

        marauth.client:Notify(marauth.quiz:GetReasonMessage(payload.reason, marauth.client, payload.quizID), MARAUTH_TYPE_ALERT)
        return
    end

    if ( IsValid(panel) and panel:GetQuizID() == payload.quizID ) then
        panel:ShowResult(payload)
        return
    end

    if ( payload.bPass ) then
        marauth.client:Notify(marauth.language:Get("quiz.notify.passed"), MARAUTH_TYPE_NOTICE)
    else
        marauth.client:Notify(marauth.language:Get("quiz.notify.failed"), MARAUTH_TYPE_ALERT)
    end
end)
