--- The client half of identification: keeping the device cookie the server issued, and reporting the traits that describe this installation.
---
--- The cookie is kept in three places that restore one another, so removing it means finding all three rather than deleting a file. Two are files under different names, and the third is a Steam cookie, which lives in `cl.db` and survives deleting the entire `data` folder.
---
--- None of this is trusted, and it is not meant to be. A modified client can strip this file and report nothing at all. What the redundancy buys is the ordinary case: somebody clearing a folder because a forum post told them to. The signals that actually hold up under a hostile client are the ones the server gathers by itself, and a client that answers nothing is conspicuous in its own right.
---@realm client

local anticheat = marauth.anticheat

-- Deliberately mundane names. Nothing here is secret - anyone reading this file knows all three - but a file called `anticheat_id` invites deletion from people who would never think twice about `client_state`.
local PRIMARY_PATH = marauth.util:BuildDataPath("client_state", { scope = "global" })
local BACKUP_PATH = marauth.util:BuildDataPath("ui_layout", { scope = "global" })
local COOKIE_KEY = "marauth_client_revision"

-- The key each store keeps the value under, alongside enough ordinary-looking company that the file reads as what its name claims.
local PRIMARY_KEY = "session"
local BACKUP_KEY = "revision"

--- Reads the cookie out of every store and returns the first one that looks like a cookie at all.
---
--- Ordering is not preference so much as durability: the Steam cookie is last because it is the one likeliest to survive, so if the two files disagree with it the files are the ones that were tampered with.
---@realm client
---@return string|nil cookie
local function readStores()
    local primary = marauth.util:ReadJSON(PRIMARY_PATH)
    if ( istable(primary) and anticheat:ParseCookie(primary[PRIMARY_KEY]) ) then return primary[PRIMARY_KEY] end

    local backup = marauth.util:ReadJSON(BACKUP_PATH)
    if ( istable(backup) and anticheat:ParseCookie(backup[BACKUP_KEY]) ) then return backup[BACKUP_KEY] end

    local stored = cookie.GetString(COOKIE_KEY, "")
    if ( anticheat:ParseCookie(stored) ) then return stored end

    return nil
end

--- Writes the cookie into all three stores, so a value recovered from any one of them repairs the other two.
---@realm client
---@param value string
local function writeStores(value)
    marauth.util:WriteJSON(PRIMARY_PATH, {
        [PRIMARY_KEY] = value,
        updated       = os.time(),
        build         = VERSION,
    })

    marauth.util:WriteJSON(BACKUP_PATH, {
        [BACKUP_KEY] = value,
        scale        = ScrW() .. "x" .. ScrH(),
    })

    cookie.Set(COOKIE_KEY, value)
end

--- Reads when a file of the game installation was written. A missing file reports 0, which has to be left out: every client missing it would otherwise agree with every other.
---@realm client
---@param path string
---@param searchPath string
---@return string|nil time
local function getInstallTime(path, searchPath)
    local time = file.Time(path, searchPath) or 0
    if ( time <= 0 ) then return nil end

    return tostring(time)
end

--- Works out the computer's timezone as minutes from UTC. `os.date` reports UTC without daylight saving, so the result is the same in summer and winter.
---@realm client
---@return string minutes
local function getTimezone()
    local now = os.time()

    return tostring(math.Round(( now - os.time(os.date("!*t", now)) ) / 60))
end

--- Collects the traits that describe this installation: when it was downloaded, what it runs on, and the settings it keeps for every account that uses it.
---@realm client
---@return table params
local function collectTraits()
    local language = GetConVar("gmod_language")
    local sensitivity = GetConVar("sensitivity")

    return {
        installMap      = getInstallTime("maps/gm_construct.bsp", "MOD"),
        installFont     = getInstallTime("resource/fonts/csd.ttf", "MOD"),
        installPlatform = getInstallTime("platform/platform_misc_dir.vpk", "BASE_PATH"),
        platform        = string.lower(jit.os .. "-" .. jit.arch),
        display         = ScrW() .. "x" .. ScrH(),
        timezone        = getTimezone(),
        language        = language and language:GetString() or nil,
        sensitivity     = sensitivity and tostring(math.Round(sensitivity:GetFloat(), 2)) or nil,
    }
end

--- Answers the server's identity request with whatever cookie survives locally and the traits describing this machine.
---@realm client
function anticheat:Identify()
    local stored = readStores()
    if ( stored ) then
        writeStores(stored)
    end

    local params = collectTraits()

    net.Start("marauth.anticheat.identity")
        net.WriteString(stored or "")
        net.WriteTable(params)
    net.SendToServer()
end

net.Receive("marauth.anticheat.identify", function()
    anticheat:Identify()
end)

net.Receive("marauth.anticheat.mint", function()
    local value = net.ReadString()
    if ( !anticheat:ParseCookie(value) ) then return end

    writeStores(value)
end)
