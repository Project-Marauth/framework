local ADDON = ADDON

--- Applies the stored answer as soon as the player arrives, ahead of the platform's own.
---@realm server
---@param client Player
function ADDON:PlayerInitialSpawn(client)
    marauth.accountLink:Restore(client)
end

--- Shows the notice about the limits to a player whose answer came in before they did.
---@realm server
---@param client Player
function ADDON:PlayerReady(client)
    marauth.accountLink:OnPlayerReady(client)
end

--- Drops what was held for a leaving player.
---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    marauth.accountLink:Forget(client)
end

--- Lowers the character slot limit for an unlinked account. Returns nothing otherwise, so other listeners and the configured base decide.
---@realm server
---@param client Player
---@param base number The configured base limit.
---@return number|nil limit
function ADDON:GetCharacterLimit(client, base)
    if ( !marauth.accountLink:IsRestricted(client) ) then return end

    return marauth.accountLink:GetCharacterLimit(base)
end

--- Lengthens a failed quiz's cooldown for an unlinked account. Returns nothing otherwise.
---@realm server
---@param client Player
---@param quizID string
---@param base number The cooldown the quiz declares, in seconds.
---@return number|nil seconds
function ADDON:GetQuizCooldown(client, quizID, base)
    if ( !marauth.accountLink:IsRestricted(client) ) then return end

    return base * marauth.accountLink:GetQuizCooldownScale()
end

--- Resends the slot limit when the answer changes, so the selection screen shows the right number of slots without a rejoin, and shows the notice when the answer is unlinked.
---@realm server
---@param client Player
---@param bLinked boolean
---@param previous boolean|nil
function ADDON:OnAccountLinkChanged(client, bLinked, previous)
    marauth.character:NetworkLimitTo(client)
    marauth.accountLink:NotifyIfRestricted(client)
end

--- Resends the slot limit when a usergroup change grants or removes `MARAUTH_PRIV_UNLINKED_BYPASS`. The character service already does this on every usergroup change, so this only covers the off-duty switch, which changes the effective group without one.
---@realm server
---@param client Player
function ADDON:OnPlayerDutyChanged(client)
    marauth.character:NetworkLimitTo(client)
end
