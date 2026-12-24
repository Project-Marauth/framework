---@class marauth.transmit
--- Per-player transmit culling. Props past the far clip plane of the map's `env_fog_controller` are never drawn, so they are held back with `SetPreventTransmit` until the player comes near. A map with no far clip culls nothing.
---@realm server
---@field farClip number Far clip distance in units, 0 when the map has none.
---@field candidates table Array of `{ entity, showSqr, hideSqr, bStatic, x, y, z }`.
---@field hidden table<Player, table<Entity, boolean>> Entities currently held back from each player.
---@field moved table<Entity, boolean> Entities something has picked up since the last rebuild, which are measured from where they are now.
marauth.transmit = marauth.transmit or {}
marauth.transmit.farClip = marauth.transmit.farClip or 0
marauth.transmit.candidates = {}
marauth.transmit.hidden = marauth.transmit.hidden or {}
marauth.transmit.moved = marauth.transmit.moved or setmetatable({}, { __mode = "k" })

-- Entity classes that may be held back. Brush entities are left out because their origin says nothing about where they are.
local CULLED_CLASSES = { "prop_dynamic", "prop_door_rotating", "prop_physics", "marauth_base_lootable" }

-- Classes whose origin never moves: a dynamic prop stays where the map or a builder put it, and a door turns about its hinge.
local FIXED_CLASSES = { prop_dynamic = true, prop_door_rotating = true }

-- Slack past the far clip plane, so a player moving between passes never reaches an entity that is still held back.
local SHOW_MARGIN = 512

-- Extra distance before hiding, so a player standing on the line does not resend the same props.
local HIDE_MARGIN = 256

-- Every player is passed over once in this many seconds.
local PASS_PERIOD = 1

-- Seconds between passes of the timer. Each one handles an even share of the players.
local PASS_STEP = 0.1

-- Seconds between rebuilds of the candidate list. Also the longest a prop that was moved without being picked up, by a builder's edit for one, is measured from where it used to stand.
local REFRESH_PERIOD = 15

-- Entities a periodic rebuild measures per server tick, so a large map's thousand-odd props are spread over a handful of ticks.
local REFRESH_SLICE = 128

--- Reads the map's far clip. Any controller with no far clip means the map can see forever, so culling turns off.
---@realm server
---@return number farClip Distance in units, 0 when there is none.
function marauth.transmit:ReadFarClip()
    local farClip = 0

    for _, controller in ipairs(ents.FindByClass("env_fog_controller")) do
        local distance = tonumber(controller:GetKeyValues().farz) or 0
        if ( distance <= 0 ) then return 0 end

        farClip = math.max(farClip, distance)
    end

    return farClip
end

--- Lifts every block on one player and forgets them.
---@realm server
---@param client Player
function marauth.transmit:Release(client)
    local hidden = self.hidden[client]
    if ( !hidden ) then return end

    self.hidden[client] = nil
    if ( !IsValid(client) ) then return end

    for entity in pairs(hidden) do
        if ( IsValid(entity) ) then
            entity:SetPreventTransmit(client, false)
        end
    end
end

--- Whether an entity stays where it is: its class never moves, or its physics is frozen.
---@realm server
---@param entity Entity
---@param class string The entity's class.
---@return boolean bStatic
local function isStatic(entity, class)
    if ( FIXED_CLASSES[class] ) then return true end

    local physics = entity:GetPhysicsObject()

    return !IsValid(physics) or !physics:IsMotionEnabled()
end

--- Measures every entity that may be held back into a fresh candidate list. Parents and children stay out of it, because a block does not follow a parent link and half of an attached pair would be left behind. With `bYield` set it runs inside a coroutine and yields after every `REFRESH_SLICE` entities, so a large map is measured over a few ticks instead of in one long one.
---@realm server
---@param farClip number The map's far clip, from `ReadFarClip`.
---@param bYield? boolean Yield between slices; only valid inside a coroutine.
---@return table candidates
function marauth.transmit:CollectCandidates(farClip, bYield)
    local candidates = {}
    if ( farClip <= 0 ) then return candidates end

    local measured = 0

    for i = 1, #CULLED_CLASSES do
        local class = CULLED_CLASSES[i]

        for _, entity in ipairs(ents.FindByClass(class)) do
            measured = measured + 1
            if ( bYield and measured % REFRESH_SLICE == 0 ) then coroutine.yield() end

            if ( !IsValid(entity) ) then continue end
            if ( IsValid(entity:GetParent()) or #entity:GetChildren() > 0 ) then continue end

            local show = farClip + entity:GetModelRadius() + SHOW_MARGIN
            local hide = show + HIDE_MARGIN
            local x, y, z = entity:GetPos():Unpack()

            candidates[#candidates + 1] = {
                entity = entity,
                showSqr = show * show,
                hideSqr = hide * hide,
                bStatic = isStatic(entity, class),
                x = x,
                y = y,
                z = z,
            }
        end
    end

    return candidates
end

--- Puts a freshly measured candidate list in place and drops removed entities from every player's hidden set.
---@realm server
---@param farClip number
---@param candidates table
function marauth.transmit:ApplyCandidates(farClip, candidates)
    self.farClip = farClip
    self.candidates = candidates

    for client, hidden in pairs(self.hidden) do
        if ( !IsValid(client) ) then
            self.hidden[client] = nil
            continue
        end

        for entity in pairs(hidden) do
            if ( !IsValid(entity) ) then hidden[entity] = nil end
        end
    end
end

--- Rebuilds the candidate list at once. Nearly every candidate is a frozen prop, so its position is read here once and the passes measure against the remembered numbers; only a prop that can move is asked where it is on every pass.
---@realm server
function marauth.transmit:Refresh()
    if ( self.refreshThread ) then
        hook.Remove("Tick", "marauth.transmit.refresh")
        self.refreshThread = nil
    end

    local farClip = self:ReadFarClip()

    self.moved = setmetatable({}, { __mode = "k" })
    self:ApplyCandidates(farClip, self:CollectCandidates(farClip))
end

--- Rebuilds the candidate list over several ticks, measuring `REFRESH_SLICE` entities per tick, for the periodic rebuild that would otherwise stall one tick on a large map. The old list stays in use until the new one is complete. Does nothing while a rebuild is already running.
---@realm server
function marauth.transmit:RefreshSliced()
    if ( self.refreshThread ) then return end

    local farClip = self:ReadFarClip()

    self.moved = setmetatable({}, { __mode = "k" })

    self.refreshThread = coroutine.create(function()
        return self:CollectCandidates(farClip, true)
    end)

    hook.Add("Tick", "marauth.transmit.refresh", function()
        marauth.transmit:ResumeRefresh(farClip)
    end)
end

--- Runs the next slice of a sliced rebuild and puts the list in place once it is complete.
---@realm server
---@param farClip number The far clip the rebuild was started with.
function marauth.transmit:ResumeRefresh(farClip)
    local thread = self.refreshThread
    if ( !thread ) then
        hook.Remove("Tick", "marauth.transmit.refresh")
        return
    end

    local bOk, candidates = coroutine.resume(thread)
    if ( !bOk ) then
        hook.Remove("Tick", "marauth.transmit.refresh")
        self.refreshThread = nil
        marauth.util:PrintWarning("[transmit] Rebuilding the candidate list failed: " .. tostring(candidates))
        return
    end

    if ( coroutine.status(thread) != "dead" ) then return end

    hook.Remove("Tick", "marauth.transmit.refresh")
    self.refreshThread = nil
    self:ApplyCandidates(farClip, candidates)
end

--- Returns whether what a player sees is drawn from their own eyes. A system that shows them somewhere else returns false from the `ShouldCullTransmit` hook.
---@realm server
---@param client Player
---@return boolean bCull
function marauth.transmit:ShouldCull(client)
    if ( !client:GetCharacter() ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then return false end
    if ( client:GetViewEntity() != client ) then return false end

    return hook.Run("ShouldCullTransmit", client) != false
end

--- Has an entity measured from where it is now until the next rebuild, because something has just picked it up and its remembered position is about to be wrong.
---@realm server
---@param entity Entity
function marauth.transmit:MarkMoved(entity)
    if ( !IsValid(entity) ) then return end

    self.moved[entity] = true
end

--- Hides and shows candidates for one player, from their eye position. A pass walks every candidate for every player once a second, so it works on plain numbers and only touches an entity to move it across the line.
---@realm server
---@param client Player
function marauth.transmit:Pass(client)
    if ( !self:ShouldCull(client) ) then
        self:Release(client)
        return
    end

    local hidden = self.hidden[client]
    if ( !hidden ) then
        hidden = {}
        self.hidden[client] = hidden
    end

    local originX, originY, originZ = client:EyePos():Unpack()
    local candidates = self.candidates
    local moved = self.moved

    for i = 1, #candidates do
        local candidate = candidates[i]
        local entity = candidate.entity
        local x, y, z = candidate.x, candidate.y, candidate.z

        if ( !candidate.bStatic or moved[entity] ) then
            if ( !IsValid(entity) ) then continue end

            x, y, z = entity:GetPos():Unpack()
        end

        local dx, dy, dz = x - originX, y - originY, z - originZ
        local distance = dx * dx + dy * dy + dz * dz

        if ( hidden[entity] ) then
            if ( distance < candidate.showSqr ) then
                hidden[entity] = nil

                if ( IsValid(entity) ) then
                    entity:SetPreventTransmit(client, false)
                end
            end
        elseif ( distance > candidate.hideSqr and IsValid(entity) ) then
            hidden[entity] = true
            entity:SetPreventTransmit(client, true)
        end
    end
end

--- Runs the next share of players, so each is passed over once per `PASS_PERIOD` without all of them landing on one tick.
---@realm server
function marauth.transmit:Step()
    if ( self.candidates[1] == nil ) then return end

    local players = player.GetHumans()
    local count = #players
    if ( count == 0 ) then return end

    local batch = math.ceil(count * PASS_STEP / PASS_PERIOD)
    local cursor = self.cursor or 0

    for _ = 1, batch do
        cursor = ( cursor % count ) + 1
        self:Pass(players[cursor])
    end

    self.cursor = cursor
end

--- Starts the rebuild and pass timers.
---@realm server
function marauth.transmit:Start()
    self:Refresh()

    timer.Create("marauth.transmit.refresh", REFRESH_PERIOD, 0, function()
        marauth.transmit:RefreshSliced()
    end)

    timer.Create("marauth.transmit.step", PASS_STEP, 0, function()
        marauth.transmit:Step()
    end)
end
