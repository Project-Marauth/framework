--- Where the gate actually bites. The class picker asks `CanPlayerBecomeClass` before it commits a role change, and this is the listener that answers for blacklists and whitelists. Everything here is server-side on purpose: the requirement rows the menu draws are presentation, and a modified client draws whatever it likes.
---@realm server

--- Decides whether a player may take a faction and class, considering only the sanctions and the whitelist gate. Denials come back as a sentence fit for display, since that is what the class picker shows the player.
---@realm server
---@param client Player
---@param character CHARACTER
---@param faction table
---@param class table
---@return boolean|nil bAllowed Nil to abstain, false to deny.
---@return string|nil reason
function marauth.whitelist:EvaluateRoleChange(client, character, faction, class)
    if ( !IsValid(client) or !istable(character) ) then return end

    local checks = {
        { scope = MARAUTH_BLACKLIST_SCOPE_CLASS,   target = istable(class) and class.id or nil,     label = "@whitelist.kind.class" },
        { scope = MARAUTH_BLACKLIST_SCOPE_FACTION, target = istable(faction) and faction.id or nil, label = "@whitelist.kind.faction" },
    }

    for i = 1, #checks do
        local check = checks[i]
        if ( !isstring(check.target) ) then continue end

        local bBlocked, entry = marauth.blacklist:Is(client, check.scope, check.target)
        if ( !bBlocked ) then continue end

        local reason = istable(entry) and entry.reason or ""
        if ( reason != "" ) then return false, marauth.language:Pack("whitelist.blacklist.reason", check.label, reason) end

        return false, marauth.language:Pack("whitelist.blacklist.plain", check.label)
    end

    local bClassAllowed = self:CanUseRole(character, "class", class)
    if ( !bClassAllowed ) then return false, "@whitelist.denied.class" end

    local bFactionAllowed = self:CanUseRole(character, "faction", faction)
    if ( !bFactionAllowed ) then return false, "@whitelist.denied.faction" end
end

hook.Add("CanPlayerBecomeClass", "marauth.whitelist.gate", function(client, character, faction, class)
    return marauth.whitelist:EvaluateRoleChange(client, character, faction, class)
end)

--- Grants the whitelist a quiz was set up to unlock. A quiz opts in by declaring `grantsWhitelist` on its definition; one that does not is purely informational and passing it changes nothing beyond the pass flag the quiz service already stored.
---@realm server
---@param client Player
---@param quizID string
---@param bPass boolean
function marauth.whitelist:HandleQuizCompleted(client, quizID, bPass)
    if ( !bPass or !marauth.util:IsValidPlayer(client) ) then return end

    local definition = marauth.quiz:Get(quizID)
    if ( !istable(definition) ) then return end

    local whitelistID = definition.grantsWhitelist
    if ( !isstring(whitelistID) or whitelistID == "" ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local bGranted = self:Grant(character, whitelistID, nil)
    if ( !bGranted ) then return end

    marauth.util:Print("[whitelist] \"" .. whitelistID .. "\" granted to " .. client:SteamID64() .. " by passing quiz \"" .. quizID .. "\".")
end

hook.Add("OnQuizCompleted", "marauth.whitelist.quizGrant", function(client, quizID, bPass)
    marauth.whitelist:HandleQuizCompleted(client, quizID, bPass)
end)
