--- Records the world around the players: radio traffic and tuning, restricted ground and Build Mode. Walking between zones is left out on purpose, because it would fire constantly and say very little.
---@realm server

local logs = marauth.admin.logs

local RADIO_WINDOW = 60
local RADIO_TUNE_WINDOW = 30
local ZONE_THROTTLE = 60
local BUILDER_WINDOW = 15

--- Opens the running count of one player's radio activity on a frequency.
---@realm server
---@param client Player
---@param frequency number
---@return table payload
function logs:OpenRadioRecord(client, frequency)
    local payload = self:Snapshot(client)
    payload.frequency = tonumber(frequency) or 0
    payload.count = 0

    return payload
end

--- Counts someone keying up. Only the frequency is recorded: what was said never reaches the server as text.
---@realm server
---@param client Player
---@param frequency number
function logs:OnRadioTransmitLogged(client, frequency)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("radio_transmission", client:SteamID64() .. ":" .. tostring(frequency), RADIO_WINDOW, function()
        return logs:OpenRadioRecord(client, frequency)
    end)

    payload.count = payload.count + 1
end

--- Counts someone retuning their radio, keeping the frequency they ended on, because working through the dial is one decision however many channels it passes.
---@realm server
---@param client Player
---@param frequency number
function logs:OnRadioTunedLogged(client, frequency)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("radio_tuned", client:SteamID64(), RADIO_TUNE_WINDOW, function()
        return logs:OpenRadioRecord(client, frequency)
    end)

    payload.frequency = tonumber(frequency) or 0
    payload.count = payload.count + 1
end

--- Records a character walking into a zone their faction is barred from.
---@realm server
---@param client Player
---@param zone table
function logs:OnRestrictedZoneLogged(client, zone)
    if ( !self:IsHuman(client) or !istable(zone) ) then return end

    local zoneID = tostring(zone.id or zone.name)
    if ( !self:Throttle("restricted_zone_entered:" .. client:SteamID64() .. ":" .. zoneID, ZONE_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    payload.zone = tostring(zone.name or zoneID)
    self:Add("restricted_zone_entered", payload)
end

--- Counts a Build Mode edit, which covers placements and zones alike, keeping the label of the latest.
---@realm server
---@param client Player
---@param entry table The edit as written to the layout history.
function logs:OnBuilderLogged(client, entry)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("builder_edit", client:SteamID64(), BUILDER_WINDOW, function()
        local record = logs:Snapshot(client)
        record.count = 0
        record.label = ""

        return record
    end)

    payload.count = payload.count + 1
    payload.label = tostring(istable(entry) and entry.label or "")
end

logs:Listen("PlayerRadioTransmitStarted", "world.radio", function(client, frequency)
    logs:OnRadioTransmitLogged(client, frequency)
end)

logs:Listen("PlayerRadioFrequencyChanged", "world.radio.tuned", function(client, frequency)
    logs:OnRadioTunedLogged(client, frequency)
end)

logs:Listen("OnZoneRestrictedEntry", "world.zone", function(client, zone)
    logs:OnRestrictedZoneLogged(client, zone)
end)

logs:Listen("OnBuilderCommitted", "world.builder", function(client, entry)
    logs:OnBuilderLogged(client, entry)
end)
