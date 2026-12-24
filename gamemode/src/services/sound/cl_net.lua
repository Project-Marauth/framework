---@class marauth.sound
--- Client-side sound spot playback. Receives the registry from the server and drives one `IGModAudioChannel` per spot, applying distance falloff and TraceLine-based occlusion every Think tick. Volume changes are smoothed so a wall sliding across the listener's line of sight doesn't pop. Playback behavior (master toggle, volume, occlusion, smoothing, tick rate, focus mute) is user-tunable through the `sound.*` options registered in `cl_options.lua`.
marauth.sound        = marauth.sound        or {}
marauth.sound.states = marauth.sound.states or {}

local DEFAULT_TICK_RATE        = 20
local DEFAULT_SMOOTH_RATE      = 6
local OCCLUSION_FULL_THICKNESS = 64
local OCCLUSION_MIN            = 0.1
local DISTANCE_CULL_RATIO      = 1.25

local nextTick     = 0
local lastTickTime = 0

-- ---------------------------------------------------------------------------
-- Channel lifecycle
-- ---------------------------------------------------------------------------

local function stopChannel(state)
    local channel = state.channel
    state.channel = nil
    state.bReady  = false
    state.current = 0
    state.target  = 0
    state.endsAt  = nil

    if ( IsValid(channel) ) then
        channel:Stop()
    end
end

local function startChannel(state)
    local spec = state.spec
    local path = "sound/" .. spec.path

    sound.PlayFile(path, "noplay noblock", function(channel, errId, errName)
        if ( !IsValid(channel) ) then
            marauth.util:PrintWarning("[sound] Failed to load '" .. spec.path .. "': " .. tostring(errName))
            return
        end

        if ( state.spec != spec ) then
            channel:Stop()
            return
        end

        channel:EnableLooping(spec.looping == true)
        channel:SetVolume(0)
        channel:SetPlaybackRate(spec.pitch / 100)
        channel:Play()

        state.channel = channel
        state.bReady  = true

        if ( !spec.looping ) then
            local length = channel:GetLength() or 0
            local rate = spec.pitch / 100
            if ( rate <= 0 ) then rate = 1 end

            if ( length > 0 ) then
                state.endsAt = CurTime() + (length / rate) + 0.1
            else
                state.endsAt = CurTime() + 60
            end
        else
            state.endsAt = nil
        end
    end)
end

local function adoptSpec(spec)
    local existing = marauth.sound.states[spec.id]
    if ( existing ) then stopChannel(existing) end

    local state = {
        spec    = spec,
        channel = nil,
        target  = 0,
        current = 0,
        bReady  = false,
        bActive = false,
    }

    marauth.sound.states[spec.id] = state

    if ( !spec.bTriggered ) then
        startChannel(state)
    end
end

-- Server told us a triggered spot just turned on or off. For "on" we always restart the channel from time 0: matches engine ambient_generic behavior when PlaySound fires on an already-playing entity.
local function applyTrigger(id, bActive)
    local state = marauth.sound.states[id]
    if ( !state ) then return end
    if ( !state.spec.bTriggered ) then return end

    stopChannel(state)
    state.bActive = bActive == true

    if ( state.bActive ) then
        startChannel(state)
    end
end

local function dropSpec(id)
    local state = marauth.sound.states[id]
    if ( !state ) then return end

    stopChannel(state)
    marauth.sound.states[id] = nil
end

local function clearStates(sourceTag)
    if ( sourceTag == nil ) then
        for id, state in pairs(marauth.sound.states) do
            stopChannel(state)
            marauth.sound.states[id] = nil
        end

        return
    end

    for id, state in pairs(marauth.sound.states) do
        if ( state.spec.source == sourceTag ) then
            stopChannel(state)
            marauth.sound.states[id] = nil
        end
    end
end

--- Stops every active channel and wipes the local registry. Used by lifecycle hooks and full re-syncs.
---@realm client
function marauth.sound:WipeStates()
    clearStates(nil)
end

-- ---------------------------------------------------------------------------
-- Net handlers
-- ---------------------------------------------------------------------------

net.Receive("marauth.sound.sync", function()
    local bCompressed = net.ReadBool()
    local payload = net.ReadData(net.ReadUInt(16))

    if ( bCompressed ) then
        payload = util.Decompress(payload)
    end

    payload = sfs.decode(payload)
    if ( !istable(payload) ) then return end

    marauth.sound:WipeStates()

    local specs = istable(payload.spots) and payload.spots or {}
    for i = 1, #specs do
        local spec = marauth.sound:Normalize(specs[i])
        if ( spec ) then
            marauth.sound.spots[spec.id] = spec
            adoptSpec(spec)
        end
    end

    local scripts = istable(payload.scripts) and payload.scripts or {}
    for i = 1, #scripts do
        marauth.sound:StoreScript(scripts[i])
    end

    local activations = istable(payload.activations) and payload.activations or {}
    for id, bActive in pairs(activations) do
        if ( bActive ) then
            applyTrigger(id, true)
        end
    end
end)

net.Receive("marauth.sound.delta", function()
    local op = net.ReadUInt(8)
    local payload = net.ReadType()

    if ( op == MARAUTH_SOUND_OP_ADD ) then
        local spec = marauth.sound:Normalize(payload)
        if ( !spec ) then return end

        marauth.sound.spots[spec.id] = spec
        adoptSpec(spec)
        return
    end

    if ( op == MARAUTH_SOUND_OP_REMOVE ) then
        if ( !isstring(payload) ) then return end

        marauth.sound.spots[payload] = nil
        dropSpec(payload)
        return
    end

    if ( op == MARAUTH_SOUND_OP_CLEAR ) then
        local sourceTag = isstring(payload) and payload or nil

        if ( sourceTag == nil ) then
            for id in pairs(marauth.sound.spots) do
                marauth.sound.spots[id] = nil
            end
        else
            for id, spec in pairs(marauth.sound.spots) do
                if ( spec.source == sourceTag ) then
                    marauth.sound.spots[id] = nil
                end
            end
        end

        clearStates(sourceTag)
        return
    end

    if ( op == MARAUTH_SOUND_OP_SCRIPT ) then
        marauth.sound:StoreScript(payload)
        return
    end

    if ( op == MARAUTH_SOUND_OP_TRIGGER ) then
        if ( !istable(payload) or !isstring(payload.id) ) then return end

        applyTrigger(payload.id, payload.bActive == true)
        return
    end
end)

--- One-off channels held until they finish, so the garbage collector does not cut them short.
marauth.sound.oneShots = marauth.sound.oneShots or {}

local SOUND_CHAR_PATTERN = "^[%*#@<>%^%)%(}%$!%?&~`]+"

--- Turns a sound script name or a file path into a file path relative to `sound/`. A script picks one of its files at random; the engine's leading sound characters are stripped.
---@realm client
---@param soundName string A sound script name or a file path relative to `sound/`.
---@return string|nil
function marauth.sound:ResolvePath(soundName)
    if ( !isstring(soundName) or soundName == "" ) then return nil end

    local path = soundName
    local properties = sound.GetProperties(soundName)
    if ( properties ) then
        path = properties.sound
        if ( istable(path) ) then
            path = path[math.random(#path)]
        end
    end

    if ( !isstring(path) or path == "" ) then return nil end

    path = string.gsub(path, SOUND_CHAR_PATTERN, "")
    path = string.gsub(path, "\\", "/")

    return path
end

local function holdOneShot(channel, rate)
    local oneShots = marauth.sound.oneShots
    oneShots[channel] = true

    local length = channel:GetLength() or 0
    timer.Simple(length > 0 and (length / rate) + 0.5 or 60, function()
        oneShots[channel] = nil
    end)
end

--- Converts an engine sound level to the distance in units past which a sound is no longer heard, matching the engine's own falloff.
---@realm client
---@param level number Sound level in decibels.
---@return number
function marauth.sound:LevelToRadius(level)
    level = tonumber(level) or 75
    if ( level <= 50 ) then return math.huge end

    return 50 * (level - 50)
end

--- Plays a sound once on this client through `sound.PlayFile`. With a `pos` it sounds from that point in the world, fading out by `radius` and not played at all past it; without one, or with `bLocal`, it plays in the listener's own head with no range.
---@realm client
---@param soundName string A sound script name or a file path relative to `sound/`.
---@param data table|nil Optional fields: `pos` (Vector), `radius` (units, defaults from `level`), `level` (sound level, defaults to 75), `volume` (0 to 1, defaults to 0.6), `pitch` (1 to 255, defaults to 100), `bLocal` (boolean).
function marauth.sound:Emit(soundName, data)
    local soundPath = self:ResolvePath(soundName)
    if ( !soundPath ) then return end

    data = data or {}

    local volume = math.Clamp(tonumber(data.volume) or 0.6, 0, 1)
    local pitch = math.Clamp(tonumber(data.pitch) or 100, 1, 255)
    local rate = pitch / 100

    local pos = !data.bLocal and isvector(data.pos) and data.pos or nil
    local radius
    if ( pos ) then
        radius = tonumber(data.radius) or self:LevelToRadius(data.level)
        if ( EyePos():DistToSqr(pos) > radius * radius ) then return end
    end

    local function play(flags, bPositioned)
        sound.PlayFile("sound/" .. soundPath, flags, function(channel, errId, errName)
            if ( !IsValid(channel) ) then
                if ( bPositioned ) then
                    play("noblock", false)
                    return
                end

                marauth.util:PrintWarning("[sound] Failed to play '" .. soundPath .. "': " .. tostring(errName))
                return
            end

            local gain = volume
            if ( bPositioned ) then
                channel:SetPos(pos)
                channel:Set3DFadeDistance(math.min(radius * 0.1, 200), radius)
            elseif ( pos ) then
                gain = gain * math.Clamp(1 - EyePos():Distance(pos) / radius, 0, 1)
            end

            channel:SetVolume(gain)
            channel:SetPlaybackRate(rate)
            channel:Play()

            holdOneShot(channel, rate)
        end)
    end

    if ( pos ) then
        play("3d noblock", true)
    else
        play("noblock", false)
    end
end

net.Receive("marauth.sound.emit", function()
    local soundPath = net.ReadString()

    local volume
    if ( net.ReadBool() ) then
        volume = net.ReadFloat()
    end

    local pitch
    if ( net.ReadBool() ) then
        pitch = net.ReadFloat()
    end

    if ( !isstring(soundPath) or soundPath == "" ) then return end

    marauth.sound:Emit(soundPath, {
        volume = volume,
        pitch = pitch
    })
end)

-- ---------------------------------------------------------------------------
-- Occlusion
-- ---------------------------------------------------------------------------

local fwd = {}
local bwd = {}
local traceFwd = { mask = MASK_SOLID_BRUSHONLY, output = fwd }
local traceBwd = { mask = MASK_SOLID_BRUSHONLY, output = bwd }

--- Seconds a spot's occlusion is reused before its walls are traced again. Volume still eases every tick, so the gap never shows as a step.
local OCCLUSION_INTERVAL = 0.1

--- Returns the occlusion gain in [OCCLUSION_MIN, 1] for a single trace pair. 1 = no obstruction. Values approach OCCLUSION_MIN as wall thickness grows.
---@realm client
---@param listenerPos Vector Listener eye position.
---@param spec table Canonical sound spec.
---@param pos Vector|nil Where the spot sounds from; defaults to `:GetSpotPos(spec)`.
---@return number gain Occlusion gain between OCCLUSION_MIN and 1.
function marauth.sound:OcclusionGain(listenerPos, spec, pos)
    pos = pos or self:GetSpotPos(spec)

    traceFwd.start  = listenerPos
    traceFwd.endpos = pos
    util.TraceLine(traceFwd)

    if ( !fwd.Hit or fwd.Fraction >= 1 ) then return 1 end
    if ( fwd.HitPos == pos ) then return 1 end

    traceBwd.start  = pos
    traceBwd.endpos = listenerPos
    util.TraceLine(traceBwd)

    if ( !bwd.Hit ) then return OCCLUSION_MIN end

    local thickness = fwd.HitPos:Distance(bwd.HitPos)

    return math.Clamp(1 - thickness / OCCLUSION_FULL_THICKNESS, OCCLUSION_MIN, 1)
end

--- Returns a spot's occlusion gain, traced at most every `OCCLUSION_INTERVAL` seconds. The tick runs every frame on a slow machine, and the two traces per spot were most of its cost.
---@realm client
---@param state table Playback state of the spot.
---@param listenerPos Vector Listener eye position.
---@param now number Current CurTime().
---@param pos Vector Where the spot sounds from.
---@return number gain Occlusion gain between OCCLUSION_MIN and 1.
local function cachedOcclusion(state, listenerPos, now, pos)
    if ( state.occlusion == nil or now >= ( state.occlusionAt or 0 ) ) then
        state.occlusion = marauth.sound:OcclusionGain(listenerPos, state.spec, pos)
        state.occlusionAt = now + OCCLUSION_INTERVAL
    end

    return state.occlusion
end

-- ---------------------------------------------------------------------------
-- Tick loop
-- ---------------------------------------------------------------------------

-- Snapshot of the user's `sound.*` options, refreshed once per tick and reused across every state so option lookups don't run per spot. The table is addon-level and mutated in place to avoid per-tick allocations.
local settings = {}

local function readSettings()
    settings.bEnabled          = marauth.option:Get("sound.enabled", true) and true or false
    settings.masterVolume      = math.Clamp(tonumber(marauth.option:Get("sound.volume", 1)) or 1, 0, 1)
    settings.bOcclusion        = marauth.option:Get("sound.occlusion", true) and true or false
    settings.occlusionStrength = math.Clamp(tonumber(marauth.option:Get("sound.occlusionStrength", 1)) or 1, 0, 1)
    settings.smoothRate        = math.Clamp(tonumber(marauth.option:Get("sound.smoothing", DEFAULT_SMOOTH_RATE)) or DEFAULT_SMOOTH_RATE, 1, 20)
    settings.tickRate          = math.Clamp(tonumber(marauth.option:Get("sound.tickRate", DEFAULT_TICK_RATE)) or DEFAULT_TICK_RATE, 5, 60)

    if ( !system.HasFocus() and marauth.option:Get("sound.muteUnfocused", true) ) then
        settings.bEnabled = false
    end
end

-- Looping spots: restart anything that was halted by `stopsound` or BASS invalidation. Non-looping spots: tear down once the natural-end deadline elapses (or the channel goes invalid / explicitly stopped) and, for triggered spots, clear bActive so we stop running volume math and don't auto-replay.
local function ensurePlaying(state)
    if ( !state.bReady ) then return end

    local spec    = state.spec
    local channel = state.channel

    if ( !spec.looping ) then
        local bDone = !IsValid(channel)
            or (state.endsAt and CurTime() >= state.endsAt)
            or (IsValid(channel) and channel:GetState() == GMOD_CHANNEL_STOPPED)

        if ( bDone ) then
            stopChannel(state)

            if ( spec.bTriggered ) then
                state.bActive = false
            end
        end

        return
    end

    if ( !IsValid(channel) ) then
        state.bReady  = false
        state.channel = nil
        startChannel(state)
        return
    end

    if ( channel:GetState() == GMOD_CHANNEL_STOPPED ) then
        channel:Play()
    end
end

local function updateState(state, listenerPos, frameTime, now)
    local spec = state.spec

    if ( spec.bTriggered and !state.bActive ) then
        state.target  = 0
        state.current = 0
        return
    end

    ensurePlaying(state)

    local channel = state.channel

    local target = 0

    if ( settings.bEnabled ) then
        local pos  = marauth.sound:GetSpotPos(spec)
        local dist = listenerPos:Distance(pos)

        if ( dist <= spec.radius * DISTANCE_CULL_RATIO ) then
            local distGain = marauth.sound:DistanceGain(spec, listenerPos, pos)

            if ( distGain > 0 ) then
                local occlGain = 1
                if ( spec.occlusion and settings.bOcclusion and settings.occlusionStrength > 0 ) then
                    occlGain = Lerp(settings.occlusionStrength, 1, cachedOcclusion(state, listenerPos, now, pos))
                end

                target = spec.volume * distGain * occlGain * settings.masterVolume
            end
        end
    end

    state.target  = target
    state.current = Lerp(math.min(frameTime * settings.smoothRate, 1), state.current, target)

    if ( state.bReady and IsValid(channel) ) then
        channel:SetVolume(state.current)
    end
end

local function tickAll()
    local localPlayer = marauth.client
    if ( !IsValid(localPlayer) ) then return end

    local now = CurTime()
    if ( now < nextTick ) then return end

    readSettings()

    local tickInterval = 1 / settings.tickRate
    local frameTime = lastTickTime == 0 and tickInterval or (now - lastTickTime)
    lastTickTime = now
    nextTick     = now + tickInterval

    local listenerPos = localPlayer:EyePos()

    for _, state in pairs(marauth.sound.states) do
        updateState(state, listenerPos, frameTime, now)
    end
end

hook.Add("Think", "marauth.sound.Tick", tickAll)

hook.Add("PostCleanupMap", "marauth.sound.PostCleanupMap", function()
    marauth.sound:WipeStates()
end)

hook.Add("ShutDown", "marauth.sound.ShutDown", function()
    marauth.sound:WipeStates()
end)

hook.Add("PlayerReady", "marauth.sound.RequestSync", function()
    RunConsoleCommand("stopsound")

    timer.Simple(2, function()
        if ( !next(marauth.sound.states) ) then
            net.Start("marauth.sound.requestSync")
            net.SendToServer()
        end
    end)
end)
