--- The choreography of being tired. An episode is a short performance written as keyframes on a set of channels, so how a yawn or a nod plays out is data rather than code, and only one episode runs at a time. Each key is `{ time, channel = value, ..., cue = name }`, and a channel a key does not mention carries on through it.
---
--- Channels: `lid` eyelid closure 0-1, `deaf` hearing draining away 0-1, `dark` how little light gets through the lid 0-1, `tears` 0-1, `pitch` `roll` view degrees, `fov` degrees, `drop` units the eyes sink, `double` `blur` extra separation and softness, 0-1 of the full amount.
---@realm client

local EXHAUSTION = marauth.exhaustion

---@type table<string, table> Episode definitions by id.
EXHAUSTION.episodes = {}

---@type table<string, function> Sound cues by name, called as an episode reaches them.
EXHAUSTION.cues = EXHAUSTION.cues or {}

--- Registers an episode.
---@realm client
---@param id string
---@param data table `priority`: an episode only replaces one of equal or lower priority. `keys`: an array of keys, or a function of the options passed to `Play` that returns one. `bHold`: stay on the last key until something stops it, rather than ending.
function EXHAUSTION:RegisterEpisode(id, data)
    data.id = id
    self.episodes[id] = data
end

--- Compiles keys into one track per channel, each starting from nothing and, unless the episode holds, returning to nothing at the end.
---@realm client
---@param definition table
---@param keys table[]
---@return table episode `tracks`, `cues`, `duration` and the definition.
function EXHAUSTION:BuildEpisode(definition, keys)
    local tracks, cues = {}, {}
    local duration = keys[#keys][1]

    for i = 1, #keys do
        local key = keys[i]
        local time = key[1]

        for channel, value in pairs(key) do
            if ( channel == 1 ) then continue end

            if ( channel == "cue" ) then
                cues[#cues + 1] = { time = time, name = value }
                continue
            end

            tracks[channel] = tracks[channel] or { { time = 0, value = 0 } }
            table.insert(tracks[channel], { time = time, value = value })
        end
    end

    if ( !definition.bHold ) then
        for _, track in pairs(tracks) do
            if ( track[#track].time < duration ) then
                table.insert(track, { time = duration, value = 0 })
            end
        end
    end

    table.sort(cues, function(a, b) return a.time < b.time end)

    return {
        definition = definition,
        tracks = tracks,
        cues = cues,
        nextCue = 1,
        duration = duration,
    }
end

--- Reads a track at a moment in the episode, easing between its keys.
---@realm client
---@param track table
---@param time number
---@return number value
function EXHAUSTION:SampleTrack(track, time)
    local previous = track[1]

    for i = 2, #track do
        local key = track[i]
        if ( time < key.time ) then
            local span = key.time - previous.time
            local fraction = span > 0 and ( time - previous.time ) / span or 1

            return Lerp(math.ease.InOutSine(fraction), previous.value, key.value)
        end

        previous = key
    end

    return previous.value
end

--- A slow blink. Tired eyes close further than they mean to and take longer about it.
EXHAUSTION:RegisterEpisode("blink", {
    priority = 0,
    keys = function(options)
        local weight = options.weight or 1
        local keys = {
            { 0 },
            { 0.14 * weight, lid = 1 },
            { 0.22 * weight, lid = 1 },
            { 0.42 * weight, lid = 0 },
        }

        if ( options.bDouble ) then
            keys[#keys + 1] = { 0.56 * weight, lid = 0.9 }
            keys[#keys + 1] = { 0.74 * weight, lid = 0 }
        end

        return keys
    end,
})

--- Nodding off on your feet: the lids win, the head sinks, the world goes quiet and black, and the body jerks awake with a gasp. `hold` is how long the character is gone for.
EXHAUSTION:RegisterEpisode("nod", {
    priority = 1,
    keys = function(options)
        local hold = options.hold or 1
        local gone = 2.7
        local awake = gone + hold

        return {
            { 0, cue = "breath" },
            { 1.1, lid = 0.82, pitch = 6, roll = 1, deaf = 0.45, dark = 0.2 },
            { 1.65, lid = 0.5, pitch = 2.5, roll = -0.5, deaf = 0.25, dark = 0 },
            { gone, lid = 1, pitch = 15, roll = 3.5, deaf = 1, dark = 0.8, drop = 3, fov = 2 },
            { awake, lid = 1, pitch = 17, roll = 4, deaf = 1, dark = 1, drop = 4, fov = 2 },
            { awake + 0.11, lid = 0, pitch = -6, roll = -2.5, deaf = 0, dark = 0, drop = -1, fov = -5, double = 1, cue = "gasp" },
            { awake + 0.5, pitch = 2, roll = 0.8, fov = -1.5, double = 0.7, blur = 0.6 },
            { awake + 0.8, lid = 0.75 },
            { awake + 1.05, lid = 0 },
            { awake + 2.2, pitch = 0, roll = 0, fov = 0, drop = 0, double = 0, blur = 0 },
        }
    end,
})

--- A yawn from the inside: a long breath in with the head tipping back, the eyes squeezing shut at the peak while the ears close off the way they really do, then tears swimming along the lower lid until a blink or two clears them. Times line up with the recordings, whose voice peaks a little under two seconds in.
EXHAUSTION:RegisterEpisode("yawn", {
    priority = 2,
    keys = {
        { 0 },
        { 0.5, lid = 0.22, pitch = -1.5 },
        { 1.5, lid = 0.62, pitch = -6, fov = 2, deaf = 0.5, tears = 0.15 },
        { 2.2, lid = 0.93, pitch = -9, roll = 1.6, fov = 3.5, deaf = 1, tears = 0.65 },
        { 2.9, lid = 0.85, pitch = -7, roll = 1.2, deaf = 0.8, tears = 1 },
        { 3.5, lid = 0.35, pitch = -2, roll = 0.3, fov = 1, deaf = 0.2 },
        { 4.0, lid = 0.9 },
        { 4.3, lid = 0.1, pitch = 0, roll = 0, fov = 0, deaf = 0, tears = 0.8 },
        { 4.75, lid = 0.75 },
        { 5.0, lid = 0, tears = 0.25 },
        { MARAUTH_EXHAUSTION_YAWN_TIME, tears = 0 },
    },
})

--- The last seconds on your feet. The eyes fight once and lose, the view rolls and sinks as the legs go, and everything is gone just before the body lands. Holds shut until the ragdoll takes over or the server says the player stayed up.
EXHAUSTION:RegisterEpisode("collapse", {
    priority = 4,
    bHold = true,
    keys = {
        { 0, cue = "beat" },
        { 0.4, lid = 0.3, pitch = 2, roll = 2, double = 1, blur = 0.6 },
        { 1.0, lid = 0.88, pitch = 9, roll = -4, deaf = 0.6, dark = 0.1, drop = 3 },
        { 1.55, lid = 0.35, pitch = 5, roll = 3, deaf = 0.4, dark = 0, drop = 2 },
        { 2.6, lid = 0.96, pitch = 17, roll = -9, deaf = 0.9, dark = 0.45, drop = 10, fov = 3 },
        { 3.0, lid = 0.7, pitch = 19, roll = -12, drop = 13 },
        { 3.7, lid = 1, pitch = 28, roll = -22, deaf = 1, dark = 1, drop = 26, fov = 6 },
    },
})

--- Coming round after a blackout: the lids flutter, give up, try again, and the picture takes its time coming back together.
EXHAUSTION:RegisterEpisode("wake", {
    priority = 3,
    keys = {
        { 0, lid = 1, dark = 1, deaf = 1, double = 1, blur = 1, cue = "gasp" },
        { 1.3, lid = 0.7, dark = 0, deaf = 0.8 },
        { 1.8, lid = 1 },
        { 2.9, lid = 0.42, deaf = 0.5, roll = 2.5, pitch = 3 },
        { 3.3, lid = 0.88 },
        { 4.3, lid = 0.2, deaf = 0.2, roll = -1, pitch = 1 },
        { 4.6, lid = 0.7 },
        { 5.1, lid = 0.05, deaf = 0 },
        { 9, lid = 0, double = 0, blur = 0, roll = 0, pitch = 0 },
    },
})
