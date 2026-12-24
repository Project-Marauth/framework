--- Every knob the anti-cheat has, and both of its API keys.
---
--- Server realm on purpose, and not in `services/config/sh_config.lua` with the rest of the framework's configuration: that file is `AddCSLuaFile`'d, so everything in it is shipped to every client. An `sv_` file is only ever `include`d on the server. The keys are the obvious reason, but the thresholds matter just as much - a similarity cutoff or a strike count in a shared file tells the people being detected exactly where the line is and how far under it to stay.
---@realm server

-- ---------------------------------------------------------------------------
-- Master switches
-- ---------------------------------------------------------------------------
-- Seed for the enforcement switch. Only the seed: once an admin flips it with `actoggle` the live state lives in the addon's JSON state file and this constant is ignored. Off by default so a fresh install observes for a while before it starts removing anyone.
MARAUTH_CONFIG_ANTICHEAT_ENFORCE = false

-- What each kind of detection does once enforcement is on. Nothing here happens at all while `_ENFORCE` is off, which is the state a fresh install starts in.
-- A proxy is a kick rather than a ban because it is usually a toggle somebody forgot, and reconnecting without it costs them nothing. Repeated use is a different matter: enough distinct proxies and the detector raises `evasion` instead, which does ban.
-- The alt rule additionally understands `evasion` as a setting of its own, where it fires only when the account it was linked to is under a live ban. That is the safer of the two and worth considering: a machine shared with somebody in good standing is a household far more often than it is an alt, and the difference between these two values is the difference between catching evasion and banning somebody's brother.
-- The last four are deliberately left at `flag`. Each of them can be produced by an ordinary player having an ordinary problem - a disk cleaner, a slow-loading client, a private Steam profile - and none is worth acting on without a person reading it first.
MARAUTH_CONFIG_ANTICHEAT_ACTIONS = {
    ["vpn"]         = MARAUTH_ANTICHEAT_ACTION_KICK,
    ["alt"]         = MARAUTH_ANTICHEAT_ACTION_BAN,
    ["evasion"]     = MARAUTH_ANTICHEAT_ACTION_BAN,
    ["familyshare"] = MARAUTH_ANTICHEAT_ACTION_BAN,
    ["wipe"]        = MARAUTH_ANTICHEAT_ACTION_FLAG,
    ["silent"]      = MARAUTH_ANTICHEAT_ACTION_FLAG,
    ["forged"]      = MARAUTH_ANTICHEAT_ACTION_FLAG,
    ["profile"]     = MARAUTH_ANTICHEAT_ACTION_FLAG,
}

-- Most automatic bans this addon may issue inside `_AUTOBAN_WINDOW` seconds before it stops trusting itself, disables enforcement and says so loudly. Anything that can ban without a human in the loop needs a limit that trips before the damage does, and a rule that has started firing on everyone will hit this within a minute.
MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_LIMIT = 5
MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_WINDOW = 600

-- Whether LAN and loopback addresses are exempt from everything. On by default: a development box running several clients at once shares one installation, one address and one identity file, which is precisely the signature an alt looks like.
MARAUTH_CONFIG_ANTICHEAT_LAN_EXEMPT = true

-- ---------------------------------------------------------------------------
-- Proxy detection (proxycheck.io)
-- ---------------------------------------------------------------------------
-- API key from https://proxycheck.io. Free tier answers 100 queries a day unkeyed and 1000 with a key. Leave blank to disable proxy detection entirely - with no key the checker fails open and nobody is ever actioned for it.
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY = ""

MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_URL = "https://proxycheck.io/v2/"

-- Seconds before a lookup is abandoned. `HTTP` defaults to 60, which would leave a request outstanding long after the player it was about has left.
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TIMEOUT = 8

-- How long a verdict is trusted, in seconds. Kept in hours rather than weeks because residential addresses get recycled into VPN exit pools and back out again, and a stale verdict either lets a proxy through or holds a real player's address against them.
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TTL = 21600

-- How long a failed lookup is remembered before it will be retried, so an API having a bad day is not asked again on every reconnect.
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_ERROR_TTL = 900

-- Most lookups allowed in flight at once. A restart with forty reconnects would otherwise open forty sockets in the same tick.
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_CONCURRENCY = 4

-- Risk score at or above which an address counts as a hit even when the provider did not call it a proxy outright. 0 disables the score check and leaves only the explicit proxy verdict.
MARAUTH_CONFIG_ANTICHEAT_RISK_THRESHOLD = 0

-- Autonomous systems that are never treated as proxies, by ASN. For the carriers whose whole customer base would otherwise be flagged, and for a hosting range you knowingly run something from.
MARAUTH_CONFIG_ANTICHEAT_ASN_ALLOW = {}

-- Country codes whose players are never treated as proxies. For a community where a region routinely connects through a VPN for latency or censorship reasons.
MARAUTH_CONFIG_ANTICHEAT_COUNTRY_ALLOW = {}

-- Distinct proxy addresses one account may be seen on before the repeated use is treated as deliberate evasion rather than a forgotten toggle. Counted as a set of addresses, not as a number of attempts, so reconnecting from the same exit ten times still counts once.
MARAUTH_CONFIG_ANTICHEAT_VPN_STRIKES = 3

-- ---------------------------------------------------------------------------
-- Identity
-- ---------------------------------------------------------------------------
-- Seconds after a player's first spawn before their client is asked to identify itself, giving their Lua time to finish loading its receiver.
MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_DELAY = 8

-- Seconds to wait for that reply before the silence is itself recorded. A client that never answers is running something that stripped the receiver, or is simply still loading - which is why the default action for it is to flag rather than to remove.
MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_TIMEOUT = 45

-- Distinct accounts one machine may carry before it stops being treated as identifying at all. A family PC, a shared flat or an internet cafe legitimately sees several accounts, and without this the first one to be banned takes the rest with it.
MARAUTH_CONFIG_ANTICHEAT_SHARED_MACHINE_THRESHOLD = 4

-- How sure the comparison has to be, in percent, before two installations are called the same one. Higher is stricter. The result can ban, so lower this only with enforcement off and the flags being read.
MARAUTH_CONFIG_ANTICHEAT_MATCH_CONFIDENCE = 95

-- Chance that an arriving player uses the same installation as any one particular banned account, before a single trait is looked at. Lower is stricter.
MARAUTH_CONFIG_ANTICHEAT_MATCH_PRIOR = 0.001

-- How many recorded installations the `commonness` values below are worth. With fewer banned accounts than this on record the configured values dominate, with more the recorded ones do. The `bAnchor` traits always use their configured value.
MARAUTH_CONFIG_ANTICHEAT_TRAIT_SMOOTHING = 50

-- What each reported trait says about an installation. These are estimates, not measurements, so adjust them to the players you see.
-- `stability` is the chance that the same installation still reports the same value later. `commonness` is the chance that a stranger reports the same value. Both are between 0 and 1, and a trait proves more the further apart they are.
-- Traits with the same `group` count once. `bAnchor` marks the traits of which at least one has to agree before anything is called a match.
MARAUTH_CONFIG_ANTICHEAT_TRAITS = {
    ["installMap"]      = { stability = 0.85, commonness = 0.00001, group = "install", bAnchor = true },
    ["installFont"]     = { stability = 0.85, commonness = 0.00001, group = "install", bAnchor = true },
    ["installPlatform"] = { stability = 0.75, commonness = 0.00001, group = "install", bAnchor = true },
    ["platform"]        = { stability = 0.98, commonness = 0.80 },
    ["display"]         = { stability = 0.85, commonness = 0.40 },
    ["timezone"]        = { stability = 0.95, commonness = 0.30 },
    ["language"]        = { stability = 0.95, commonness = 0.45 },
    ["sensitivity"]     = { stability = 0.75, commonness = 0.15 },
}

-- ---------------------------------------------------------------------------
-- Steam profile risk
-- ---------------------------------------------------------------------------
-- Steam Web API key from https://steamcommunity.com/dev/apikey. Leave blank to disable the profile score; nothing else is affected.
-- This is the only detector that needs nothing at all from the client, so it is the one a modified client cannot lie to.
MARAUTH_CONFIG_ANTICHEAT_STEAM_API_KEY = ""

-- Score at which the profile signals together are worth raising a flag over. No single one below is evidence of anything - plenty of ordinary players have a private profile, and plenty of new accounts are exactly what they look like.
MARAUTH_CONFIG_ANTICHEAT_PROFILE_THRESHOLD = 55

-- What each profile signal is worth.
MARAUTH_CONFIG_ANTICHEAT_PROFILE_SCORES = {
    ["private"]      = 20,
    ["fresh"]        = 30,
    ["nogames"]      = 15,
    ["vac"]          = 15,
    ["vac_recent"]   = 30,
    ["community"]    = 15,
    ["gamebanned"]   = 20,
    ["familyshared"] = 10,
}

-- How new a Steam account has to be, in days, to count as freshly created.
MARAUTH_CONFIG_ANTICHEAT_PROFILE_FRESH_DAYS = 14

-- How recent a VAC ban has to be, in days, to score as recent rather than historical.
MARAUTH_CONFIG_ANTICHEAT_PROFILE_VAC_RECENT_DAYS = 180

-- ---------------------------------------------------------------------------
-- Copy
-- ---------------------------------------------------------------------------
-- What a removed player is told. Kept server-side with everything else rather than in the shared config, so the wording cannot be read out of a client's files and matched against.
MARAUTH_CONFIG_ANTICHEAT_MESSAGES = {
    ["vpn"]         = "anticheat.kick.vpn",
    ["alt"]         = "anticheat.kick.alt",
    ["evasion"]     = "anticheat.kick.evasion",
    ["familyshare"] = "anticheat.kick.familyshare",
    ["wipe"]        = "anticheat.kick.wipe",
    ["silent"]      = "anticheat.kick.silent",
    ["forged"]      = "anticheat.kick.forged",
    ["profile"]     = "anticheat.kick.profile",
}
