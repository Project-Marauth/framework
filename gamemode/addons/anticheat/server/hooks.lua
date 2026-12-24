--- When the anti-cheat asks its questions. Every body here delegates to a named method; the hooks only decide the moment.
---@realm server

local anticheat = marauth.anticheat

--- Decides what a machine's other accounts mean for the one that just arrived on it.
---
--- Two guards come before any conclusion. A machine carrying more accounts than `_SHARED_MACHINE_THRESHOLD` stops counting as identifying at all and is marked as such - a family PC, a shared flat, an internet cafe - because without that the first account on it to be banned takes every other one with it. And a pair staff have vouched for is skipped outright.
---
--- Only ever acts on the account that just arrived, never the one already on record. That direction is the whole safety property: the identity file lives on the player's disk where another addon, a screenshot or a posted data folder can leak it, so if acting on the older account were possible then presenting somebody else's copied cookie would be enough to get them banned.
---
--- With no banned account behind the link, the alt rule is on its own, and `MARAUTH_ANTICHEAT_ACTION_EVASION` is the setting that declines to act there. It is the one worth running: a machine shared with somebody in good standing is a household far more often than it is an alt.
---@realm server
---@param client Player The player who just identified.
---@param others table The other accounts on their machine.
function anticheat:ResolveAlts(client, others)
    if ( #others == 0 ) then return end

    local steamID64 = client:SteamID64()
    local account = self:GetAccount(steamID64)
    local threshold = math.max(2, tonumber(MARAUTH_CONFIG_ANTICHEAT_SHARED_MACHINE_THRESHOLD) or 4)

    if ( ( #others + 1 ) >= threshold ) then
        if ( !account.bSharedMachine ) then
            account.bSharedMachine = true
            self:SaveAccount(steamID64)

            marauth.util:Print("[anticheat] " .. steamID64 .. " is on a machine carrying " .. ( #others + 1 ) .. " accounts. Treating it as shared and stopping there.")
        end

        return
    end

    local linked = {}
    local banned = {}

    for i = 1, #others do
        local other = others[i]
        if ( self:AreLinked(steamID64, other) ) then continue end

        linked[#linked + 1] = other

        if ( marauth.ban:Evaluate(MARAUTH_BAN_KIND_STEAMID, other) ) then
            banned[#banned + 1] = other
        end
    end

    if ( #linked == 0 ) then return end

    local evidence = {
        machineAccounts = linked,
        bannedAccounts  = banned,
    }

    if ( #banned > 0 ) then
        evidence.source = MARAUTH_ANTICHEAT_SOURCE_EVASION

        self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_EVASION, "Same machine as banned account " .. banned[1], evidence)
        return
    end

    if ( self:GetAction(MARAUTH_ANTICHEAT_FLAG_ALT) == MARAUTH_ANTICHEAT_ACTION_EVASION ) then
        self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_ALT, "Same machine as " .. linked[1] .. ", which is not banned", evidence)
        return
    end

    evidence.source = MARAUTH_ANTICHEAT_SOURCE_ALT

    self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_ALT, "Same machine as " .. linked[1], evidence)
end

--- Handles a client's identity reply: verifies the cookie, mints one if they had none, records the machine, and hands the result to the alt rule and the fingerprint comparison.
---
--- The traits are stored before the cookie is branched on rather than only in the half where it verified. A client with no usable cookie is about to be given a brand new machine identity that matches nothing, which is precisely the case where the traits are the only thing left that can recognise them - storing them only for clients that kept their cookie would leave the comparison blind to every wipe.
---@realm server
---@param client Player
---@param cookie any The device cookie they reported.
---@param params any The traits they reported.
function anticheat:HandleIdentity(client, cookie, params)
    local clientTable = client:GetTable()
    if ( clientTable.bAnticheatIdentified ) then return end

    clientTable.bAnticheatIdentified = true

    local steamID64 = client:SteamID64()

    timer.Remove("marauth.anticheat.identify." .. steamID64)

    if ( self:IsExempt(client) ) then return end

    local nonce, status = self:ValidateDevice(client, cookie)

    if ( status == "foreign" or status == "forged" ) then
        self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_FORGED, "Presented a device cookie this server did not issue to them (" .. status .. ")", { status = status })
    end

    self:HandleFingerprint(steamID64, params)

    if ( !nonce ) then
        self:MintFor(client, status)
        return
    end

    self:RecordDevice(steamID64, nonce, function(others)
        local target = player.GetBySteamID64(steamID64)
        if ( !IsValid(target) ) then return end

        self:ResolveAlts(target, others)
    end)
end

--- Mints a device cookie for a client that presented none, or one that did not check out, and asks them to store it.
---
--- A client that reports no cookie while the server already holds machines for their account is not a new installation, it is a wiped one. That is worth noticing on its own: it is what deleting the identity files looks like from this side.
---@realm server
---@param client Player
---@param status string Why they need a new one.
function anticheat:MintFor(client, status)
    local steamID64 = client:SteamID64()
    local cookie, nonce = self:MintDevice(steamID64)

    self:GetDevices(steamID64, function(existing)
        local target = player.GetBySteamID64(steamID64)
        if ( !IsValid(target) ) then return end

        if ( status == "absent" and #existing > 0 ) then
            anticheat:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_WIPE, "Reported no device identity despite " .. #existing .. " already on record", { knownDevices = #existing })
        end

        anticheat:RecordDevice(steamID64, nonce, function(others)
            local stillHere = player.GetBySteamID64(steamID64)
            if ( !IsValid(stillHere) ) then return end

            anticheat:ResolveAlts(stillHere, others)
        end)

        net.Start("marauth.anticheat.mint")
            net.WriteString(cookie)
        net.Send(target)
    end)
end

--- Stores the traits a client reported and compares them against the banned accounts on record.
---@realm server
---@param steamID64 string
---@param params any The raw trait table they reported.
function anticheat:HandleFingerprint(steamID64, params)
    local clean = self:SanitizeParams(params)
    if ( !clean ) then return end

    self:StoreFingerprint(steamID64, clean)

    self:FindSimilarBanned(steamID64, clean, function(matches)
        if ( #matches == 0 ) then return end
        if ( self:AreLinked(steamID64, matches[1].steamID64) ) then return end

        local account = self:GetAccount(steamID64)
        if ( account.bSharedMachine or account.bExempt ) then return end

        self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_EVASION, "Installation matches banned account " .. matches[1].steamID64 .. " at " .. matches[1].similarity .. "%", {
            source     = MARAUTH_ANTICHEAT_SOURCE_EVASION,
            matches    = matches,
            similarity = matches[1].similarity,
        })
    end)
end

--- Records that a player has connected and starts the checks that do not need the client's cooperation.
---@realm server
---@param client Player
function anticheat:OnPlayerReady(client)
    if ( self:IsExempt(client) ) then return end

    local steamID64 = client:SteamID64()
    local account = self:GetAccount(steamID64)

    account.lastSeen = os.time()
    self:SaveAccount(steamID64)

    self:ScreenAddress(client)
    self:ScreenProfile(client)
end

hook.Add("PlayerAuthed", "marauth.anticheat.authed", function(client, steamID)
    timer.Simple(0, function()
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        anticheat:OnPlayerReady(client)
    end)
end)

-- The only place family sharing can be read. Note the signature: no player argument, `steamID` in `STEAM_0` form, and `ownerID` already the owner's SteamID64. It does not fire in singleplayer or for duplicate multirun clients on a LAN server, so silence here means "no answer", never "not shared".
hook.Add("NetworkIDValidated", "marauth.anticheat.familyshare", function(name, steamID, ownerID)
    local steamID64 = util.SteamIDTo64(steamID)
    if ( !marauth.util:IsSteamID64(steamID64) or !marauth.util:IsSteamID64(ownerID) ) then return end
    if ( ownerID == steamID64 ) then return end

    anticheat:HandleFamilyShare(steamID64, ownerID)
end)

--- Records that an account is playing on somebody else's licence, and acts if that somebody is banned.
---
--- Only ever in that direction. The borrower using a banned person's copy is the case worth stopping, because it costs an evader a second copy of the game to get around. The reverse - punishing whoever lent the licence for what the borrower did - would mean banning a parent for their child, and is never done.
---@realm server
---@param steamID64 string The account playing.
---@param ownerID64 string The account that owns the licence.
function anticheat:HandleFamilyShare(steamID64, ownerID64)
    local account = self:GetAccount(steamID64)
    account.ownerID64 = ownerID64
    self:SaveAccount(steamID64)

    if ( !marauth.ban:Evaluate(MARAUTH_BAN_KIND_STEAMID, ownerID64) ) then return end

    self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE, "Playing on a licence owned by banned account " .. ownerID64, {
        ownerID64 = ownerID64,
        source    = MARAUTH_ANTICHEAT_SOURCE_EVASION,
    })
end

-- Asking on `PlayerInitialSpawn` alone is too early: the client's Lua may still be loading and would never receive the request. The delay is what makes the timeout below mean "did not answer" rather than "was not ready yet".
hook.Add("PlayerInitialSpawn", "marauth.anticheat.identify", function(client)
    timer.Simple(math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_DELAY) or 8), function()
        if ( !marauth.util:IsValidPlayer(client) ) then return end
        if ( anticheat:IsExempt(client) ) then return end

        local steamID64 = client:SteamID64()

        net.Start("marauth.anticheat.identify")
        net.Send(client)

        timer.Create("marauth.anticheat.identify." .. steamID64, math.max(5, tonumber(MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_TIMEOUT) or 45), 1, function()
            if ( !IsValid(player.GetBySteamID64(steamID64)) ) then return end

            anticheat:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_SILENT, "Did not answer the identity check", {})
        end)
    end)
end)

-- The timer is keyed on the account rather than the entity, so it has to be cleared by hand: without this a player who leaves mid-check is flagged for silence they were never around to break.
hook.Add("PlayerDisconnected", "marauth.anticheat.cleanup", function(client)
    if ( !IsValid(client) ) then return end

    timer.Remove("marauth.anticheat.identify." .. client:SteamID64())
end)

hook.Add("OnDatabaseTablesReady", "marauth.anticheat.hydrate", function()
    anticheat:EnsureIndexes()
    anticheat:EnsureIPProviderColumn(function()
        anticheat:Hydrate()
    end)
end)
