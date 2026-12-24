---@class marauth.auris.logger
--- Console logger subscriber for Auris transcriptions. Mirrors the upstream auris-logger submodule, routed through `marauth.util:Print` so output keeps the framework's `[MARAUTH]` prefix.
---@field cooldowns table<string, number> Per-SteamID64 next-allowed CurTime stamps for rate limiting.
marauth.auris.logger = marauth.auris.logger or {}
marauth.auris.logger.cooldowns = marauth.auris.logger.cooldowns or {}

--- Per-player rate limit gate. Returns true if the player just spoke and is within the cooldown window; otherwise stamps the next-allowed time and returns false.
---@realm server
---@param client Player The speaking player.
---@return boolean True when rate-limited, false when allowed.
function marauth.auris.logger:IsRateLimited(client)
    if ( !IsValid(client) ) then return false end

    local sid = client:SteamID64()
    local now = CurTime()

    if ( ( self.cooldowns[sid] or 0 ) > now ) then return true end

    self.cooldowns[sid] = now + ( MARAUTH_CONFIG_AURIS_LOGGER_COOLDOWN or 0.5 )

    return false
end

--- Drop the rate-limit entry for a player. Called from the ADDON-bound `PlayerDisconnected` hook so long-running servers do not accumulate stale SteamID64 keys.
---@realm server
---@param client Player The disconnecting player.
function marauth.auris.logger:Cleanup(client)
    if ( !IsValid(client) ) then return end

    self.cooldowns[client:SteamID64()] = nil
end

--- Handle a single transcription event.
---@realm server
---@param client Player|nil Speaking player; may be nil if they disconnected before the result arrived.
---@param sid string SteamID64 of the speaker.
---@param text string Transcribed text.
function marauth.auris.logger:OnTranscription(client, sid, text)
    if ( !isstring(sid) or sid == "" ) then
        marauth.util:PrintDebug("[AURIS] Logger: Received transcription with invalid SteamID64, ignoring.")
        return
    end

    if ( !isstring(text) or text == "" ) then
        marauth.util:PrintDebug("[AURIS] Logger: Received empty transcription from " .. sid .. ", ignoring.")
        return
    end

    if ( IsValid(client) and self:IsRateLimited(client) ) then
        marauth.util:PrintDebug("[AURIS] Logger: Rate-limited transcription from " .. client:Nick() .. " (" .. sid .. "), ignoring.")
        return
    end

    local name = IsValid(client) and client:Nick() or "Disconnected"
    if ( IsValid(client) ) then client:Say(text) end
    marauth.util:Print("[AURIS] ", name, "(" .. sid .. "):", text)
end

--- Subscribe the logger to Auris transcriptions if enabled by config.
---@realm server
function marauth.auris.logger:Register()
    if ( !MARAUTH_CONFIG_AURIS_LOGGER_ENABLED ) then
        marauth.util:PrintDebug("[AURIS] Logger disabled via MARAUTH_CONFIG_AURIS_LOGGER_ENABLED.")
        return
    end

    marauth.auris:Subscribe("Logger", function(client, sid, text)
        marauth.auris.logger:OnTranscription(client, sid, text)
    end)

    marauth.util:PrintSuccess("[AURIS] Logger subscribed.")
end
