--- Proxy and VPN detection through proxycheck.io.
---
--- Runs after the player is already on the server rather than at the connect gate, and that is a design choice rather than a compromise. `CheckPassword` has to answer in the same frame, so an HTTP lookup cannot happen there at all; and it is called again for every retried connect packet, so anything that counted or recorded from inside it would count an unknown number of times. After authentication the hook fires exactly once per session, which is what makes a strike meaningful.
---
--- Nothing here ever fails closed. A missing key, a timed-out request, a provider having a bad afternoon: all of them resolve to "we do not know", and not knowing is never grounds for removing anybody.
---@realm server

local anticheat = marauth.anticheat

-- Verdicts held in memory so a reconnect never re-queries. Backed by `anticheat_ip`, which is what survives a restart.
anticheat.ipCache = anticheat.ipCache or {}

-- Addresses with a request currently outstanding, so a burst of reconnects opens one socket rather than one per attempt.
anticheat.ipPending = anticheat.ipPending or {}

-- How many requests are in flight, against `_PROXYCHECK_CONCURRENCY`.
anticheat.ipInFlight = anticheat.ipInFlight or 0

-- Addresses waiting for a slot, oldest first.
anticheat.ipQueue = anticheat.ipQueue or {}

local STATUS_OK = "ok"
local STATUS_ERROR = "error"

--- Whether a cached verdict is still worth trusting. Errors expire far sooner than answers: a failed lookup should be retried once the provider has had a chance to recover, while a real verdict is good for hours.
---@realm server
---@param verdict? table
---@return boolean bFresh
local function isFresh(verdict)
    if ( !istable(verdict) ) then return false end

    local ttl = verdict.status == STATUS_ERROR and ( tonumber(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_ERROR_TTL) or 900 )
        or ( tonumber(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TTL) or 21600 )

    return ( os.time() - ( tonumber(verdict.checkedAt) or 0 ) ) < ttl
end

--- Writes a verdict to both the memory cache and the table behind it.
---@realm server
---@param ip string
---@param verdict table
local function storeVerdict(ip, verdict)
    verdict.ip = ip
    verdict.checkedAt = os.time()
    anticheat.ipCache[ip] = verdict

    local tableName = marauth.database:Table("anticheat_ip")

    local update = marauth.mysql:Update(tableName)
    update:Update("status", verdict.status)
    update:Update("bProxy", verdict.bProxy and 1 or 0)
    update:Update("type", verdict.type or "")
    update:Update("provider", verdict.provider or "")
    update:Update("asn", verdict.asn or "")
    update:Update("country", verdict.country or "")
    update:Update("risk", verdict.risk or 0)
    update:Update("checkedAt", verdict.checkedAt)
    update:Where("ip", ip)
    update:Execute()

    local insert = marauth.mysql:InsertIgnore(tableName)
    insert:Insert("ip", ip)
    insert:Insert("status", verdict.status)
    insert:Insert("bProxy", verdict.bProxy and 1 or 0)
    insert:Insert("type", verdict.type or "")
    insert:Insert("provider", verdict.provider or "")
    insert:Insert("asn", verdict.asn or "")
    insert:Insert("country", verdict.country or "")
    insert:Insert("risk", verdict.risk or 0)
    insert:Insert("checkedAt", verdict.checkedAt)
    insert:Execute()
end

--- Reads the provider's reply into a verdict. proxycheck answers `{ status = "ok", ["1.2.3.4"] = { proxy = "yes", type = ..., provider = ..., asn = ..., isocode = ..., risk = ... } }`, so the address itself is the key the interesting half hangs off.
---@realm server
---@param ip string
---@param body string Raw response body.
---@return table verdict
local function parseVerdict(ip, body)
    local decoded = marauth.util:DecodeJSON(body, nil)
    if ( !istable(decoded) or decoded.status != "ok" ) then
        return { status = STATUS_ERROR, bProxy = false }
    end

    local record = decoded[ip]
    if ( !istable(record) ) then
        return { status = STATUS_ERROR, bProxy = false }
    end

    return {
        status   = STATUS_OK,
        bProxy   = record.proxy == "yes" or record.vpn == "yes",
        type     = isstring(record.type) and record.type or "",
        provider = isstring(record.provider) and record.provider or "",
        asn      = isstring(record.asn) and record.asn or "",
        country  = isstring(record.isocode) and record.isocode or "",
        risk     = tonumber(record.risk) or 0,
    }
end

--- Starts the next queued lookup, if there is one and there is room for it.
---@realm server
local function drainQueue()
    if ( #anticheat.ipQueue == 0 ) then return end
    if ( anticheat.ipInFlight >= ( tonumber(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_CONCURRENCY) or 4 ) ) then return end

    local nextIP = table.remove(anticheat.ipQueue, 1)
    anticheat:Query(nextIP)
end

--- Settles one lookup: stores the verdict, releases the slot, and hands the answer to everyone who was waiting on that address.
---@realm server
---@param ip string
---@param verdict table
local function settle(ip, verdict)
    storeVerdict(ip, verdict)

    local waiting = anticheat.ipPending[ip]
    anticheat.ipPending[ip] = nil
    anticheat.ipInFlight = math.max(0, anticheat.ipInFlight - 1)

    if ( istable(waiting) ) then
        for i = 1, #waiting do
            waiting[i](verdict)
        end
    end

    drainQueue()
end

--- Asks the provider about one address. Never called directly - go through `CheckAddress`, which handles the cache and the in-flight guard.
---@realm server
---@param ip string
function anticheat:Query(ip)
    local key = isstring(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY) and MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY or ""

    self.ipInFlight = self.ipInFlight + 1

    HTTP({
        method  = "GET",
        url     = MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_URL .. ip .. "?key=" .. key .. "&vpn=1&asn=1&risk=1",
        timeout = tonumber(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TIMEOUT) or 8,
        success = function(code, body)
            settle(ip, parseVerdict(ip, body or ""))
        end,
        failed = function(reason)
            marauth.util:PrintDebug("[anticheat] proxy lookup for " .. ip .. " failed: " .. tostring(reason))
            settle(ip, { status = STATUS_ERROR, bProxy = false })
        end,
    })
end

--- Resolves a verdict for an address, from cache where possible and from the provider where not.
---
--- Callers never wait on this without an answer arriving: a cached verdict calls back immediately, a request already in flight for the same address simply adds another listener rather than opening a second socket, and an address with no key configured resolves to "unknown" straight away.
---@realm server
---@param ip? string
---@param callback fun(verdict: table)
function anticheat:CheckAddress(ip, callback)
    ip = marauth.ban:NormalizeIP(ip)

    if ( !ip or self:IsLocalAddress(ip) ) then
        callback({ status = STATUS_ERROR, bProxy = false })
        return
    end

    local key = isstring(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY) and MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY or ""
    if ( key == "" ) then
        callback({ status = STATUS_ERROR, bProxy = false })
        return
    end

    local cached = self.ipCache[ip]
    if ( isFresh(cached) ) then
        callback(cached)
        return
    end

    local waiting = self.ipPending[ip]
    if ( istable(waiting) ) then
        waiting[#waiting + 1] = callback
        return
    end

    self.ipPending[ip] = { callback }

    if ( self.ipInFlight >= ( tonumber(MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_CONCURRENCY) or 4 ) ) then
        self.ipQueue[#self.ipQueue + 1] = ip
        return
    end

    self:Query(ip)
end

--- Whether a verdict should count against the player who arrived on it, after the allowances have had their say.
---@realm server
---@param verdict table
---@return boolean bHit
function anticheat:IsProxyHit(verdict)
    if ( !istable(verdict) or verdict.status != STATUS_OK ) then return false end

    if ( istable(MARAUTH_CONFIG_ANTICHEAT_ASN_ALLOW) and verdict.asn != "" ) then
        for i = 1, #MARAUTH_CONFIG_ANTICHEAT_ASN_ALLOW do
            if ( tostring(MARAUTH_CONFIG_ANTICHEAT_ASN_ALLOW[i]) == verdict.asn ) then return false end
        end
    end

    if ( istable(MARAUTH_CONFIG_ANTICHEAT_COUNTRY_ALLOW) and verdict.country != "" ) then
        for i = 1, #MARAUTH_CONFIG_ANTICHEAT_COUNTRY_ALLOW do
            if ( tostring(MARAUTH_CONFIG_ANTICHEAT_COUNTRY_ALLOW[i]) == verdict.country ) then return false end
        end
    end

    if ( verdict.bProxy ) then return true end

    local threshold = tonumber(MARAUTH_CONFIG_ANTICHEAT_RISK_THRESHOLD) or 0

    return threshold > 0 and ( tonumber(verdict.risk) or 0 ) >= threshold
end

--- Screens the address a player arrived on, flagging a proxy and escalating to evasion once they have used enough different ones.
---
--- Strikes are the count of distinct proxy addresses an account has been seen on, not a running total of attempts. Recorded as a set for a reason: someone who forgot their VPN was on and reconnected six times has done one thing wrong, while someone working through six different exit nodes is doing something else entirely, and a counter cannot tell those apart.
---@realm server
---@param client Player
function anticheat:ScreenAddress(client)
    if ( self:IsExempt(client) ) then return end

    local steamID64 = client:SteamID64()
    local ip = marauth.ban:NormalizeIP(client:IPAddress())

    self:CheckAddress(ip, function(verdict)
        if ( !self.bReady ) then return end

        self:RecordAddress(steamID64, ip, verdict.asn)

        if ( !self:IsProxyHit(verdict) ) then return end

        local target = player.GetBySteamID64(steamID64)
        if ( IsValid(target) and self:IsExempt(target) ) then return end

        local account = self:GetAccount(steamID64)
        account.vpnAddresses[ip] = os.time()
        self:SaveAccount(steamID64)

        local strikes = table.Count(account.vpnAddresses)
        local limit = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_VPN_STRIKES) or 3)

        local evidence = {
            ip       = ip,
            provider = verdict.provider,
            type     = verdict.type,
            asn      = verdict.asn,
            country  = verdict.country,
            risk     = verdict.risk,
            strikes  = strikes,
        }

        if ( strikes < limit ) then
            self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_VPN, "Connected through " .. ( verdict.provider != "" and verdict.provider or "a proxy" ) .. " (" .. strikes .. "/" .. limit .. ")", evidence)
            return
        end

        evidence.source = MARAUTH_ANTICHEAT_SOURCE_VPN
        self:Flag(steamID64, MARAUTH_ANTICHEAT_FLAG_EVASION, "Connected from " .. strikes .. " different proxies", evidence)
    end)
end

--- Records that an account was seen on an address, so accounts sharing one can be surfaced later.
---
--- Update-then-insert for the same reason the device edges use it: the update moves an existing pair and the insert only fires for a new one.
---@realm server
---@param steamID64 string
---@param ip? string
---@param asn? string
function anticheat:RecordAddress(steamID64, ip, asn)
    if ( !ip or self:IsLocalAddress(ip) ) then return end

    local tableName = marauth.database:Table("anticheat_ip_seen")
    local now = os.time()

    local update = marauth.mysql:Update(tableName)
    update:Update("lastSeen", now)
    update:Update("asn", isstring(asn) and asn or "")
    update:Where("steamID64", steamID64)
    update:Where("ip", ip)
    update:Execute()

    local insert = marauth.mysql:InsertIgnore(tableName)
    insert:Insert("steamID64", steamID64)
    insert:Insert("ip", ip)
    insert:Insert("asn", isstring(asn) and asn or "")
    insert:Insert("firstSeen", now)
    insert:Insert("lastSeen", now)
    insert:Execute()
end
