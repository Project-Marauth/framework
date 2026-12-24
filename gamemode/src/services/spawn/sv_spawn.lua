---@class marauth.spawn
---@field pending table<string, table> Open spawn selections keyed by player SteamID64.
---@field lastPick table<string, Vector> Positions committed by a pick but not yet consumed by an engine spawn, keyed by SteamID64.
---@field loadOptions table<string, table[]> One-off options for a load still being placed, keyed by SteamID64.

marauth.spawn.pending = marauth.spawn.pending or {}
marauth.spawn.lastPick = marauth.spawn.lastPick or {}
marauth.spawn.loadOptions = marauth.spawn.loadOptions or {}
marauth.spawn.skipNextOffer = marauth.spawn.skipNextOffer or {}
marauth.spawn.frozen = marauth.spawn.frozen or {}

-- Standing player hull, used to test whether a candidate spawn point already has somebody in it.
local HULL_MINS = Vector(-16, -16, 0)
local HULL_MAXS = Vector(16, 16, 72)

--- Returns a shuffled copy of `list`. Fisher-Yates, so every permutation is equally likely.
---@realm server
---@param list table Array to copy and shuffle.
---@return table shuffled A new array holding the same values in random order.
local function shuffledCopy(list)
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end

    for i = #copy, 2, -1 do
        local j = math.random(1, i)
        copy[i], copy[j] = copy[j], copy[i]
    end

    return copy
end

--- Returns a copy of a random point from a load option.
---@realm server
---@param option table Load option holding a non-empty `points` array.
---@return Vector position
local function pickOptionPoint(option)
    return Vector(option.points[math.random(1, #option.points)])
end

--- True when a player-sized hull at `position` is clear of other players. Only players are considered blockers: the schema's authored points are known-good geometry, so a world hit means the point itself is bad data rather than something to route around.
---@realm server
---@param position Vector Candidate position.
---@param client Player Player being placed, excluded from the trace.
---@return boolean bClear True when nothing is standing there.
local function isPointClear(position, client)
    local trace = util.TraceHull({
        start = position,
        endpos = position,
        mins = HULL_MINS,
        maxs = HULL_MAXS,
        filter = client,
        mask = MASK_PLAYERSOLID
    })

    return !trace.Hit
end

--- Nudges a spawn position off anybody already standing on it by retrying the other points in the same zone in shuffled order. Retrying known-good authored points beats probing offsets around a blocked one, which is how players end up inside walls. Falls back to the original position when the whole zone is occupied, which is a content problem worth surfacing rather than papering over.
---@realm server
---@param position Vector Candidate position.
---@param client Player Player being placed.
---@param character? table Character whose zone supplies the retry candidates.
---@param label? string Zone the candidate came from.
---@param candidates? Vector[] Retry candidates for a position that does not come from a role zone, such as a load option.
---@return Vector position A clear position, or the original when every candidate is blocked.
function marauth.spawn:FindClearPoint(position, client, character, label, candidates)
    if ( !isvector(position) or !IsValid(client) ) then return position end
    if ( isPointClear(position, client) ) then return position end

    local zones = self:GetCharacterZones(character)
    local points = candidates or zones and isstring(label) and zones[label] or nil

    if ( istable(points) ) then
        local shuffled = shuffledCopy(points)
        for i = 1, #shuffled do
            if ( isPointClear(shuffled[i], client) ) then
                return Vector(shuffled[i])
            end
        end
    end

    marauth.util:PrintWarning("Every spawn point in zone '" .. tostring(label) .. "' is occupied; placing " .. client:Nick() .. " on top of another player.")

    return position
end

--- Freezes or releases a player for the picker, remembering that the freeze is ours. Bookkeeping rather than a bare `Player:Freeze` because a frozen player who never got released is the single worst outcome this service can produce: they cannot move, cannot re-open the menu, and cannot do anything about it. The sweep in `SweepExpired` reads this back and releases anybody left frozen with no selection open.
---@realm server
---@param client Player Player to freeze or release.
---@param bFreeze boolean True to freeze, false to release.
function marauth.spawn:SetFrozen(client, bFreeze)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end

    client:Freeze(bFreeze)
    self.frozen[client:SteamID64()] = bFreeze or nil
end

--- True when the player has a spawn selection open.
---@realm server
---@param client Player Player to test.
---@return boolean bPending
function marauth.spawn:IsPending(client)
    if ( !IsValid(client) ) then return false end

    return self.pending[client:SteamID64()] != nil
end

--- Returns the player's open selection, or nil.
---@realm server
---@param client Player Player to look up.
---@return table|nil session
function marauth.spawn:GetSession(client)
    if ( !IsValid(client) ) then return nil end

    return self.pending[client:SteamID64()]
end

--- Collects the one-off options a character is offered on top of its role's zones for this load, before `character.loaded` is sent. Only the server can resolve them, so just their count is stamped on the character: that field travels in the `character.loaded` payload and lets the client's fade prediction reach the same answer as `OfferOnLoad`. Each option is `{ label, subtext, points }`, appended by `CollectLoadSpawnOptions` listeners. `OfferOnLeave` collects them the same way for a player returning to the default role.
---@realm server
---@param client Player Player the character is loading on.
---@param character table Character being loaded.
function marauth.spawn:PrepareLoadOptions(client, character)
    local options = {}

    if ( !client:IsBot() ) then
        hook.Run("CollectLoadSpawnOptions", client, character, options)
    end

    self.loadOptions[client:SteamID64()] = options[1] != nil and options or nil
    character.loadOptionCount = #options
end

--- Returns the player's load option with the given label, or nil.
---@realm server
---@param client Player Player to look up.
---@param label? string Option label.
---@return table|nil option
function marauth.spawn:GetLoadOption(client, label)
    local options = self.loadOptions[client:SteamID64()]
    if ( !options ) then return nil end

    for i = 1, #options do
        if ( options[i].label == label ) then
            return options[i]
        end
    end

    return nil
end

--- Builds the client payload for a selection, committing to exactly one point per row up front. The commit later honours the same point rather than rolling again, so the shot the player is shown while hovering a row is the ground they actually land on. That one point per row is the only spawn data that crosses the wire; the rest of each list stays server-side. Load options lead the list, ahead of the role's zones.
---@realm server
---@param character table Character whose zones are being offered.
---@param sequence number Session sequence the client echoes back on select.
---@param reason string One of the `MARAUTH_SPAWN_REASON_*` constants.
---@param options? table[] Load options to offer alongside the zones.
---@return table payload The `spawn.open` payload.
---@return string[] labels The label array stored on the session.
---@return table<string, Vector> points The chosen point per row, stored on the session.
function marauth.spawn:BuildPayload(character, sequence, reason, options)
    local labels = {}
    local zones = {}
    local points = {}

    for _, option in ipairs(options or {}) do
        local position = pickOptionPoint(option)

        labels[#labels + 1] = option.label
        points[option.label] = position

        zones[#zones + 1] = {
            label = option.label,
            subtext = option.subtext,
            count = #option.points,
            position = position
        }
    end

    local zoneLabels = self:GetZoneLabels(character)

    for i = 1, #zoneLabels do
        local label = zoneLabels[i]
        local position = self:PickPointInZone(character, label)

        labels[#labels + 1] = label
        points[label] = position

        zones[#zones + 1] = {
            label = label,
            count = self:GetZonePointCount(character, label),
            position = position
        }
    end

    return { sequence = sequence, reason = reason, zones = zones }, labels, points
end

--- Opens a spawn selection, replacing any selection already open for the player. Bumping the sequence invalidates a click already in flight against the previous opening. Locks the player down for the duration: frozen so they cannot walk away from the position they are about to be moved off, and made invulnerable by the `PlayerShouldTakeDamage` listener in `sv_hook.lua` so a picker opening over a firefight is not a free kill.
---@realm server
---@param client Player Player to offer the picker to.
---@param reason string One of the `MARAUTH_SPAWN_REASON_*` constants.
---@return boolean bOpened False when the player has nothing to choose from on this map.
function marauth.spawn:Open(client, reason)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    local steamID64 = client:SteamID64()
    local existing = self.pending[steamID64]
    local sequence = ( existing and existing.sequence or 0 ) + 1

    local payload, labels, points = self:BuildPayload(character, sequence, reason, self.loadOptions[steamID64])
    if ( labels[1] == nil ) then return false end

    self.pending[steamID64] = {
        sequence = sequence,
        reason = reason,
        labels = labels,
        points = points,
        expiresAt = CurTime() + MARAUTH_CONFIG_SPAWN_TIMEOUT
    }

    self:SetFrozen(client, true)

    net.Start("marauth.spawn.open")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnSpawnSelectionOpened", client, reason)

    return true
end

--- Re-sends the current selection to a client whose click was refused, so a rejected pick never leaves them staring at a dead menu. No-op when nothing is open.
---@realm server
---@param client Player Player to re-offer to.
function marauth.spawn:Resend(client)
    local session = self:GetSession(client)
    if ( !session ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local payload, labels, points = self:BuildPayload(character, session.sequence, session.reason, self.loadOptions[client:SteamID64()])
    session.labels = labels
    session.points = points

    net.Start("marauth.spawn.open")
        net.WriteTable(payload)
    net.Send(client)
end

--- Drops a player's selection and releases the lockdown without placing them anywhere. Idempotent, and unfreezes unconditionally so no path can leave a player stuck.
---@realm server
---@param client Player Player whose selection to drop.
function marauth.spawn:Cancel(client)
    if ( !IsValid(client) ) then return end

    self.pending[client:SteamID64()] = nil
    self.loadOptions[client:SteamID64()] = nil

    if ( client:IsPlayer() ) then
        self:SetFrozen(client, false)
    end
end

--- Places a player at a resolved spawn position and tears down their selection. Runs the occupancy nudge, releases the freeze and the damage block, and tells the client the teleport landed so it lifts its black on a confirmed position rather than a guess.
---@realm server
---@param client Player Player to place.
---@param position Vector World position to place them at.
---@param label? string Zone the position came from, forwarded to `OnPlayerSpawnSelected`.
function marauth.spawn:Commit(client, position, label)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end
    if ( !isvector(position) ) then return end

    local steamID64 = client:SteamID64()
    local option = self:GetLoadOption(client, label)

    self.pending[steamID64] = nil
    self.loadOptions[steamID64] = nil
    self:SetFrozen(client, false)

    position = self:FindClearPoint(position, client, client:GetCharacter(), label, option and option.points)

    if ( !client:Alive() ) then
        self.lastPick[steamID64] = position
        self.skipNextOffer[steamID64] = true
        client:Spawn()
        return
    end

    client:SetPos(position)
    client:SetLocalVelocity(vector_origin)
    client:SetEyeAngles(hook.Run("GetPlayerSpawnAngles", client, position, label) or Angle(0, client:EyeAngles().y, 0))

    net.Start("marauth.spawn.close")
        net.WriteVector(position)
    net.Send(client)

    hook.Run("OnPlayerSpawnSelected", client, position, label)
end

--- Commits a random point for a player who never chose one, and tells them it happened so a returning AFK player is not confused about where they are.
---@realm server
---@param client Player Player to place.
function marauth.spawn:AutoPick(client)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    local position, label = self:PickRandomPoint(character)

    if ( !position ) then
        local session = self:GetSession(client)

        label = session and session.labels[1]
        position = session and session.points[label]
    end

    if ( !position ) then
        self:Cancel(client)
        return
    end

    self:Commit(client, position, label)
    client:Notify("@spawn.chosen", MARAUTH_TYPE_NOTICE)
end

--- Auto-picks for every selection whose timeout has elapsed, drops entries whose player has gone, and releases anybody still frozen with no selection open. That last pass is the safety net: every teardown path calls `SetFrozen(client, false)` itself, but a player left frozen is unrecoverable by the player, so the invariant is re-asserted every tick of the sweep rather than trusted to hold.
---@realm server
function marauth.spawn:SweepExpired()
    local now = CurTime()

    for steamID64, session in pairs(self.pending) do
        local client = player.GetBySteamID64(steamID64)

        if ( !IsValid(client) ) then
            self.pending[steamID64] = nil
        elseif ( !istable(session) or now > session.expiresAt ) then
            self:AutoPick(client)
        end
    end

    for steamID64 in pairs(self.frozen) do
        if ( self.pending[steamID64] == nil ) then
            local client = player.GetBySteamID64(steamID64)

            if ( IsValid(client) ) then
                marauth.util:PrintWarning("Released " .. client:Nick() .. " from a spawn-selection freeze that outlived its selection.")
                self:SetFrozen(client, false)
            else
                self.frozen[steamID64] = nil
            end
        end
    end
end

--- Offers the picker the moment a character is embodied. Runs off `OnCharacterLoaded`, which `marauth.character:Load` fires after sending `character.loaded`, so the client has already begun holding its fade by the time this lands.
---@realm server
---@param client Player Player whose character loaded.
---@param character table The loaded character.
function marauth.spawn:OfferOnLoad(client, character)
    if ( !IsValid(client) or !client:IsPlayer() or client:IsBot() ) then return end
    if ( !istable(character) ) then return end

    local steamID64 = client:SteamID64()

    if ( hook.Run("PlayerShouldSelectSpawn", client, character, MARAUTH_SPAWN_REASON_LOAD) == false ) then
        self.loadOptions[steamID64] = nil
        return
    end

    if ( self:ShouldOfferPicker(character, nil, self:GetLoadOptionCount(character)) ) then
        self:Open(client, MARAUTH_SPAWN_REASON_LOAD)
        return
    end

    self:PlaceSilently(client, character)
end

--- Places a player without showing the picker: on their first one-off option when they hold one, otherwise on a random point from their role's zones. Leaves them where they stand when they have neither.
---@realm server
---@param client Player Player to place.
---@param character table Their character.
function marauth.spawn:PlaceSilently(client, character)
    local steamID64 = client:SteamID64()
    local options = self.loadOptions[steamID64]
    local option = options and options[1]
    local position, label

    if ( option ) then
        position, label = pickOptionPoint(option), option.label
    else
        position, label = self:PickRandomPoint(character)
    end

    self.loadOptions[steamID64] = nil

    if ( !position ) then return end

    position = self:FindClearPoint(position, client, character, label, option and option.points)

    client:SetPos(position)
    client:SetLocalVelocity(vector_origin)

    hook.Run("OnPlayerSpawnSelected", client, position, label)
end

--- Moves a living player out of the place their old role left them in, once they are back in the default role. They get the choices that role gets on a load: its zones, plus one-off options such as the last zone. One choice alone places them silently, none leaves them where they stand, and a `PlayerShouldSelectSpawn` listener can refuse the whole offer.
---@realm server
---@param client Player Player who left the role.
---@param character table Their character, already in the default role.
---@return boolean bOpened True when the picker was opened.
function marauth.spawn:OfferOnLeave(client, character)
    if ( !client:Alive() ) then return false end
    if ( hook.Run("PlayerShouldSelectSpawn", client, character, MARAUTH_SPAWN_REASON_FACTION) == false ) then return false end

    self:PrepareLoadOptions(client, character)

    if ( self:ShouldOfferPicker(character, nil, self:GetLoadOptionCount(character)) ) then
        return self:Open(client, MARAUTH_SPAWN_REASON_FACTION)
    end

    self:PlaceSilently(client, character)

    return false
end

--- Offers the picker when a living player joins a faction or class with spawn zones. Returning to the default faction without a class keeps the player in place, unless the faction they left carries `bSelectSpawnOnLeave`: then `OfferOnLeave` moves them. A previous role selection still open is closed, or replaced by that offer.
---@realm server
---@param client Player Player whose role changed.
---@param leftFaction? table Faction the change took them out of, when the faction changed.
function marauth.spawn:OfferOnRoleChange(client, leftFaction)
    if ( !IsValid(client) or !client:IsPlayer() or client:IsBot() ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    if ( character:GetFaction() == ( tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0 ) and character:GetClass() == 0 ) then
        local bLeaving = istable(leftFaction) and leftFaction.bSelectSpawnOnLeave == true
        if ( bLeaving and self:OfferOnLeave(client, character) ) then return end

        if ( self:IsPending(client) ) then
            self:Cancel(client)

            net.Start("marauth.spawn.close")
                net.WriteVector(client:GetPos())
            net.Send(client)
        end

        return
    end

    if ( self:IsPending(client) ) then
        self:Resend(client)
        return
    end

    if ( !client:Alive() ) then return end

    if ( hook.Run("PlayerShouldSelectSpawn", client, character, MARAUTH_SPAWN_REASON_FACTION) == false ) then return end
    if ( !self:ShouldOfferPicker(character) ) then return end

    self:Open(client, MARAUTH_SPAWN_REASON_FACTION)
end

--- Offers the picker after a respawn, gated on the character's role carrying `bSelectSpawnOnRespawn`. Deliberately not called inline from `PlayerSpawn`: see the deferral in `sv_hook.lua`.
---@realm server
---@param client Player Player that respawned.
function marauth.spawn:OfferOnRespawn(client)
    if ( !IsValid(client) or !client:IsPlayer() or client:IsBot() ) then return end
    if ( !client:Alive() ) then return end

    if ( self.skipNextOffer[client:SteamID64()] ) then
        self.skipNextOffer[client:SteamID64()] = nil
        return
    end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end
    if ( !character:ShouldSelectSpawnOnRespawn() ) then return end
    if ( hook.Run("PlayerShouldSelectSpawn", client, character, MARAUTH_SPAWN_REASON_RESPAWN) == false ) then return end
    if ( !self:ShouldOfferPicker(character) ) then return end

    self:Open(client, MARAUTH_SPAWN_REASON_RESPAWN)
end

--- Resolves where a player about to be spawned by the engine should land: a position they just committed first, then a random point from their zones. Returns nil when they have no character or no data for this map, which leaves the engine to pick an `info_player_start` exactly as before this service existed.
---@realm server
---@param client Player Player being spawned.
---@return Vector|nil position
---@return string|nil label The zone the point came from, when it came from one.
function marauth.spawn:ResolveSpawnPosition(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return nil, nil end

    local steamID64 = client:SteamID64()
    local committed = self.lastPick[steamID64]

    if ( isvector(committed) ) then
        self.lastPick[steamID64] = nil
        return committed, nil
    end

    return self:PickRandomPoint(client:GetCharacter())
end

--- Repositions the shared marker entity and returns it. `GM:PlayerSelectSpawn` has to hand the engine an Entity rather than a Vector, and one reusable marker is safe because the engine reads its origin and angles synchronously inside the spawn it was returned for.
---@realm server
---@param client Player Player being spawned; supplies the fallback yaw.
---@param position Vector Position to place the marker at.
---@param label? string Zone the position came from.
---@return Entity|nil marker The positioned marker, or nil when it could not be created.
function marauth.spawn:PlaceMarker(client, position, label)
    if ( !IsValid(self.marker) ) then
        self.marker = ents.Create("marauth_spawn_marker")

        if ( !IsValid(self.marker) ) then
            marauth.util:PrintError("Failed to create marauth_spawn_marker; falling back to the map's own spawn points.")
            return nil
        end

        self.marker:Spawn()
    end

    position = self:FindClearPoint(position, client, client:GetCharacter(), label)

    self.marker:SetPos(position)

    self.marker:SetAngles(hook.Run("GetPlayerSpawnAngles", client, position, label) or Angle(0, client:EyeAngles().y, 0))

    return self.marker
end
