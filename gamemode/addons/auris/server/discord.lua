---@class marauth.auris.discord
--- Discord webhook subscriber for Auris transcriptions. Mirrors the upstream auris-discord submodule: posts each transcription as a webhook message with the speaker's nick as the username, optionally attaching the Steam avatar (via the Steam Web API) and the raw voice clip as a WAV file. Reqwest is required to match the upstream submodule and to support multipart uploads cleanly; if missing, the subscriber refuses to register.
marauth.auris.discord = marauth.auris.discord or {}

local hasReqwest = pcall(require, "reqwest")

local BOUNDARY    = "MarauthAurisDiscordBoundary"
local STEAM_API   = "https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v2/"
local USER_AGENT  = "MarauthAurisDiscord/1.0"

MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL    = ""
-- Optional Steam Web API key (https://steamcommunity.com/dev/apikey) used to attach the speaker's Steam avatar to Discord webhook posts. Leave blank to fall back to the webhook's default avatar.
MARAUTH_CONFIG_AURIS_DISCORD_STEAM_API_KEY  = ""

--- Fetch a player's Steam avatar URL via the Steam Web API. Calls `callback(avatarUrl)` with a string URL, or nil if the API key is empty, the request fails, or the response is malformed. Never throws.
---@realm server
---@param sid string SteamID64 of the speaker.
---@param callback function Receives `(avatarUrl|nil)`.
local function fetchAvatar(sid, callback)
    local key = MARAUTH_CONFIG_AURIS_DISCORD_STEAM_API_KEY
    if ( !isstring(key) or key == "" ) then
        callback(nil)
        return
    end

    HTTP({
        method  = "GET",
        url     = STEAM_API .. "?key=" .. key .. "&steamids=" .. sid,
        timeout = 10,
        success = function(_, body)
            local data = util.JSONToTable(body or "")
            local player = data and data.response and data.response.players and data.response.players[1]
            callback(player and player.avatarfull or nil)
        end,
        failed = function()
            callback(nil)
        end,
    })
end

--- Build a multipart/form-data body carrying the JSON payload and a WAV attachment.
---@realm server
---@param name string Username displayed in Discord.
---@param text string Webhook message content.
---@param avatarUrl string|nil Optional avatar URL to override the webhook default.
---@param wav string Raw WAV file bytes to attach as `voice.wav`.
---@return string body Multipart body.
---@return string contentType Content-Type header value (boundary included).
local function buildMultipart(name, text, avatarUrl, wav)
    local payload = util.TableToJSON({ username = name, content = text, avatar_url = avatarUrl })
    local body = "--" .. BOUNDARY .. "\r\n"
        .. "Content-Disposition: form-data; name=\"payload_json\"\r\n"
        .. "Content-Type: application/json\r\n\r\n"
        .. payload .. "\r\n"
        .. "--" .. BOUNDARY .. "\r\n"
        .. "Content-Disposition: form-data; name=\"files[0]\"; filename=\"voice.wav\"\r\n"
        .. "Content-Type: audio/wav\r\n\r\n"
        .. wav .. "\r\n"
        .. "--" .. BOUNDARY .. "--\r\n"

    return body, "multipart/form-data; boundary=" .. BOUNDARY
end

--- POST a single message to the configured Discord webhook. Falls back to a JSON-only payload when no WAV is supplied.
---@realm server
---@param name string Username displayed in Discord (typically the player's nick).
---@param text string Message body sent as the webhook content.
---@param avatarUrl string|nil Optional Steam avatar URL.
---@param wav string|nil Optional WAV bytes to attach as `voice.wav`.
function marauth.auris.discord:Send(name, text, avatarUrl, wav)
    local body, contentType

    if ( wav ) then
        body, contentType = buildMultipart(name, text, avatarUrl, wav)
    else
        body = util.TableToJSON({ username = name, content = text, avatar_url = avatarUrl })
        contentType = "application/json"
    end

    reqwest({
        method  = "POST",
        url     = MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL,
        timeout = 30,
        body    = body,
        type    = contentType,
        headers = { ["User-Agent"] = USER_AGENT },
        success = function(status)
            if ( status != 200 and status != 204 ) then
                marauth.util:PrintWarning("[AURIS] Discord webhook returned HTTP " .. tostring(status))
            end
        end,
        failed = function(err, errExt)
            marauth.util:PrintWarning("[AURIS] Discord webhook failed: " .. tostring(err) .. " (" .. tostring(errExt) .. ")")
        end,
    })
end

--- Handle a single transcription event.
---@realm server
---@param client Player|nil Speaking player; may be nil if they disconnected.
---@param sid string SteamID64 of the speaker.
---@param text string Transcribed text.
---@param audio string|nil Optional float32 PCM bytes (16kHz mono) of the source clip.
function marauth.auris.discord:OnTranscription(client, sid, text, audio)
    if ( !isstring(sid) or sid == "" ) then return end
    if ( !isstring(text) or text == "" ) then return end
    if ( text == "[BLANK_AUDIO]" ) then return end

    local name = IsValid(client) and client:Nick() or "Disconnected"
    local wav  = nil
    if ( MARAUTH_CONFIG_AURIS_DISCORD_ATTACH_AUDIO ) then
        wav = marauth.auris:PCMToWAV(audio)
    end

    fetchAvatar(sid, function(avatarUrl)
        marauth.auris.discord:Send(name, text, avatarUrl, wav)
    end)
end

--- Subscribe the Discord bridge if enabled, configured, and reqwest is available.
---@realm server
function marauth.auris.discord:Register()
    if ( !MARAUTH_CONFIG_AURIS_DISCORD_ENABLED ) then
        marauth.util:PrintDebug("[AURIS] Discord disabled via MARAUTH_CONFIG_AURIS_DISCORD_ENABLED.")
        return
    end

    if ( !isstring(MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL) or MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL == "" ) then
        marauth.util:PrintWarning("[AURIS] Discord enabled but MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL is empty.")
        return
    end

    if ( !hasReqwest ) then
        marauth.util:PrintWarning("[AURIS] Discord requires gmsv_reqwest_*.dll in garrysmod/lua/bin/. Subscriber not registered.")
        return
    end

    marauth.auris:Subscribe("Discord", function(client, sid, text, audio)
        marauth.auris.discord:OnTranscription(client, sid, text, audio)
    end)

    marauth.util:PrintSuccess("[AURIS] Discord subscribed.")
end
