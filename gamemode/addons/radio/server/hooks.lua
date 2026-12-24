local ADDON = ADDON

-- How often the reconciliation tick runs while someone is keyed up. Fast enough that a radio leaving a player's hands cuts them off within a moment, slow enough to be free the rest of the time.
local TICK_INTERVAL = 0.25

--- Starts the reconciliation timer once the addon is up.
---@realm server
function ADDON:OnLoaded()
    timer.Create("marauth.radio.tick", TICK_INTERVAL, 0, function()
        marauth.radio:Tick()
    end)
end

--- Keys a dying player down. `IsLive` already refuses dead players, but ending the transmission here rebuilds the bridges immediately rather than leaving it to the next tick.
---@realm server
---@param client Player The player that died.
function ADDON:PlayerDeath(client)
    marauth.radio:EndTransmit(client)
end

--- Same for a silent death (admin kills, script cleanup), which doesn't route through `PlayerDeath`.
---@realm server
---@param client Player The player that died.
function ADDON:PlayerSilentDeath(client)
    marauth.radio:EndTransmit(client)
end

--- Clears a leaver off the net. The voice service drops its own bridge entries on disconnect; this recomputes ours so the bookkeeping doesn't keep a dead pair around.
---@realm server
---@param client Player The player that left.
function ADDON:PlayerDisconnected(client)
    marauth.radio.unavailable[client] = true
    marauth.radio:EndTransmit(client)
    marauth.radio:RebuildBridges()
end

--- Re-validates a character's frequency whenever their faction changes. Faction is not a persisted column and channel access is derived from it, so a character who lands on a faction that no longer clears their tuned channel is pushed back off it rather than silently keeping access.
---@realm server
---@param character table The character whose faction moved.
function ADDON:OnCharacterFactionChanged(character)
    if ( !istable(character) ) then return end

    local client = character:GetPlayer()
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.radio:EndTransmit(client)
    local frequency = marauth.radio:GetFrequency(client)
    if ( frequency == MARAUTH_RADIO_FREQUENCY_NONE ) then return end
    if ( marauth.radio:CanUseFrequency(client, frequency) ) then return end

    marauth.radio:EndTransmit(client)
    character:SetStoredSyncVar(MARAUTH_RADIO_KEY_FREQUENCY, MARAUTH_RADIO_FREQUENCY_NONE, marauth.sync.enums.TYPE.RECIPIENTS, client)
    marauth.radio:RebuildBridges()

    client:ChatAddText("@radio.reason.cleared")
end

--- Class changes use the same live access reconciliation as faction changes.
function ADDON:OnCharacterClassChanged(character)
    self:OnCharacterFactionChanged(character)
end

--- Stops both directions of radio delivery before the old character is detached.
function ADDON:PreCharacterUnloaded(client)
    marauth.radio.unavailable[client] = true
    marauth.radio:EndTransmit(client)
end

--- Releases the unload gate only after a new character is attached and removes stale transmission state.
function ADDON:OnCharacterSet(client)
    marauth.radio.unavailable[client] = nil
    marauth.radio:EndTransmit(client)
end

--- Reconciles delivery after character load has restored the private radio settings.
function ADDON:OnCharacterLoaded(client)
    self:OnCharacterSet(client)
end
