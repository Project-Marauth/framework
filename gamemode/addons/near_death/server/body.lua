--- Returns the server-side record for a downed player, creating it when absent. Holds everything that must not be replicated: the medic claim, attacker attribution, and the frozen clock remainder.
---@realm server
---@param client Player Player to look up.
---@return table entry
function marauth.nearDeath:GetEntry(client)
    local steamID = client:SteamID64()

    local entry = self.downed[steamID]
    if ( !istable(entry) ) then
        entry = {}
        self.downed[steamID] = entry
    end

    return entry
end

--- Drops the server-side record for a player.
---@realm server
---@param client Player Player to clear.
function marauth.nearDeath:ClearEntry(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end

    self:StopBreathing(client)
    self.downed[client:SteamID64()] = nil
end

--- Attaches a medical body through the player ragdoll service.
---@realm server
---@param client Player
---@param dmginfo? CTakeDamageInfo
---@return Entity|nil
function marauth.nearDeath:AttachBody(client, dmginfo)
    local body = marauth.ragdoll:Ragdoll(client, { reason = "nearDeath", dmginfo = dmginfo })
    if ( !IsValid(body) ) then return nil end

    body:SetSyncVar("ragdoll.nearDeath", true)
    marauth.ragdoll:SetLifetime(body, MARAUTH_CONFIG_NEARDEATH_RAGDOLL_LIFETIME)

    return body
end

--- Clears only the medical attachment; an already converted death corpse is left alone.
---@realm server
---@param client Player
function marauth.nearDeath:DetachBody(client)
    if ( client:GetSyncVar("ragdoll.reason", "") != "nearDeath" ) then return end

    marauth.ragdoll:Reset(client)
end
