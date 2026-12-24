---@class marauth.radio
--- Shared radio surface: the channel registry, frequency arithmetic, and the read-only state accessors both realms share. Everything that mutates a player's radio lives in `sv_radio.lua` so the server stays the only writer.
---@realm shared

--- Registers a frequency preset. Presets are what the radio menu lists; a player may also tune manually to any frequency in the band that no preset has claimed. Gating is per-channel: leave `factions` and `classes` unset for an open channel, set either to restrict it. A channel listing both is available to a player who matches *either* list, so a faction-wide net can still name a class that gets it out-of-faction.
---
--- The framework registers no channels of its own, because who is cleared for what is schema knowledge. Schemas declare theirs from `gamemode/src/core/`, which the schema loader runs after addons are up (see `marauth-hl2rp/gamemode/src/core/sh_radio.lua` for a worked example). Both gate lists are resolved when access is checked rather than at registration, so declaring channels before `factions/` and `classes/` have loaded is fine.
---@realm shared
---@param id string Registry key, e.g. `"tac1"`. Re-registering an id overwrites it in place, keeping its position in the menu.
---@param data table `{ name = string, frequency = number, description? = string, factions? = table, classes? = table }`. `factions`/`classes` entries may be registry ids or numeric indices.
---@return boolean bRegistered Whether the channel was accepted.
function marauth.radio:AddChannel(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintWarning("marauth.radio:AddChannel - channel id must be a non-empty string")
        return false
    end

    if ( !istable(data) ) then
        marauth.util:PrintWarning("marauth.radio:AddChannel - channel \"" .. id .. "\" has no data table")
        return false
    end

    local frequency = self:NormalizeFrequency(data.frequency)
    if ( frequency == nil ) then
        marauth.util:PrintWarning("marauth.radio:AddChannel - channel \"" .. id .. "\" has an out-of-band frequency: " .. tostring(data.frequency))
        return false
    end

    local channel = {
        id = id,
        name = isstring(data.name) and data.name or string.upper(id),
        description = isstring(data.description) and data.description or "",
        frequency = frequency,
        factions = istable(data.factions) and data.factions or nil,
        classes = istable(data.classes) and data.classes or nil,
    }

    if ( self.channels[id] == nil ) then
        self.order[#self.order + 1] = id
    end

    self.channels[id] = channel

    return true
end

--- Returns the channel registered under `id`, or nil.
---@realm shared
---@param id string
---@return table|nil
function marauth.radio:GetChannel(id)
    if ( !isstring(id) ) then return nil end

    return self.channels[id]
end

--- Returns every registered channel in registration order.
---@realm shared
---@return table channels Array of channel tables.
function marauth.radio:GetChannels()
    local out = {}

    for i = 1, #self.order do
        local channel = self.channels[self.order[i]]
        if ( channel ) then
            out[#out + 1] = channel
        end
    end

    return out
end

--- Returns the channel that claims a frequency, or nil when the frequency is unclaimed and therefore free for anyone to tune to manually.
---@realm shared
---@param frequency number
---@return table|nil
function marauth.radio:GetChannelByFrequency(frequency)
    frequency = self:NormalizeFrequency(frequency)
    if ( frequency == nil ) then return nil end

    for i = 1, #self.order do
        local channel = self.channels[self.order[i]]
        if ( channel and channel.frequency == frequency ) then return channel end
    end

    return nil
end

-- Resolves a faction/class registry entry named by id or numeric index into its index, or nil when it names nothing.
local function resolveIndex(registry, entry)
    if ( isnumber(entry) ) then return entry end
    if ( !isstring(entry) ) then return nil end

    local found = registry:Get(entry)
    if ( !istable(found) ) then return nil end

    return found.index
end

-- Returns whether `index` appears in a gate list, resolving each entry against the registry it belongs to.
local function matchesGate(registry, list, index)
    for i = 1, #list do
        if ( resolveIndex(registry, list[i]) == index ) then return true end
    end

    return false
end

--- Returns whether a player's character is cleared for a channel. Ungated channels are open to everyone; a gated channel needs the character's faction or class to appear in the matching list.
---@realm shared
---@param client Player The player to test.
---@param channel table A channel table from the registry.
---@return boolean bAllowed
function marauth.radio:CanAccessChannel(client, channel)
    if ( !istable(channel) ) then return false end
    if ( !channel.factions and !channel.classes ) then return true end
    if ( !IsValid(client) ) then return false end

    local character = client:GetCharacter()
    if ( !character ) then return false end

    local bAccess = hook.Run("CanPlayerAccessRadioChannel", client, channel)
    if ( isbool(bAccess) ) then return bAccess end

    if ( channel.factions and matchesGate(marauth.faction, channel.factions, character:GetFaction()) ) then return true end
    if ( channel.classes and matchesGate(marauth.class, channel.classes, character:GetClass()) ) then return true end

    return false
end

--- Returns the channels a player is cleared for, in registration order.
---@realm shared
---@param client Player The player to filter for.
---@return table channels Array of channel tables.
function marauth.radio:GetAvailableChannels(client)
    local out = {}

    for i = 1, #self.order do
        local channel = self.channels[self.order[i]]
        if ( channel and self:CanAccessChannel(client, channel) ) then
            out[#out + 1] = channel
        end
    end

    return out
end

--- Snaps a value onto the tunable band: rejects non-numbers and anything outside `MARAUTH_RADIO_FREQUENCY_MIN`..`MAX`, and rounds what's left to `MARAUTH_RADIO_FREQUENCY_STEP` so `112.23` and `112.2` never end up as two different nets. The "not tuned" sentinel passes through untouched.
---@realm shared
---@param value any Candidate frequency.
---@return number|nil frequency The quantised frequency, or nil when out of band.
function marauth.radio:NormalizeFrequency(value)
    value = tonumber(value)
    if ( value == nil ) then return nil end
    if ( value == MARAUTH_RADIO_FREQUENCY_NONE ) then return MARAUTH_RADIO_FREQUENCY_NONE end
    if ( value < MARAUTH_RADIO_FREQUENCY_MIN or value > MARAUTH_RADIO_FREQUENCY_MAX ) then return nil end

    local steps = math.Round(value / MARAUTH_RADIO_FREQUENCY_STEP)

    return math.Round(steps * MARAUTH_RADIO_FREQUENCY_STEP, 2)
end

--- Returns whether a player may tune to a frequency. Unclaimed in-band frequencies are open to anyone; a frequency a channel has claimed carries that channel's gate, so a locked preset can't be reached by typing its number in by hand.
---@realm shared
---@param client Player The player tuning.
---@param frequency number Candidate frequency.
---@return boolean bAllowed
function marauth.radio:CanUseFrequency(client, frequency)
    frequency = self:NormalizeFrequency(frequency)
    if ( frequency == nil ) then return false end
    if ( frequency == MARAUTH_RADIO_FREQUENCY_NONE ) then return true end

    local channel = self:GetChannelByFrequency(frequency)
    if ( !channel ) then return true end

    return self:CanAccessChannel(client, channel)
end

--- Formats a frequency for display, always to one decimal place ("113.5"). The untuned sentinel renders as a dash.
---@realm shared
---@param frequency number
---@return string
function marauth.radio:FormatFrequency(frequency)
    frequency = tonumber(frequency) or MARAUTH_RADIO_FREQUENCY_NONE
    if ( frequency == MARAUTH_RADIO_FREQUENCY_NONE ) then return "---" end

    return string.format("%.1f", frequency)
end

--- Finds the radio a player is carrying: the first equipped item whose definition sets `ITEM.bIsRadio`. Equipment definitions are readable on both realms, so the client can decide whether to show the radio HUD without asking the server.
---@realm shared
---@param client Player The player to search.
---@return table|nil definition The radio item definition, or nil when none is equipped.
function marauth.radio:FindRadio(client)
    if ( !IsValid(client) ) then return nil end

    local character = client:GetCharacter()
    if ( !character ) then return nil end

    for _, _, definition in character:IterEquipment() do
        if ( istable(definition) and definition.bIsRadio ) then return definition end
    end

    return nil
end

--- Returns whether the player has an equipped radio or a schema-provided integrated radio.
---@realm shared
---@param client Player
---@return boolean
function marauth.radio:HasRadio(client)
    if ( IsValid(client) and client:GetCharacter() and hook.Run("PlayerHasBuiltInRadio", client) == true ) then return true end

    return self:FindRadio(client) != nil
end

--- Whether a schema authorizes this character to monitor every registered channel they may access.
---@realm shared
---@param client Player
---@return boolean
function marauth.radio:IsMonitoringAllChannels(client)
    return IsValid(client) and client:GetCharacter() != nil and hook.Run("PlayerMonitorsAllRadioChannels", client) == true
end

-- Reads one of the owner-private stored character vars, or the fallback when the player has no character.
local function readStored(client, key, fallback)
    if ( !IsValid(client) ) then return fallback end

    local character = client:GetCharacter()
    if ( !character ) then return fallback end

    return character:GetStoredSyncVar(key, fallback)
end

--- Returns whether the player's radio is switched on. Independent of whether they're carrying one, so a radio remembers its state across being stowed and re-equipped.
---@realm shared
---@param client Player
---@return boolean
function marauth.radio:IsEnabled(client)
    return readStored(client, MARAUTH_RADIO_KEY_ENABLED, false) == true
end

--- Returns the frequency the player is tuned to, or `MARAUTH_RADIO_FREQUENCY_NONE`.
---@realm shared
---@param client Player
---@return number
function marauth.radio:GetFrequency(client)
    return tonumber(readStored(client, MARAUTH_RADIO_KEY_FREQUENCY, MARAUTH_RADIO_FREQUENCY_NONE)) or MARAUTH_RADIO_FREQUENCY_NONE
end

--- Returns whether the player is keyed up right now. Broadcast, so this answers for remote players too.
---@realm shared
---@param client Player
---@return boolean
function marauth.radio:IsTransmitting(client)
    if ( !IsValid(client) ) then return false end

    return client:GetSyncVar(MARAUTH_RADIO_KEY_TRANSMITTING, false) == true
end

--- Returns whether a player's radio is live: equipped, switched on, tuned to something, and its holder alive. This is the single gate every transmit and receive path goes through.
---@realm shared
---@param client Player
---@return boolean
function marauth.radio:IsLive(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( !client:GetCharacter() or self.unavailable and self.unavailable[client] ) then return false end
    if ( !self:IsEnabled(client) ) then return false end
    if ( self:GetFrequency(client) == MARAUTH_RADIO_FREQUENCY_NONE ) then return false end

    return self:HasRadio(client) and self:CanUseFrequency(client, self:GetFrequency(client))
end

--- Receives the selected frequency plus authorized registered channels when the schema enables all-channel monitoring.
---@realm shared
---@param listener Player The player receiving.
---@param frequency number The frequency being transmitted on.
---@return boolean
function marauth.radio:CanHearFrequency(listener, frequency)
    frequency = self:NormalizeFrequency(frequency)
    if ( frequency == nil or frequency == MARAUTH_RADIO_FREQUENCY_NONE ) then return false end
    if ( !self:IsLive(listener) ) then return false end

    if ( self:GetFrequency(listener) == frequency ) then return true end

    local channel = self:GetChannelByFrequency(frequency)

    return channel != nil and self:IsMonitoringAllChannels(listener) and self:CanAccessChannel(listener, channel)
end
