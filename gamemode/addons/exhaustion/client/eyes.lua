--- The local player's tired eyes and ears: fatigue sets a resting state, episodes play over it, and each frame the two are mixed into the channels the view, the hearing and the eyelid shader read. Under it all runs one looping stream of music, started from a random point so it never opens the same way twice and louder the less rest is left.
---@realm client

local EXHAUSTION = marauth.exhaustion

-- How fast a channel closes on its target, per second. Fast enough that a lid snapping open still snaps, slow enough that an episode cut off halfway never jumps.
local CHANNEL_RESPONSE = 24

-- Fatigue per second. A coffee takes effect over a little while rather than in one frame.
local FATIGUE_RESPONSE = 0.04

-- Channels an episode overrides when it asks for more than the resting state. The rest add to it.
local STRONGEST = {
    lid = true,
    deaf = true,
    dark = true,
    tears = true,
}

local CHANNELS = { "lid", "deaf", "dark", "tears", "pitch", "roll", "fov", "drop", "double", "blur" }

-- Hearing depth at which each muffling preset comes in, deepest first. `Water S` and `Water M`.
local HEARING_PRESETS = {
    { depth = 0.7, preset = 15 },
    { depth = 0.35, preset = 14 },
}

-- Depth of hearing loss at which the heart becomes audible.
local HEARTBEAT_DEPTH = 0.5

-- Seconds a health loss keeps the character wide awake.
local ADRENALINE_TIME = 25

-- Seconds of lying down it takes for the eyes to close as far as they will go.
local REST_CLOSE_TIME = 9

-- How far the lids close and the ears dull while lying down.
local REST_LID = 0.9
local REST_DEAF = 0.4

-- Lid closure at which the framework HUD goes away.
local HUD_HIDE_LID = 0.97

---@return table eyes
local function createEyes()
    local channels, target = {}, {}

    for i = 1, #CHANNELS do
        channels[CHANNELS[i]] = 0
        target[CHANNELS[i]] = 0
    end

    return {
        channels = channels,
        target = target,
        fatigue = 0,
        rest = 0,
        pulse = 0,
        preset = 0,
        adrenaline = 0,
        health = 0,
    }
end

EXHAUSTION.eyes = EXHAUSTION.eyes or createEyes()

--- Plays an episode, unless a more important one is running or the eyes are not on screen, in which case nothing would ever end a held one.
---@realm client
---@param id string
---@param options? table Passed to an episode whose keys are a function.
---@return boolean bPlayed
function EXHAUSTION:Play(id, options)
    local definition = self.episodes[id]
    local eyes = self.eyes
    if ( !definition or !eyes.bActive ) then return false end
    if ( eyes.episode and eyes.episode.definition.priority > definition.priority ) then return false end

    local keys = definition.keys
    if ( isfunction(keys) ) then keys = keys(options or {}) end

    local episode = self:BuildEpisode(definition, keys)
    episode.started = RealTime()
    eyes.episode = episode

    return true
end

--- Ends the running episode, or only a given one. The channels ease back from wherever they had got to.
---@realm client
---@param id? string
function EXHAUSTION:StopEpisode(id)
    local episode = self.eyes.episode
    if ( !episode or ( id and episode.definition.id != id ) ) then return end

    self.eyes.episode = nil
end

--- Rolls when the next blink and the next nod are due.
---@realm client
---@param now number
function EXHAUSTION:ScheduleEpisodes(now)
    local eyes = self.eyes
    local fatigue = eyes.fatigue

    eyes.nextBlink = eyes.nextBlink or now + Lerp(fatigue, 9, 3.5) * math.Rand(0.7, 1.3)

    if ( fatigue < MARAUTH_EXHAUSTION_NOD_FATIGUE ) then
        eyes.nextNod = nil
    elseif ( !eyes.nextNod ) then
        local depth = ( fatigue - MARAUTH_EXHAUSTION_NOD_FATIGUE ) / ( 1 - MARAUTH_EXHAUSTION_NOD_FATIGUE )
        eyes.nextNod = now + Lerp(depth, 150, 32) * math.Rand(0.75, 1.25)
    end
end

--- Whether the player is busy with something a nod would be cruel to interrupt.
---@realm client
---@return boolean bBusy
function EXHAUSTION:IsBusy()
    return vgui.CursorVisible() or marauth.client:IsTyping()
end

--- Starts whatever is due, unless something is already playing.
---@realm client
---@param now number
function EXHAUSTION:StartDueEpisodes(now)
    local eyes = self.eyes
    local fatigue = eyes.fatigue
    if ( eyes.episode or fatigue <= 0 ) then return end

    self:ScheduleEpisodes(now)

    if ( eyes.nextNod and now >= eyes.nextNod and now >= eyes.adrenaline and !self:IsBusy() ) then
        local depth = ( fatigue - MARAUTH_EXHAUSTION_NOD_FATIGUE ) / ( 1 - MARAUTH_EXHAUSTION_NOD_FATIGUE )

        eyes.nextNod = nil

        if ( self:Play("nod", { hold = Lerp(depth, 0.5, 2.6) * math.Rand(0.8, 1.2) }) ) then
            net.Start("marauth.exhaustion.nod")
            net.SendToServer()
        end

        return
    end

    if ( now >= eyes.nextBlink ) then
        eyes.nextBlink = nil
        self:Play("blink", { weight = 1 + fatigue * 1.6, bDouble = math.random() < 0.25 })
    end
end

--- Fires the cues an episode has reached, ends it when it runs out, and adds what it wants this frame onto the resting state.
---@realm client
---@param target table
---@param now number
function EXHAUSTION:SampleEpisode(target, now)
    local eyes = self.eyes
    local episode = eyes.episode
    if ( !episode ) then return end

    local elapsed = now - episode.started

    while ( episode.cues[episode.nextCue] and episode.cues[episode.nextCue].time <= elapsed ) do
        local cue = self.cues[episode.cues[episode.nextCue].name]
        episode.nextCue = episode.nextCue + 1

        if ( cue ) then cue() end
    end

    if ( elapsed >= episode.duration and !episode.definition.bHold ) then
        eyes.episode = nil
        return
    end

    for channel, track in pairs(episode.tracks) do
        local value = self:SampleTrack(track, elapsed)

        if ( STRONGEST[channel] ) then
            target[channel] = math.max(target[channel], value)
        else
            target[channel] = target[channel] + value
        end
    end
end

--- Works out the resting state for the current fatigue: heavy lids that sink and recover on their own, and a head that will not stay quite still.
---@realm client
---@param target table
---@param now number
function EXHAUSTION:SampleResting(target, now)
    local eyes = self.eyes
    local fatigue = eyes.fatigue
    local drift = math.sin(now * 0.31) * 0.6 + math.sin(now * 0.83 + 1.7) * 0.4

    target.lid = math.max(0, fatigue ^ 0.8 * 0.5 + drift * fatigue * 0.07)
    target.deaf = 0
    target.dark = 0
    target.tears = 0
    target.pitch = math.sin(now * 0.41) * fatigue * 1.1
    target.roll = math.sin(now * 0.29 + 1.1) * fatigue * 1.5
    target.fov = 0
    target.drop = 0
    target.double = fatigue ^ 1.5 * ( 0.7 + 0.3 * math.sin(now * 0.37) )
    target.blur = fatigue

    if ( eyes.rest > 0 ) then
        target.lid = math.max(target.lid, eyes.rest * REST_LID)
        target.deaf = eyes.rest * REST_DEAF
    end
end

--- Holds the eyes shut for as long as the player is out, with what light there is coming and going like breathing.
---@realm client
---@param target table
---@param now number
function EXHAUSTION:SampleBlackout(target, now)
    target.lid = 1
    target.deaf = 1
    target.dark = 0.72 + math.sin(now * 0.7) * 0.2
    target.pitch = 0
    target.roll = 0
    target.double = 0
    target.blur = 0
end

--- Keeps a character who has just been hurt wide awake, and shakes them out of a nod.
---@realm client
---@param client Player
---@param now number
function EXHAUSTION:UpdateAdrenaline(client, now)
    local eyes = self.eyes
    local health = client:Health()

    if ( health < eyes.health ) then
        eyes.adrenaline = now + ADRENALINE_TIME
        self:StopEpisode("nod")
    end

    eyes.health = health
end

--- Muffles the world as the hearing channel deepens, when `MARAUTH_EXHAUSTION_MUFFLE_HEARING` allows it. With it off this still clears any preset already set, so a client caught mid-muffle by a refresh gets its hearing back. The presets crossfade on their own, and the engine's own area sound comes back when the player preset clears.
---@realm client
---@param client Player
---@param depth number
function EXHAUSTION:UpdateHearing(client, depth)
    local preset = 0

    if ( MARAUTH_EXHAUSTION_MUFFLE_HEARING ) then
        for i = 1, #HEARING_PRESETS do
            if ( depth >= HEARING_PRESETS[i].depth ) then
                preset = HEARING_PRESETS[i].preset
                break
            end
        end
    end

    if ( preset == self.eyes.preset ) then return end

    self.eyes.preset = preset
    client:SetDSP(preset, preset == 0)
end

--- Beats the heart once the world has gone quiet enough to hear it, and pulses the blood in the lids along with it.
---@realm client
---@param now number
---@param dt number
function EXHAUSTION:UpdateHeartbeat(now, dt)
    local eyes = self.eyes
    eyes.pulse = eyes.pulse * math.exp(-dt * 3.4)

    if ( eyes.channels.deaf < HEARTBEAT_DEPTH ) then
        eyes.nextBeat = nil
        return
    end

    if ( now < ( eyes.nextBeat or 0 ) ) then return end

    eyes.nextBeat = now + math.Rand(1.05, 1.25)
    self.cues.beat()
end

--- Lets every channel go and gives the ears back. Used whenever the eyes stop being the player's, such as on opening the main menu or being cut down by something else.
---@realm client
---@param client Player
function EXHAUSTION:ResetEyes(client)
    local eyes = self.eyes

    self:StopEpisode()
    eyes.bActive = false
    eyes.bBlackedOut = false
    eyes.rest = 0
    eyes.nextBlink = nil
    eyes.nextNod = nil
    eyes.nextBeat = nil

    for i = 1, #CHANNELS do
        eyes.channels[CHANNELS[i]] = 0
    end

    if ( eyes.preset != 0 and IsValid(client) ) then
        eyes.preset = 0
        client:SetDSP(0, true)
    end
end

--- Whether the local player's own eyes are what the screen is showing right now.
---@realm client
---@param client Player
---@return boolean
function EXHAUSTION:ShouldPresent(client)
    return marauth.option:Get("exhaustion.effects", true) and self:IsInOwnBody(client)
end

--- Whether the local player is seeing and hearing the world as their own character, answered once per frame: the eyes and the music both ask, and each answer walks a dozen menu, camera and synced checks.
---@realm client
---@param client Player
---@return boolean
function EXHAUSTION:IsInOwnBody(client)
    local frame = FrameNumber()
    if ( self.ownBodyFrame == frame and self.ownBodyClient == client ) then return self.bOwnBody end

    self.ownBodyFrame, self.ownBodyClient = frame, client
    self.bOwnBody = self:ComputeOwnBody(client)

    return self.bOwnBody
end

--- Whether the local player is seeing and hearing the world as their own character: not in a menu, a cutscene, noclip or Build Mode, and not down or knocked out by anything but sleep.
---@realm client
---@param client Player
---@return boolean
function EXHAUSTION:ComputeOwnBody(client)
    if ( !IsValid(client) or !client:Alive() or !istable(client:GetCharacter()) ) then return false end
    if ( IsValid(marauth.ui.main) and marauth.ui.main:IsVisible() ) then return false end
    if ( marauth.spawn:IsOpen() or marauth.director:IsActive() ) then return false end
    if ( client:GetObserverMode() != OBS_MODE_NONE or client:GetViewEntity() != client ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP or marauth.builder:IsBuilding(client) ) then return false end
    if ( marauth.nearDeath:GetState(client) != MARAUTH_NEARDEATH_STATE_NONE ) then return false end

    return !marauth.ragdoll:IsRagdolled(client) or self:IsBlackedOut(client)
end

--- Whether the player is lying on a bed. Read from the replicated pose, since beds are tracked on the server.
---@realm client
---@param client Player
---@return boolean
function EXHAUSTION:IsLyingInBed(client)
    local state = marauth.posing:GetState(client)

    return state != nil and state.category == MARAUTH_BED_POSE_CATEGORY
end

--- Runs the eyes for one frame.
---@realm client
function EXHAUSTION:Update()
    local client = marauth.client
    local eyes = self.eyes

    if ( !self:ShouldPresent(client) ) then
        if ( eyes.bActive ) then self:ResetEyes(client) end
        return
    end

    local now, dt = RealTime(), RealFrameTime()
    local fatigue = self:GetFatigue(client)

    if ( !eyes.bActive ) then
        eyes.bActive = true
        eyes.fatigue = fatigue
        eyes.health = client:Health()
    end

    eyes.fatigue = math.Approach(eyes.fatigue, fatigue, dt * FATIGUE_RESPONSE)
    eyes.rest = math.Approach(eyes.rest, self:IsLyingInBed(client) and 1 or 0, dt / REST_CLOSE_TIME)

    local bBlackedOut = self:IsBlackedOut(client)
    if ( bBlackedOut != ( eyes.bBlackedOut or false ) ) then
        eyes.bBlackedOut = bBlackedOut
        self:StopEpisode("collapse")

        if ( !bBlackedOut ) then self:Play("wake") end
    end

    self:UpdateAdrenaline(client, now)

    local target = eyes.target

    if ( bBlackedOut ) then
        self:SampleBlackout(target, now)
    else
        self:StartDueEpisodes(now)
        self:SampleResting(target, now)
        self:SampleEpisode(target, now)
    end

    local blend = 1 - math.exp(-dt * CHANNEL_RESPONSE)
    local channels = eyes.channels

    for i = 1, #CHANNELS do
        local channel = CHANNELS[i]
        channels[channel] = Lerp(blend, channels[channel], target[channel])
    end

    self:UpdateHearing(client, channels.deaf)
    self:UpdateHeartbeat(now, dt)
end

--- Adds the resting sway and any episode's head movement to the first-person view.
---@realm client
---@param view table
function EXHAUSTION:AdjustView(view)
    local eyes = self.eyes
    if ( !eyes.bActive ) then return end

    local channels = eyes.channels

    view.angles.p = view.angles.p + channels.pitch
    view.angles.r = view.angles.r + channels.roll
    view.fov = view.fov + channels.fov
    view.origin.z = view.origin.z - channels.drop
end

--- Whether the eyes are as good as shut, for anything that should not be drawn on the inside of a lid.
---@realm client
---@return boolean
function EXHAUSTION:AreEyesShut()
    local eyes = self.eyes

    return eyes.bActive == true and eyes.channels.lid >= HUD_HIDE_LID
end

--- Plays a sound only the local player hears, with no position.
---@realm client
---@param path string
---@param volume number
---@param pitch? number
function EXHAUSTION:PlayLocal(path, volume, pitch)
    if ( !IsValid(marauth.client) ) then return end

    marauth.client:EmitSound(path, 0, pitch or math.random(96, 104), volume, CHAN_STATIC)
end

--- One heartbeat, heard from the inside. The deep recording carries the weight; the other adds the knock laptop speakers can actually reproduce.
function EXHAUSTION.cues.beat()
    EXHAUSTION.eyes.pulse = 1
    EXHAUSTION:PlayLocal("marauth/exhaustion/heartbeat_deep.ogg", 0.8, 100)
    EXHAUSTION:PlayLocal("marauth/exhaustion/heartbeat.ogg", 0.35, 92)
end

--- A long tired breath out as the eyes start to go.
function EXHAUSTION.cues.breath()
    EXHAUSTION:PlayLocal("marauth/exhaustion/breath_0" .. math.random(2) .. ".ogg", 0.5)
end

--- The sharp breath in of jerking awake.
function EXHAUSTION.cues.gasp()
    EXHAUSTION:PlayLocal("marauth/exhaustion/gasp.ogg", 0.75)
end

-- Volume per second the music rises and falls by. Slow on the way up, so it creeps in; quicker on the way down, so a menu or a coffee takes it away without a jolt.
local RISE_RATE = 0.05
local FALL_RATE = 0.25

-- Seconds of silence before the stream is let go.
local RELEASE_AFTER = 2

-- Seconds before trying again after the file was missing or would not open.
local RETRY_DELAY = 15

-- How sharply the music grows as rest runs out. Above 1 it stays faint while merely tired and only fills the room near the bottom.
local VOLUME_CURVE = 1.7

---@type table Stream state, kept on the namespace so a live reload takes over the playing stream instead of starting a second one over it.
EXHAUSTION.music = EXHAUSTION.music or { volume = 0, generation = 0, retryAt = 0 }

--- How loud the music should be right now: silent unless the player is in their own body, and silent while the game is tabbed out if the player mutes ambient sound then.
---@realm client
---@param client Player
---@return number volume
function EXHAUSTION:GetMusicTarget(client)
    if ( !self:IsInOwnBody(client) ) then return 0 end
    if ( marauth.option:Get("sound.muteUnfocused", true) and !system.HasFocus() ) then return 0 end

    local fatigue = self:GetFatigue(client)
    if ( fatigue <= 0 ) then return 0 end

    local setting = math.Clamp(tonumber(marauth.option:Get("exhaustion.musicVolume", 1)) or 1, 0, 1)

    return fatigue ^ VOLUME_CURVE * MARAUTH_EXHAUSTION_MUSIC_VOLUME * setting
end

--- Opens the stream silent at a random point and lets `UpdateMusic` fade it in. A callback that lands after the stream was stopped or replaced closes what it opened.
---@realm client
function EXHAUSTION:StartMusic()
    local music = self.music
    if ( music.bLoading or RealTime() < music.retryAt ) then return end

    if ( !file.Exists(MARAUTH_EXHAUSTION_MUSIC, "GAME") ) then
        music.retryAt = RealTime() + RETRY_DELAY
        return
    end

    music.generation = music.generation + 1
    music.bLoading = true

    local generation = music.generation

    sound.PlayFile(MARAUTH_EXHAUSTION_MUSIC, "noplay noblock", function(channel, errorID, errorName)
        if ( music.generation != generation ) then
            if ( IsValid(channel) ) then channel:Stop() end
            return
        end

        music.bLoading = false

        if ( !IsValid(channel) ) then
            music.retryAt = RealTime() + RETRY_DELAY

            if ( !music.bWarned ) then
                music.bWarned = true
                marauth.util:PrintWarning("[Exhaustion] Music could not load: " .. tostring(errorName or errorID))
            end

            return
        end

        local length = channel:GetLength()
        if ( length > 1 ) then
            channel:SetTime(math.Rand(0, length - 1), true)
        end

        channel:EnableLooping(true)
        channel:SetVolume(0)
        channel:Play()

        music.channel = channel
        music.volume = 0
        music.silentSince = nil
    end)
end

--- Stops the stream, and cancels one still loading.
---@realm client
function EXHAUSTION:StopMusic()
    local music = self.music

    music.generation = music.generation + 1
    music.bLoading = false

    if ( IsValid(music.channel) ) then
        music.channel:Stop()
    end

    music.channel = nil
    music.volume = 0
    music.silentSince = nil
end

--- Eases the music toward how tired the player is, opening the stream when it is needed and letting it go after a short silence. A stream the engine stopped on its own is dropped and opened again from a new point.
---@realm client
function EXHAUSTION:UpdateMusic()
    local music = self.music
    local target = self:GetMusicTarget(marauth.client)
    local rate = target > music.volume and RISE_RATE or FALL_RATE

    music.volume = math.Approach(music.volume, target, RealFrameTime() * rate)

    local channel = music.channel
    if ( IsValid(channel) and channel:GetState() == GMOD_CHANNEL_STOPPED ) then
        music.channel = nil
        channel = nil
    end

    if ( !IsValid(channel) ) then
        if ( target > 0 ) then self:StartMusic() end
        return
    end

    channel:SetVolume(music.volume)

    if ( music.volume > 0 or target > 0 ) then
        music.silentSince = nil
        return
    end

    music.silentSince = music.silentSince or RealTime()

    if ( RealTime() - music.silentSince >= RELEASE_AFTER ) then
        self:StopMusic()
    end
end

--- How far other music should sit under the tiredness music right now, as a 0-1 multiplier. It follows the tiredness music's own eased volume, so the score dips exactly as the music rises, and a player who turned the tiredness music down keeps their ambience.
---@realm client
---@return number scale
function EXHAUSTION:GetAmbienceScale()
    local share = self.music.volume / MARAUTH_EXHAUSTION_MUSIC_VOLUME

    return 1 - math.Clamp(share, 0, 1) * MARAUTH_EXHAUSTION_AMBIENCE_DUCK
end
