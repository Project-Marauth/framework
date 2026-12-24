---@class marauth.radio
--- Server-side radio authority. Keying up bridges the talker to everyone receiving their frequency through a non-positional feed while their proximity voice continues using the normal voice mode, range, and occlusion rules.
---@field bridged table<string, table> Pairs this addon currently holds a voice bridge open for, keyed the same way `RebuildBridges` computes them.
---@realm server
marauth.radio.bridged = marauth.radio.bridged or {}
marauth.radio.unavailable = marauth.radio.unavailable or setmetatable({}, {__mode = "k"})
marauth.radio.incomingSent = marauth.radio.incomingSent or setmetatable({}, {__mode = "k"})

--- Directional key for radio delivery; monitoring never grants a reverse voice route.
local function pairKey(a, b)
    return a:SteamID64() .. ":" .. b:SteamID64()
end

--- Reconciles one-way delivery and operator-only incoming channel labels; old symmetric radio claims are released during migration without disturbing phones.
---@realm server
function marauth.radio:RebuildBridges()
    local desired = {}
    local incoming = {}

    for _, talker in player.Iterator() do
        if ( !self:IsTransmitting(talker) or !self:IsLive(talker) ) then continue end

        local frequency = self:GetFrequency(talker)

        for _, listener in player.Iterator() do
            if ( listener == talker ) then continue end
            if ( !self:CanHearFrequency(listener, frequency) ) then continue end

            local key = pairKey(talker, listener)
            if ( desired[key] == nil ) then
                desired[key] = { a = talker, b = listener, bDirected = true }
            end

            if ( self:IsMonitoringAllChannels(listener) ) then
                local channel = self:GetChannelByFrequency(frequency)
                local label = channel and channel.name or self:FormatFrequency(frequency)
                incoming[listener] = incoming[listener] or {}
                incoming[listener][string.sub(string.gsub(label, "[%c]", " "), 1, 64)] = true
            end
        end
    end

    for key, pair in pairs(self.bridged) do
        if ( !IsValid(pair.a) or !IsValid(pair.b) ) then
            self.bridged[key] = nil
            continue
        end

        if ( desired[key] and pair.bDirected ) then continue end

        if ( pair.bDirected ) then
            marauth.voice:RemoveDirectedBridge(pair.b, pair.a, MARAUTH_RADIO_BRIDGE_OWNER)
        else
            marauth.voice:RemoveBridge(pair.a, pair.b, MARAUTH_RADIO_BRIDGE_OWNER)
        end

        self.bridged[key] = nil
    end

    for key, pair in pairs(desired) do
        if ( self.bridged[key] ) then continue end

        marauth.voice:AddDirectedBridge(pair.b, pair.a, MARAUTH_RADIO_BRIDGE_OWNER)
        self.bridged[key] = pair
    end

    for _, listener in player.Iterator() do
        local labels = table.GetKeys(incoming[listener] or {})
        table.sort(labels)
        while ( #labels > 8 ) do table.remove(labels) end
        local signature = table.concat(labels, "\n")
        if ( signature != ( self.incomingSent[listener] or "" ) ) then
            self.incomingSent[listener] = signature

            net.Start("marauth.radio.incoming")
                net.WriteUInt(#labels, 16)
                for i = 1, #labels do
                    net.WriteString(labels[i])
                end
            net.Send(listener)
        end
    end
end

--- Returns every player currently receiving traffic on a frequency.
---@realm server
---@param frequency number The frequency to collect listeners for.
---@param exclude? Player A player to leave out, normally the talker.
---@return table listeners Array of players.
function marauth.radio:GetListeners(frequency, exclude)
    local out = {}

    for _, listener in player.Iterator() do
        if ( listener == exclude ) then continue end
        if ( !self:CanHearFrequency(listener, frequency) ) then continue end

        out[#out + 1] = listener
    end

    return out
end

--- Switches a player's radio on or off. Persisted on the character and addressed to its owner. Switching off drops them off the net immediately, including mid-transmission.
---@realm server
---@param client Player The radio's holder.
---@param bEnabled boolean Whether the radio should be powered.
---@return boolean bChanged Whether the state actually moved.
function marauth.radio:SetEnabled(client, bEnabled)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    local character = client:GetCharacter()
    if ( !character ) then return false end

    bEnabled = bEnabled == true
    if ( self:IsEnabled(client) == bEnabled ) then return false end

    character:SetStoredSyncVar(MARAUTH_RADIO_KEY_ENABLED, bEnabled, marauth.sync.enums.TYPE.RECIPIENTS, client)

    if ( !bEnabled ) then
        self:EndTransmit(client)
    end

    self:RebuildBridges()
    hook.Run("PlayerRadioToggled", client, bEnabled)

    return true
end

--- Tunes a player's radio. Rejects out-of-band frequencies and presets the character isn't cleared for, so a locked channel can't be reached by typing its number in by hand.
---@realm server
---@param client Player The radio's holder.
---@param frequency number The frequency to tune to, or `MARAUTH_RADIO_FREQUENCY_NONE` to clear.
---@return boolean bChanged Whether the radio actually retuned.
function marauth.radio:SetFrequency(client, frequency)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    local character = client:GetCharacter()
    if ( !character ) then return false end

    frequency = self:NormalizeFrequency(frequency)
    if ( frequency == nil ) then return false end
    if ( !self:CanUseFrequency(client, frequency) ) then return false end
    if ( self:GetFrequency(client) == frequency ) then return false end

    self:EndTransmit(client)

    character:SetStoredSyncVar(MARAUTH_RADIO_KEY_FREQUENCY, frequency, marauth.sync.enums.TYPE.RECIPIENTS, client)

    self:RebuildBridges()
    hook.Run("PlayerRadioFrequencyChanged", client, frequency)

    return true
end

--- Keys a player up, sending their voice to radio listeners while preserving normal proximity speech.
---@realm server
---@param client Player The player keying up.
---@return boolean bStarted Whether the transmission opened.
function marauth.radio:BeginTransmit(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( self:IsTransmitting(client) ) then return false end
    if ( !self:IsLive(client) ) then return false end
    if ( hook.Run("CanPlayerUseRadio", client) == false ) then return false end

    client:SetSyncVar(MARAUTH_RADIO_KEY_TRANSMITTING, true)

    self:RebuildBridges()
    hook.Run("PlayerRadioTransmitStarted", client, self:GetFrequency(client))

    return true
end

--- Keys a player back down and returns their voice to the world.
---@realm server
---@param client Player The player releasing.
---@return boolean bStopped Whether a transmission was open to close.
function marauth.radio:EndTransmit(client)
    if ( !IsValid(client) ) then return false end

    if ( !self:IsTransmitting(client) ) then
        self:RebuildBridges()
        return false
    end

    client:SetSyncVar(MARAUTH_RADIO_KEY_TRANSMITTING, false)

    self:RebuildBridges()
    hook.Run("PlayerRadioTransmitEnded", client)

    return true
end

--- Periodic reconciliation, run only while at least one transmission is open. Keying up is a net message but *stopping being able to* transmit isn't an event we can hook cleanly (a radio can leave a player's hands by being unequipped, dropped, stolen, or wiped on a faction change), so anyone who has stopped being live is keyed down here and the bridge set is recomputed to catch listeners who have dropped off the same way.
---@realm server
function marauth.radio:Tick()
    local bAny = false

    for _, client in player.Iterator() do
        if ( !self:IsTransmitting(client) ) then continue end

        bAny = true

        if ( !self:IsLive(client) ) then
            self:EndTransmit(client)
        end
    end

    if ( !bAny ) then return end

    self:RebuildBridges()
end
