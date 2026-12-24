--- Manual step completion request from the client. Used by the "Mark Done" button in the checklist UI for steps with CompletionMode == "manual". The server validates the step exists and is manual mode before honoring it: clients lie for sport.
---@realm server
---@param client Player Player requesting completion.
---@param tid string Tutorial id.
---@param sid string Step id.
net.Receive("marauth.tutorial.complete", function(len, client)
    local tid = net.ReadString()
    local sid = net.ReadString()

    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isstring(tid) or !isstring(sid) ) then return end

    local step = marauth.tutorial:GetStep(tid, sid)
    if ( !istable(step) ) then return end
    if ( step.CompletionMode != "manual" ) then return end

    marauth.tutorial:CompleteStep(client, tid, sid)
end)

--- Focus change request from the client. Pass nil to unfocus.
---@realm server
---@param client Player Player changing focus.
---@param tid string|nil Tutorial id to focus, or nil to unfocus.
net.Receive("marauth.tutorial.focus", function(len, client)
    local tid
    if ( net.ReadBool() ) then
        tid = net.ReadString()
    end

    if ( !marauth.util:IsValidPlayer(client) ) then return end

    if ( tid == nil ) then
        marauth.tutorial:SetFocused(client, nil)
        return
    end

    if ( !isstring(tid) ) then return end

    marauth.tutorial:SetFocused(client, tid)
end)

--- Restarts only an already-assigned guide belonging to the requesting player's current character.
net.Receive("marauth.tutorial.restart", function(len, client)
    local tid = net.ReadString()
    if ( !IsValid(client) or !isstring(tid) or #tid > 96 ) then return end

    if ( !marauth.tutorial:Restart(client, tid) and marauth.notifications ) then
        marauth.notifications:Send(client, "@tutorials.restart.blocked", MARAUTH_TYPE_NOTICE, 5)
    end
end)
