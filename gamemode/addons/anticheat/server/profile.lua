--- Steam profile risk scoring.
---
--- The one detector that asks the client for nothing at all. Everything here comes from Steam's own web API, which means a modified client cannot lie to it, cannot strip it, and cannot tell it is running - the properties that make it the most dependable signal in the addon even though each individual input is weak.
---
--- And they are weak. Plenty of ordinary people keep a private profile, own one game, and made the account last week. None of that is evidence of anything on its own, which is why nothing here acts alone: signals are scored, summed, and only the total is worth a flag.
---@realm server

local anticheat = marauth.anticheat

local SUMMARIES_URL = "https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v2/"
local BANS_URL = "https://api.steampowered.com/ISteamUser/GetPlayerBans/v1/"
local OWNED_URL = "https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/"

local DAY = 86400

--- What one profile signal is worth.
---@realm server
---@param signal string
---@return number score
local function scoreFor(signal)
    local scores = istable(MARAUTH_CONFIG_ANTICHEAT_PROFILE_SCORES) and MARAUTH_CONFIG_ANTICHEAT_PROFILE_SCORES or {}

    return tonumber(scores[signal]) or 0
end

--- Fetches one Steam API endpoint and hands back the decoded body. Every failure resolves to nil rather than raising: this whole detector is advisory, and Steam being unreachable must never turn into a verdict about a player.
---@realm server
---@param url string Fully-formed request URL.
---@param callback fun(decoded: table|nil)
local function fetch(url, callback)
    HTTP({
        method  = "GET",
        url     = url,
        timeout = 10,
        success = function(code, body)
            callback(marauth.util:DecodeJSON(body or "", nil))
        end,
        failed = function(reason)
            marauth.util:PrintDebug("[anticheat] Steam API request failed: " .. tostring(reason))
            callback(nil)
        end,
    })
end

--- Reads the summary endpoint into the signals it carries: whether the profile is visible at all, and how old the account is.
---@realm server
---@param decoded table|nil
---@param signals table Accumulator to write into.
local function readSummary(decoded, signals)
    local record = decoded and decoded.response and decoded.response.players and decoded.response.players[1]
    if ( !istable(record) ) then return end

    if ( ( tonumber(record.communityvisibilitystate) or 1 ) != 3 ) then
        signals.private = true
    end

    local created = tonumber(record.timecreated) or 0
    if ( created <= 0 ) then return end

    local days = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_PROFILE_FRESH_DAYS) or 14)
    if ( ( os.time() - created ) < ( days * DAY ) ) then
        signals.fresh = true
    end
end

--- Reads the bans endpoint. A VAC ban is split by age because a ban from eight years ago says something very different about somebody than one from last month.
---@realm server
---@param decoded table|nil
---@param signals table Accumulator to write into.
local function readBans(decoded, signals)
    local record = decoded and decoded.players and decoded.players[1]
    if ( !istable(record) ) then return end

    if ( record.CommunityBanned == true ) then
        signals.community = true
    end

    if ( ( tonumber(record.NumberOfGameBans) or 0 ) > 0 ) then
        signals.gamebanned = true
    end

    if ( ( tonumber(record.NumberOfVACBans) or 0 ) <= 0 ) then return end

    signals.vac = true

    local days = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_PROFILE_VAC_RECENT_DAYS) or 180)
    if ( ( tonumber(record.DaysSinceLastBan) or 99999 ) <= days ) then
        signals.vac_recent = true
    end
end

--- Reads the owned-games endpoint. An account with nothing on it is the shape a throwaway takes; a private profile answers the same way, which is why this only counts when the profile was visible.
---@realm server
---@param decoded table|nil
---@param signals table Accumulator to write into.
local function readOwned(decoded, signals)
    if ( signals.private ) then return end

    local response = decoded and decoded.response
    if ( !istable(response) ) then return end

    if ( ( tonumber(response.game_count) or 0 ) <= 0 ) then
        signals.nogames = true
    end
end

--- Scores an account's Steam profile and flags it if the total crosses the threshold.
---
--- The three endpoints are asked in sequence rather than in parallel: the owned-games reading depends on whether the profile turned out to be visible, and three requests once per session is not worth optimising into a race.
---@realm server
---@param client Player
function anticheat:ScreenProfile(client)
    local key = isstring(MARAUTH_CONFIG_ANTICHEAT_STEAM_API_KEY) and MARAUTH_CONFIG_ANTICHEAT_STEAM_API_KEY or ""
    if ( key == "" ) then return end
    if ( self:IsExempt(client) ) then return end

    local steamID64 = client:SteamID64()
    local signals = {}

    fetch(SUMMARIES_URL .. "?key=" .. key .. "&steamids=" .. steamID64, function(summary)
        readSummary(summary, signals)

        fetch(BANS_URL .. "?key=" .. key .. "&steamids=" .. steamID64, function(bans)
            readBans(bans, signals)

            fetch(OWNED_URL .. "?key=" .. key .. "&steamid=" .. steamID64 .. "&include_played_free_games=1", function(owned)
                readOwned(owned, signals)

                anticheat:ApplyProfileScore(steamID64, signals)
            end)
        end)
    end)
end

--- Totals the signals gathered for an account, stores the score, and raises a flag when it crosses the line.
---@realm server
---@param steamID64 string
---@param signals table Signal set built by the readers above.
function anticheat:ApplyProfileScore(steamID64, signals)
    if ( !self.bReady ) then return end

    local account = self:GetAccount(steamID64)
    if ( account.ownerID64 != "" and account.ownerID64 != steamID64 ) then
        signals.familyshared = true
    end

    local total = 0
    local reasons = {}

    for signal in pairs(signals) do
        local score = scoreFor(signal)
        if ( score <= 0 ) then continue end

        total = total + score
        reasons[#reasons + 1] = signal
    end

    account.riskScore = total
    self:SaveAccount(steamID64)

    local threshold = tonumber(MARAUTH_CONFIG_ANTICHEAT_PROFILE_THRESHOLD) or 55
    if ( total < threshold ) then return end

    table.sort(reasons)

    self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_PROFILE, "Steam profile scored " .. total .. " (" .. table.concat(reasons, ", ") .. ")", {
        score   = total,
        signals = reasons,
    })
end
