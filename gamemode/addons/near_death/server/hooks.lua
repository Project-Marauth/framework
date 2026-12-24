local ADDON = ADDON

--- Updates ambient body vocals for medical casualties and other unconscious ragdolls.
---@realm server
function ADDON:Think()
    local nearDeath = marauth.nearDeath
    if ( CurTime() < (nearDeath.nextBreathingScan or 0) ) then return end

    nearDeath.nextBreathingScan = CurTime() + 0.25
    for _, client in player.Iterator() do nearDeath:UpdateBreathing(client) end
end

--- Records the hitgroup of the trace attack in flight so the lethality check can apply the headshot carve-out. `ScalePlayerDamage` fires from `TraceAttack`, one step ahead of `TakeDamage`, and this only stores, so it does not matter whether it runs before or after the apparel mitigation listener in the framework.
---@realm server
---@param client Player Player being hit.
---@param hitgroup number HITGROUP_* the trace landed on.
function ADDON:ScalePlayerDamage(client, hitgroup)
    marauth.nearDeath:StampHitgroup(client, hitgroup)
end

--- Converts a lethal blow into the downed state, and folds anything landing on an already-downed body into their bleedout clock. This runs on `EntityTakeDamage` rather than `ScalePlayerDamage` or `DoPlayerDeath` for two reasons: it is the first point at which the damage number is final (apparel mitigation happens earlier, from `TraceAttack`, and only for hitgroup-carrying attacks), and it is the last point at which the kill can still be prevented. Carve-outs simply return, so the ordinary death pipeline runs with nothing in it aware this addon exists.
---@realm server
---@param target Entity Entity taking damage.
---@param dmginfo CTakeDamageInfo The damage.
---@return boolean|nil bBlock True to swallow the damage entirely.
function ADDON:EntityTakeDamage(target, dmginfo)
    if ( !MARAUTH_CONFIG_NEARDEATH_ENABLED ) then return end

    if ( !marauth.util:IsValidPlayer(target) or !target:Alive() ) then return end
    if ( !istable(target:GetCharacter()) ) then return end

    if ( marauth.nearDeath.finishing[target:SteamID64()] ) then return end

    if ( marauth.nearDeath:IsDown(target) ) then
        return marauth.nearDeath:HandleDownedDamage(target, dmginfo)
    end

    if ( dmginfo:GetDamage() < target:Health() ) then return end
    if ( marauth.nearDeath:IsInstantlyLethal(target, dmginfo) ) then return end
    if ( hook.Run("CanPlayerEnterNearDeath", target, dmginfo) == false ) then return end

    if ( !marauth.nearDeath:Down(target, dmginfo) ) then return end

    dmginfo:SetDamage(0)

    return true
end

--- Starts the respawn wait. Covers every death, not just an expired bleedout, so the DECEASED screen is the single exit from a life. A player who dies while still downed (an admin slay, a kill trigger) has their downed state torn down here, since none of that went through the damage hooks.
---@realm server
---@param client Player Player that died.
function ADDON:PlayerDeath(client)
    if ( marauth.nearDeath:IsDown(client) ) then
        marauth.nearDeath:Clear(client, true)
    end

    if ( !istable(client:GetCharacter()) ) then return end

    marauth.nearDeath:EnterDeceased(client)
end

--- Holds a dead player on the DECEASED screen until their respawn wait elapses, then respawns them. Returning a non-nil value is what claims the hook: the base gamemode's own `PlayerDeathThink` respawns on a keypress, and marauth has never overridden it. Deliberately claims the hook only for players actually serving the wait, so anyone dead for another reason (sitting in character selection, for one) keeps the behaviour they have today.
---@realm server
---@param client Player Dead player.
---@return boolean|nil bHandled False while the phase owns them, nothing otherwise.
function ADDON:PlayerDeathThink(client)
    if ( !marauth.nearDeath:IsDeceased(client) ) then return end
    if ( CurTime() < ( tonumber(client:GetSyncVar("nearDeath.deadline", 0)) or 0 ) ) then return false end

    marauth.nearDeath:ResetState(client)
    client:Spawn()

    return false
end

--- Clears every trace of the addon on spawn. The syncvars are keyed by SteamID64 and survive both death and respawn, so without this a second life would inherit the countdown the first one died holding. Doubles as the clean exit for an admin respawn on a downed player.
---@realm server
---@param client Player Player that spawned.
function ADDON:PlayerSpawn(client)
    marauth.nearDeath:Clear(client, true)
end

--- Leaves an abandoned casualty's body to decay rather than vanish, and drops the server-side record. The state is session-only, so reconnecting spawns them normally.
---@realm server
---@param client Player Player that disconnected.
function ADDON:PlayerDisconnected(client)
    if ( !marauth.nearDeath:IsDown(client) ) then
        marauth.nearDeath:ClearEntry(client)
        return
    end

    client:RemoveTimer("nearDeath.bleedout")
    marauth.nearDeath:ResetState(client)
    marauth.nearDeath:ClearEntry(client)
end

--- Starts a treatment when a player holds USE on a downed body. Throttled because the engine fires USE every tick while the key is held, and `marauth.interaction:Begin` pre-empts, so an unthrottled call would restart the dial forever. Stands aside when the entity action menu claims the body, which then offers treatment as one of its actions (`shared/actions.lua`); without that check the two would race over the same key press.
---@realm server
---@param client Player Player pressing USE.
---@param entity Entity Entity they used.
function ADDON:PlayerUse(client, entity)
    if ( !marauth.util:IsValidPlayer(client) or marauth.ragdoll:IsRagdolled(client) ) then return end

    local target = marauth.nearDeath:GetBodyOwner(entity)
    if ( !IsValid(target) ) then return end

    if ( istable(marauth.entityMenu) and isfunction(marauth.entityMenu.Supports) and marauth.entityMenu:Supports(client, entity) ) then return end

    if ( istable(marauth.interaction.active[client:SteamID64()]) ) then return end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    local now = CurTime()
    if ( now < ( clientTable.marauth.nearDeathNextUse or 0 ) ) then return end

    clientTable.marauth.nearDeathNextUse = now + 0.5

    marauth.nearDeath.revive:Begin(client, target)
end

--- Restricts a downed character to the quiet chat classes. Needed because a downed player is still `Alive()`, so the default `CanSay` liveness gate would happily let them shout across the street from the floor.
---@realm server
---@param speaker Player Player talking.
---@param uniqueID string Chat class id.
---@return boolean|nil bBlock
function ADDON:CanPlayerSendMessage(speaker, uniqueID)
    if ( marauth.nearDeath:IsUnconscious(speaker) ) then
        if ( uniqueID == "ooc" or uniqueID == "looc" or uniqueID == "me" or uniqueID == "it" ) then return end

        return false
    end

    if ( !marauth.nearDeath:IsDown(speaker) ) then return end
    if ( MARAUTH_CONFIG_NEARDEATH_CHAT_CLASSES[uniqueID] ) then return end

    return false
end

--- Silences a downed character's voice unless the schema allows it. Asked once per talker by the voice service, not once per listener.
---@realm server
---@param talker Player Player talking.
---@return boolean|nil bAllow False to silence them.
function ADDON:CanPlayerTransmitVoice(talker)
    if ( marauth.nearDeath:IsUnconscious(talker) ) then return false end
    if ( MARAUTH_CONFIG_NEARDEATH_VOICE ) then return end
    if ( !marauth.nearDeath:IsDown(talker) ) then return end

    return false
end

--- Refuses a character switch while down, so swapping characters cannot be used to walk away from a bleeding body. Switching while deceased is left alone: that is an ordinary dead state.
---@realm server
---@param client Player Player switching.
---@return boolean|nil bBlock
function ADDON:CanPlayerUseCharacter(client)
    if ( !marauth.nearDeath:IsDown(client) ) then return end

    return false
end

--- Claims the damage policy for a medical body.
---@realm server
---@param client Player
---@param body Entity
---@param dmginfo CTakeDamageInfo
---@param reason string
---@return boolean|nil
function ADDON:PlayerRagdollTakeDamage(client, body, dmginfo, reason)
    if ( reason != "nearDeath" ) then return end

    return marauth.nearDeath:HandleBodyDamage(body, dmginfo)
end

--- Expires medical casualties whose bodies were unexpectedly removed.
---@realm server
---@param client Player
---@param body Entity
---@param reason string
---@return boolean|nil
function ADDON:OnPlayerRagdollRemoved(client, body, reason)
    if ( reason != "nearDeath" ) then return end

    marauth.nearDeath:Expire(client)

    return true
end

--- Keeps medical recovery under the treatment system's control.
---@realm server
---@param client Player
---@param body Entity
---@param reason string
---@return boolean|nil
function ADDON:CanPlayerRestoreRagdoll(client, body, reason)
    if ( reason == "nearDeath" and marauth.nearDeath.raising != client ) then return false end
end

--- Supplies the abandoned casualty lifetime independently of disconnect hook ordering.
---@realm server
---@param client Player
---@param reason string
---@return number|nil
function ADDON:GetPlayerRagdollOrphanLifetime(client, reason)
    if ( reason == "nearDeath" ) then return MARAUTH_CONFIG_NEARDEATH_ORPHAN_LIFETIME end
end

--- Clears medical clocks on silent death and forced character changes.
---@realm server
---@param client Player
function ADDON:PlayerSilentDeath(client)
    marauth.nearDeath:Clear(client, true)
end

--- Clears medical state before changing characters.
---@realm server
---@param client Player
function ADDON:PreCharacterUnloaded(client)
    marauth.nearDeath:Clear(client, true)
end

--- Prevents another system from taking a medical body away from treatment.
---@realm server
---@param client Player
---@param oldReason string
---@param newReason string
---@return boolean|nil
function ADDON:CanChangePlayerRagdollReason(client, oldReason, newReason)
    if ( oldReason == "nearDeath" and newReason != oldReason ) then return false end
end

--- Clears the medical marker when the service releases a living attachment.
---@realm server
---@param client Player
---@param body Entity
---@param reason string
function ADDON:OnPlayerRagdollReleased(client, body, reason)
    marauth.nearDeath:StopBreathing(client)
    if ( reason == "nearDeath" and IsValid(body) ) then body:SetSyncVar("ragdoll.nearDeath", false) end
end

--- Clears medical clocks when a character is directly replaced without an unload.
---@realm server
---@param client Player
function ADDON:OnCharacterSet(client)
    marauth.nearDeath:Clear(client, true)
end
