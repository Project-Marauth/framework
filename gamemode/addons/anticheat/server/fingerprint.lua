--- Installation matching: storing the traits a client reports, and estimating how likely it is that two sets of them come from the same installation.
---
--- The estimate is probabilistic record linkage as described by Fellegi and Sunter in "A Theory for Record Linkage" (1969), the method statistics offices use to decide whether two records describe the same person. Every trait has two probabilities: how often one installation still reports the same value later, and how often an unrelated installation reports that value by chance. The logarithm of their ratio is the evidence the trait contributes. The evidence is added to the prior odds, and the sum converts back into a probability.
---
--- A match also needs an anchor: at least one install time has to agree. Everything else a client reports is a preference or a common piece of hardware, and two strangers in the same country can share all of it.
---@realm server

local anticheat = marauth.anticheat

-- Most banned accounts one comparison is run against, because `WhereIn` writes one placeholder per account into a single statement.
local CANDIDATE_LIMIT = 500

-- Bounds that keep every configured probability strictly between impossible and certain, where the logarithms are defined.
local PROBABILITY_MIN = 0.000001
local PROBABILITY_MAX = 0.999999

--- Restricts a configured probability to the range the logarithms accept.
---@realm server
---@param value any
---@param fallback number Used when the configured value is not a number.
---@return number probability
local function toProbability(value, fallback)
    return math.min(PROBABILITY_MAX, math.max(PROBABILITY_MIN, tonumber(value) or fallback))
end

--- Reduces a reported trait table to the known traits with values that are safe to store. Client input, so neither the keys nor the values are trusted as sent.
---@realm server
---@param params any The raw table the client reported.
---@return table|nil clean The accepted traits, or nil when too few survived to be worth storing.
function anticheat:SanitizeParams(params)
    if ( !istable(params) ) then return nil end

    local clean = {}

    for _, param in ipairs(MARAUTH_ANTICHEAT_PARAMS) do
        if ( self:IsSafeValue(params[param]) ) then
            clean[param] = params[param]
        end
    end

    if ( table.Count(clean) < MARAUTH_ANTICHEAT_PARAM_MINIMUM ) then return nil end

    return clean
end

--- Counts how many installations report each trait, and how many report each value of it.
---@realm server
---@param installations table Every installation on record.
---@return table census Nested `[param] = { reported = number, values = { [value] = number } }`.
function anticheat:CountTraits(installations)
    local census = {}

    for _, installation in ipairs(installations) do
        for param, value in pairs(installation) do
            census[param] = census[param] or { reported = 0, values = {} }

            local count = census[param]
            count.reported = count.reported + 1
            count.values[value] = ( count.values[value] or 0 ) + 1
        end
    end

    return census
end

--- Estimates how often an unrelated installation reports a value, from the other installations on record.
---
--- The configured `commonness` counts as `MARAUTH_CONFIG_ANTICHEAT_TRAIT_SMOOTHING` imaginary observations, so a short ban list falls back on it instead of treating every value it has not seen as unique. The candidate being judged is left out, because its own value says nothing about strangers.
---
--- Traits marked `bAnchor` always use the configured value. The records are a ban list, so an install time that repeats in it is one person's earlier accounts, and learning from that would hide their next one.
---@realm server
---@param trait table The trait's entry in `MARAUTH_CONFIG_ANTICHEAT_TRAITS`.
---@param count table The trait's entry in the census, which includes the candidate.
---@param value string The value being judged.
---@param recorded string The value the candidate reported.
---@return number probability
local function chanceOfCoincidence(trait, count, value, recorded)
    if ( trait.bAnchor ) then return toProbability(trait.commonness, 0.5) end

    local smoothing = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_TRAIT_SMOOTHING) or 50)
    local same = ( count.values[value] or 0 ) - ( value == recorded and 1 or 0 )

    return toProbability(( same + smoothing * toProbability(trait.commonness, 0.5) ) / ( count.reported - 1 + smoothing ), 0.5)
end

--- Estimates the probability that two trait sets come from the same installation.
---
--- Traits sharing a `group` are read as one piece of evidence, the most favourable of them. The install times are written by a single download, so counting each of them separately would count the same fact three times.
---@realm server
---@param subject table The traits being judged.
---@param candidate table The stored traits they are compared against.
---@param census table What `CountTraits` returned for every installation on record, the candidate included.
---@return number confidence 0-100.
---@return boolean bAnchored Whether an install time agreed.
function anticheat:CompareInstallations(subject, candidate, census)
    local evidence = {}
    local bAnchored = false

    for param, trait in pairs(MARAUTH_CONFIG_ANTICHEAT_TRAITS) do
        local value = subject[param]
        local recorded = candidate[param]

        if ( value != nil and recorded != nil ) then
            local stability = toProbability(trait.stability, 0.5)
            local coincidence = chanceOfCoincidence(trait, census[param], value, recorded)
            local bAgrees = value == recorded
            local support = bAgrees and math.log(stability / coincidence) or math.log(( 1 - stability ) / ( 1 - coincidence ))
            local group = trait.group or param

            evidence[group] = math.max(evidence[group] or support, support)
            bAnchored = bAnchored or ( bAgrees and trait.bAnchor == true )
        end
    end

    local prior = toProbability(MARAUTH_CONFIG_ANTICHEAT_MATCH_PRIOR, 0.001)
    local logOdds = math.log(prior / ( 1 - prior ))

    for _, support in pairs(evidence) do
        logOdds = logOdds + support
    end

    return math.floor(100 / ( 1 + math.exp(-logOdds) )), bAnchored
end

--- Stores the traits an account reported, replacing whatever was there.
---@realm server
---@param steamID64 string
---@param params table Already sanitised.
function anticheat:StoreFingerprint(steamID64, params)
    local tableName = marauth.database:Table("anticheat_fingerprint")
    local payload = util.TableToJSON(params)
    local now = os.time()

    local update = marauth.mysql:Update(tableName)
    update:Update("params", payload)
    update:Update("updatedAt", now)
    update:Where("steamID64", steamID64)
    update:Execute()

    local insert = marauth.mysql:InsertIgnore(tableName)
    insert:Insert("steamID64", steamID64)
    insert:Insert("params", payload)
    insert:Insert("updatedAt", now)
    insert:Execute()
end

--- Lists the accounts under a live account ban, other than the one being judged, up to `CANDIDATE_LIMIT`. Going over the limit is logged, because a shortened comparison is not the same as a clean one.
---@realm server
---@param steamID64 string The account being judged.
---@return table accounts Array of SteamID64s.
local function getBannedAccounts(steamID64)
    local known = {}
    local accounts = {}

    for _, ban in pairs(marauth.ban.byKind[MARAUTH_BAN_KIND_STEAMID] or {}) do
        local account = ban.steamID64

        if ( account != "" and account != steamID64 and !known[account] ) then
            known[account] = true
            accounts[#accounts + 1] = account
        end
    end

    if ( #accounts <= CANDIDATE_LIMIT ) then return accounts end

    marauth.util:PrintWarning("[anticheat] " .. #accounts .. " banned accounts on record; comparing against " .. CANDIDATE_LIMIT .. " of them only.")

    return { unpack(accounts, 1, CANDIDATE_LIMIT) }
end

--- Finds banned accounts whose stored installation is probably this one.
---
--- Only banned accounts are compared against. The rule is about ban evasion, not about everybody who ever shared a computer.
---@realm server
---@param steamID64 string The account being judged.
---@param params table Their sanitised traits.
---@param callback fun(matches: table) Receives `{ steamID64 = ..., similarity = ... }` records, most likely first.
function anticheat:FindSimilarBanned(steamID64, params, callback)
    local accounts = getBannedAccounts(steamID64)
    if ( #accounts == 0 ) then return callback({}) end

    local query = marauth.mysql:Select(marauth.database:Table("anticheat_fingerprint"))
    query:WhereIn("steamID64", accounts)

    query:Callback(function(rows, status)
        if ( status == false or !istable(rows) ) then return callback({}) end

        local installations = {}
        local owners = {}

        for _, row in ipairs(rows) do
            local installation = marauth.util:DecodeJSON(row.params, {})

            if ( istable(installation) ) then
                installations[#installations + 1] = installation
                owners[installation] = row.steamID64
            end
        end

        local census = self:CountTraits(installations)
        local required = tonumber(MARAUTH_CONFIG_ANTICHEAT_MATCH_CONFIDENCE) or 95
        local matches = {}

        for _, installation in ipairs(installations) do
            local confidence, bAnchored = self:CompareInstallations(params, installation, census)

            if ( bAnchored and confidence >= required ) then
                matches[#matches + 1] = { steamID64 = owners[installation], similarity = confidence }
            end
        end

        table.SortByMember(matches, "similarity")
        callback(matches)
    end)

    query:Execute()
end
