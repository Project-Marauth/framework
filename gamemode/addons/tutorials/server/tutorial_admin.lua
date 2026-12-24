--- Runs the configured AdminCheck predicate in a pcall to decide whether `client` may use the tutorial console commands.
---@realm server
---@param client Player Player issuing the command.
---@return boolean bAuthorized True only when the AdminCheck returns true.
local function isAuthorized(client)
    local check = marauth.tutorial.config.AdminCheck
    if ( !isfunction(check) ) then return false end

    local bOk, bResult = pcall(check, client)
    if ( !bOk ) then
        marauth.util:PrintError("[Tutorial] AdminCheck errored: " .. tostring(bResult))
        return false
    end

    return bResult == true
end

concommand.Add("marauth_tutorial_start", function(client, _, args)
    if ( !isAuthorized(client) ) then return end

    local tid = args[1]
    if ( !isstring(tid) or tid == "" ) then
        client:PrintMessage(HUD_PRINTCONSOLE, "Usage: marauth_tutorial_start <tutorialID>\n")
        return
    end

    marauth.tutorial:Start(client, tid)
end)

concommand.Add("marauth_tutorial_complete", function(client, _, args)
    if ( !isAuthorized(client) ) then return end

    local tid, sid = args[1], args[2]
    if ( !isstring(tid) or tid == "" or !isstring(sid) or sid == "" ) then
        client:PrintMessage(HUD_PRINTCONSOLE, "Usage: marauth_tutorial_complete <tutorialID> <stepID>\n")
        return
    end

    marauth.tutorial:CompleteStep(client, tid, sid)
end)

concommand.Add("marauth_tutorial_reset", function(client, _, args)
    if ( !isAuthorized(client) ) then return end

    local tid = args[1]
    if ( !isstring(tid) or tid == "" ) then
        client:PrintMessage(HUD_PRINTCONSOLE, "Usage: marauth_tutorial_reset <tutorialID>\n")
        return
    end

    marauth.tutorial:Reset(client, tid)
end)

concommand.Add("marauth_tutorial_focus", function(client, _, args)
    if ( !isAuthorized(client) ) then return end

    local tid = args[1]
    if ( !isstring(tid) or tid == "" ) then
        marauth.tutorial:SetFocused(client, nil)
        return
    end

    marauth.tutorial:SetFocused(client, tid)
end)

concommand.Add("marauth_tutorial_status", function(client, _, args)
    if ( !isAuthorized(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local tid = args[1]
    if ( isstring(tid) and tid != "" ) then
        local progress = marauth.tutorial:GetProgress(character, tid)
        client:PrintMessage(HUD_PRINTCONSOLE, "[Tutorial] " .. tid .. ": "
            .. progress.completedCount .. "/" .. progress.totalCount
            .. " steps (" .. progress.requiredCount .. " required), "
            .. (progress.bCompleted and "completed" or (progress.bStarted and "in progress" or "not started"))
            .. "\n")
        return
    end

    client:PrintMessage(HUD_PRINTCONSOLE, "[Tutorial] All registered tutorials:\n")

    for id, def in pairs(marauth.tutorial:GetAll()) do
        local progress = marauth.tutorial:GetProgress(character, id)
        client:PrintMessage(HUD_PRINTCONSOLE, "  " .. id .. ": " .. tostring(def.Name)
            .. ": " .. progress.completedCount .. "/" .. progress.totalCount
            .. (progress.bCompleted and " [done]" or (progress.bStarted and " [active]" or ""))
            .. "\n")
    end

    local focused = marauth.tutorial:GetFocused(character)
    client:PrintMessage(HUD_PRINTCONSOLE, "[Tutorial] Focused: " .. tostring(focused or "(none)") .. "\n")
end)
