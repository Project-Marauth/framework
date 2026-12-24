---@class marauth.voice
--- Server-side voice authority: the voice-mode mutators (the only place `marauth.voicemode` is written) and voice bridges. A bridge is an explicit "these two players can always hear each other" link that overrides the normal range/occlusion audibility rules, used by systems like the phone that route voice between distant players. Bridged pairs are made audible but non-positional (b3D = false) so the stream plays as a flat in-ear feed rather than from the far player's world position; bystanders standing near either player still hear that player's side through the normal proximity path, which is untouched.
marauth.voice = marauth.voice or {}
marauth.voice.bridges = marauth.voice.bridges or {}
marauth.voice.directedBridges = marauth.voice.directedBridges or {}

--- Who each listener hears over a bridge, keyed by the listener's id and then the talker's. Derived from `bridges` and `directedBridges` by `RebuildRoutes`; the audibility test reads this, because it is asked about every listener of every talker and cannot afford to build a key per pair.
---@type table<string, table<string, boolean>>
marauth.voice.routes = marauth.voice.routes or {}

-- Set whenever a bridge is opened or closed, and on load so a Lua refresh rebuilds the lookup from the claims it kept.
marauth.voice.bRoutesDirty = true

--- Splits a bridge key back into the two ids it was built from.
---@param key string A `first:second` bridge key.
---@return string|nil first
---@return string|nil second
local function splitBridgeKey(key)
    local separator = string.find(key, ":", 1, true)
    if ( !separator ) then return nil end

    return string.sub(key, 1, separator - 1), string.sub(key, separator + 1)
end

--- Returns the id a bridge keys a player by: the SteamID64, or the entity index for a player that has none.
---@param ply Player
---@return string id
local function bridgePlayerID(ply)
    return ply:SteamID64() or tostring(ply:EntIndex())
end

--- Builds the one-way key a directed bridge stores a listener/talker pair under.
---@param listener Player
---@param talker Player
---@return string key
local function directedKey(listener, talker)
    return bridgePlayerID(listener) .. ":" .. bridgePlayerID(talker)
end

--- Whether a bridge key names the given id as either of its two halves.
---@param key string A `first:second` bridge key.
---@param id string The SteamID64 or entity-index id to look for.
---@return boolean bHolds
local function bridgeKeyHoldsID(key, id)
    local first, second = splitBridgeKey(key)

    return first == id or second == id
end

--- Records that one id hears another over a bridge.
---@param routes table The lookup being built.
---@param listenerID string
---@param talkerID string
local function addRoute(routes, listenerID, talkerID)
    local talkers = routes[listenerID]

    if ( !talkers ) then
        talkers = {}
        routes[listenerID] = talkers
    end

    talkers[talkerID] = true
end

--- Rebuilds the listener-to-talker lookup from the bridge claims. Runs at most once per audibility refresh, however many bridges changed since the last one.
---@realm server
function marauth.voice:RebuildRoutes()
    local routes = {}

    for key, owners in pairs(self.bridges) do
        local first, second = splitBridgeKey(key)

        if ( first and ( owners == true or ( istable(owners) and next(owners) != nil ) ) ) then
            addRoute(routes, first, second)
            addRoute(routes, second, first)
        end
    end

    for key in pairs(self.directedBridges) do
        local listenerID, talkerID = splitBridgeKey(key)

        if ( listenerID ) then
            addRoute(routes, listenerID, talkerID)
        end
    end

    self.routes = routes
    self.bRoutesDirty = false
end

--- Whether a bridge of either kind carries a talker's voice to a listener, by the ids `CanHear` already holds for the pair.
---@realm server
---@param listenerID string The listener's SteamID64.
---@param talkerID string The talker's SteamID64.
---@return boolean bRouted
function marauth.voice:IsRouted(listenerID, talkerID)
    if ( self.bRoutesDirty ) then self:RebuildRoutes() end

    local talkers = self.routes[listenerID]

    return talkers != nil and talkers[talkerID] == true
end

--- Opens an owner-scoped one-way voice route without granting the talker a return path.
---@param listener Player
---@param talker Player
---@param owner string
function marauth.voice:AddDirectedBridge(listener, talker, owner)
    if ( !IsValid(listener) or !IsValid(talker) or listener == talker or !isstring(owner) ) then return end

    local key = directedKey(listener, talker)
    self.directedBridges[key] = self.directedBridges[key] or {}
    self.directedBridges[key][owner] = true
    self.bRoutesDirty = true
end

--- Removes only the named system's one-way route.
function marauth.voice:RemoveDirectedBridge(listener, talker, owner)
    if ( !IsValid(listener) or !IsValid(talker) or !isstring(owner) ) then return end

    local key = directedKey(listener, talker)
    local owners = self.directedBridges[key]
    if ( !owners ) then return end

    owners[owner] = nil
    if ( next(owners) == nil ) then self.directedBridges[key] = nil end

    self.bRoutesDirty = true
end

--- Tests a directed listener/talker route; unrelated two-way bridges remain independent.
---@return boolean
function marauth.voice:IsDirectedBridged(listener, talker)
    if ( !IsValid(listener) or !IsValid(talker) or listener == talker ) then return false end

    return self.directedBridges[directedKey(listener, talker)] != nil
end

--- Puts a player on a voice mode, replicating it and firing `PlayerVoiceModeChanged`. Unregistered modes are rejected and re-applying the mode a player is already on is a no-op, so listeners only ever see real transitions.
---@realm server
---@param client Player The player to move.
---@param mode number One of the `MARAUTH_VOICE_MODE_*` constants.
---@return boolean bChanged Whether the player's mode actually changed.
function marauth.voice:SetMode(client, mode)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    mode = self:ValidateMode(mode)
    if ( mode == nil ) then return false end
    if ( self:GetMode(client) == mode ) then return false end

    client:SetSyncVar("marauth.voicemode", mode)
    hook.Run("PlayerVoiceModeChanged", client, mode)

    return true
end

--- Advances a player one step through the voice-mode cycle (whisper to speak to yell and back around).
---@realm server
---@param client Player The player to advance.
---@return number mode The mode the player is now on.
function marauth.voice:CycleMode(client)
    local nextMode = self:GetNextMode(self:GetMode(client))
    self:SetMode(client, nextMode)

    return nextMode
end

-- Seed the voice mode on connect so every listener reads an explicit value rather than leaning on the `GetMode` fallback.
hook.Add("PlayerInitialSpawn", "marauth.voice.modeInit", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( marauth.voice:ValidateMode(client:GetSyncVar("marauth.voicemode")) ) then return end

    client:SetSyncVar("marauth.voicemode", MARAUTH_VOICE_MODE_SPEAK)
end)

-- Owner recorded for callers that don't name one, so the single-system callers that predate ownership keep working unchanged.
local DEFAULT_BRIDGE_OWNER = "default"

-- Builds the order-independent key for a listener/talker pair so AddBridge(a, b) and IsBridged(b, a) resolve to the same entry.
local function bridgeKey(a, b)
    local idA = bridgePlayerID(a)
    local idB = bridgePlayerID(b)

    if ( idA < idB ) then return idA .. ":" .. idB end

    return idB .. ":" .. idA
end

--- Opens a voice bridge between two players on behalf of `owner`. Claims are tracked per owner so two systems can hold the same pair open at once (a phone call between two people who are also on the same radio net) and neither one hanging up closes the other's link. Idempotent per owner.
---@realm server
---@param a Player One participant.
---@param b Player The other participant.
---@param owner? string Identifier of the system claiming the bridge; defaults to `"default"`.
function marauth.voice:AddBridge(a, b, owner)
    if ( !IsValid(a) or !IsValid(b) or a == b ) then return end

    local key = bridgeKey(a, b)
    local owners = self.bridges[key]
    if ( !istable(owners) ) then
        owners = {}
        self.bridges[key] = owners
    end

    owners[owner or DEFAULT_BRIDGE_OWNER] = true
    self.bRoutesDirty = true
end

--- Drops one owner's claim on a bridge. The bridge itself only closes once no owner is left holding it.
---@realm server
---@param a Player One participant.
---@param b Player The other participant.
---@param owner? string Identifier of the system releasing its claim; defaults to `"default"`.
function marauth.voice:RemoveBridge(a, b, owner)
    if ( !IsValid(a) or !IsValid(b) ) then return end

    local key = bridgeKey(a, b)
    local owners = self.bridges[key]

    self.bRoutesDirty = true

    if ( !istable(owners) ) then
        self.bridges[key] = nil
        return
    end

    owners[owner or DEFAULT_BRIDGE_OWNER] = nil

    if ( next(owners) == nil ) then
        self.bridges[key] = nil
    end
end

--- Returns whether any owner is holding a bridge open between the two players.
---@realm server
---@param a Player One participant.
---@param b Player The other participant.
---@return boolean bBridged Whether the pair is bridged.
function marauth.voice:IsBridged(a, b)
    if ( !IsValid(a) or !IsValid(b) or a == b ) then return false end

    local owners = self.bridges[bridgeKey(a, b)]
    if ( !istable(owners) ) then return owners == true end

    return next(owners) != nil
end

-- Drops every bridge that referenced a leaving player so stale SteamID keys can't linger.
hook.Add("PlayerDisconnected", "marauth.voice.bridgeCleanup", function(client)
    if ( !IsValid(client) ) then return end

    local id = bridgePlayerID(client)

    for key in pairs(marauth.voice.bridges) do
        if ( bridgeKeyHoldsID(key, id) ) then
            marauth.voice.bridges[key] = nil
        end
    end

    for key in pairs(marauth.voice.directedBridges) do
        if ( bridgeKeyHoldsID(key, id) ) then marauth.voice.directedBridges[key] = nil end
    end

    marauth.voice.bRoutesDirty = true
end)
